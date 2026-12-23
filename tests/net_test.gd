extends Node
## Two-process multiplayer test. Run a host and a client on the same machine:
##   godot --headless --path . res://tests/net_test.tscn -- --role=host
##   godot --headless --path . res://tests/net_test.tscn -- --role=client

var role := "host"
var results := {}
var t0 := 0
var hits := 0
var damage_events := 0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.substr(7)
	# Survive the scene change into the match.
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	Settings.force_touch_ui = true
	t0 = Time.get_ticks_msec()
	if role == "host":
		await _host()
	else:
		await _client()


func _secs() -> float:
	return (Time.get_ticks_msec() - t0) / 1000.0


func _report(code: int) -> void:
	print("RESULT[%s] %s" % [role, JSON.stringify(results)])
	get_tree().quit(code)


func _host() -> void:
	Settings.player_name = "Host"
	results.hosted = Net.host_room() == OK
	Net.settings["map"] = "foundry"   # (the test walks to Foundry spots; a room picks a random map by default)
	results.code = Net.room_code
	while Net.players.size() < 2 and _secs() < 40:
		await get_tree().create_timer(0.2).timeout
	results.client_joined = Net.players.size() == 2
	if not results.client_joined:
		_report(1)
		return
	results.client_team = Net.players[Net.players.keys().filter(func(k): return k != 1)[0]].team
	await get_tree().create_timer(2.0).timeout
	results.client_agent_in_lobby = Net.players[Net.players.keys().filter(func(k): return k != 1)[0]].get("agent", "")
	Net.settings.side = "attack"
	Net.match_overrides = {"buy_time": 3.0, "round_end_time": 2.0, "round_time": 18.0}
	Net.start_match()
	while (Net.cur_match == null or Net.cur_match.phase == MatchManager.Phase.WAITING) and _secs() < 60:
		await get_tree().create_timer(0.2).timeout
	var m: MatchManager = Net.cur_match
	results.match_started = m != null and m.phase != MatchManager.Phase.WAITING
	if not results.match_started:
		_report(1)
		return
	var cs := m.stats_for_peer(Net.players.keys().filter(func(k): return k != 1)[0])
	var body: BotCombatant = m.bodies[cs.id]
	results.client_agent_in_match = cs.agent_id
	var client_effects := [0]
	m.world.effect_spawned.connect(func(spec):
		if int(spec.get("caster", -99)) == cs.id or (spec.get("kind") == "slow"):
			client_effects[0] += 1)
	results.remote_body = body.controller
	var spawn_pos := body.global_position
	var start := _secs()
	var max_moved := 0.0
	var combat_t := -1.0
	var hurt := false
	while _secs() - start < 45 and Net.players.size() == 2:
		await get_tree().create_timer(0.25).timeout
		max_moved = maxf(max_moved, body.global_position.distance_to(spawn_pos))
		# Make sure the friend gets hurt once (bots don't always reach them in a short round), so the
		# client's self-heal check always has something to heal.
		if m.phase == MatchManager.Phase.COMBAT and combat_t < 0.0:
			combat_t = _secs()
		if not hurt and combat_t >= 0.0 and _secs() - combat_t > 3.0 and cs.alive and body.health.health > 60:
			hurt = true
			body.health.take_hit({"amount": 30, "zone": "body", "attacker": "Test", "weapon": "Test", "distance": 10.0,
				"from": body.global_position + Vector3(0, 1.5, -10)})
	results.remote_moved_m = snappedf(max_moved, 0.1)
	results.client_ability_effects_on_host = client_effects[0]
	results.client_shots_accepted = m._last_fire.size() > 0
	results.client_damage_dealt = cs.damage_total
	results.rounds_played = m.round_no
	results.score = m.score
	# The client quits at ~45 s: a bot must take over its player.
	var wait := _secs()
	while Net.players.size() == 2 and _secs() - wait < 20:
		await get_tree().create_timer(0.25).timeout
	await get_tree().create_timer(1.0).timeout
	results.bot_takeover = body.controller == "ai" and cs.is_bot
	_report(0)


func _client() -> void:
	Settings.player_name = "Friend"
	Net.start_discovery()
	while Net.rooms.is_empty() and _secs() < 6:
		await get_tree().create_timer(0.2).timeout
	results.discovered_rooms = Net.rooms.keys()
	Events.player_hit_confirmed.connect(func(_i): hits += 1)
	Net.join_ip("127.0.0.1")
	while (not Net.online or not Net.players.has(Net.my_peer())) and _secs() < 20:
		await get_tree().create_timer(0.2).timeout
	results.in_lobby = Net.players.has(Net.my_peer())
	Net.pick_agent("shifa")
	while (Net.cur_match == null or Net.cur_match.phase == MatchManager.Phase.WAITING) and _secs() < 60:
		await get_tree().create_timer(0.2).timeout
	var m: MatchManager = Net.cur_match
	results.match_loaded = m != null
	if m == null:
		_report(1)
		return
	results.local_player = m.human != null
	results.puppets = m.bodies.values().filter(func(b): return b is BotCombatant and b.controller == "puppet").size()
	m.human.health.damaged.connect(func(_i): damage_events += 1)
	var start := _secs()
	var phases := {}
	var placed := false
	var bought := false
	var thrown := false
	var seen_kinds := {}
	var drop := {"step": 0, "t": 0, "had": false}
	var heal := {"tried": false, "from": 0, "best": 0}
	while _secs() - start < 42:
		await get_tree().physics_frame
		phases[m.phase] = true
		for e in m.world.effects.values():
			if is_instance_valid(e):
				seen_kinds[e.spec.kind] = true
		if m.phase == MatchManager.Phase.BUY:
			PlayerInput.move = Vector2(0, 0)
			if not bought and m.human_stats.alive:
				bought = true
				m.human_buy("ability", "Q")
			# Second round: buy a gun, throw it down; the host must take it out of our hands and show it on the floor.
			if m.round_no >= 2 and m.human_stats.alive and drop.step < 3:
				drop.t += 1
				if drop.step == 0 and drop.t > 10:
					drop.step = 1
					drop.t = 0
					m.human_buy("weapon", "wasp")
				elif drop.step == 1 and drop.t > 40:
					drop.step = 2
					drop.t = 0
					drop.had = m.human.weapons.slots[0] != null
					m.human.weapons.equip(0, true)
					m.request_drop()
				elif drop.step == 2 and drop.t > 40:
					drop.step = 3
					results.client_dropped_gun = drop.had and m.human.weapons.slots[0] == null and m._client_pickups.size() > 0
			continue
		# Self-heal once hurt: the friend's own screen must show the health going back up.
		if not heal.tried and m.human_stats.alive and m.human.health.health < 90 and m.human_stats.kit.can_use("E"):
			heal.tried = true
			heal.from = m.human.health.health
			heal.best = heal.from
			PlayerInput.ability_slot = "E"
		if heal.tried and m.human_stats.alive:
			heal.best = maxi(heal.best, m.human.health.health)
		if placed and not thrown and m.human_stats.kit.charges.Q > 0:
			thrown = true
			PlayerInput.ability_slot = "Q"
		if not placed and m.phase == MatchManager.Phase.COMBAT:
			# Stand in Mid looking down the lane toward the attackers' spawn.
			placed = true
			m.human.global_position = Vector3(0, 0.05, 24)
			results.placed_in_mid = true
		_aim_and_shoot(m)
	PlayerInput.fire_held = false
	results.round_no_seen = m.round_no
	results.client_agent = m.human_stats.agent_id
	var lv_ok := Net.players.size() >= 2
	for pid in Net.players:
		lv_ok = lv_ok and Net.players[pid].has("level")
	results.levels_in_room = lv_ok   # both players' career levels reached the friend's room list
	results.heal_tried = heal.tried
	results.heal_seen_on_client = heal.best > heal.from
	results.client_bought_slow_orb = bought
	results.client_threw_ability = thrown
	results.effect_kinds_seen_on_client = seen_kinds.keys()
	results.client_alive_at_end = m.human_stats.alive
	results.phases_seen = phases.keys()
	results.hit_confirms = hits
	results.damage_events_received = damage_events
	results.score_seen = m.score
	_report(0)


func _aim_and_shoot(m: MatchManager) -> void:
	var p: Player = m.human
	if not p.health.alive:
		PlayerInput.fire_held = false
		return
	var eye := p.eye_position()
	var best: Node3D = null
	var bd := INF
	var space := p.get_world_3d().direct_space_state
	for s in m.stats:
		if s.team == p.team or not s.alive:
			continue
		var b: Node3D = m.bodies[s.id]
		var target := b.global_position + Vector3(0, 1.2, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, target, 1)
		if space.intersect_ray(q).is_empty():
			var d := eye.distance_to(target)
			if d < bd:
				bd = d
				best = b
	if best == null:
		PlayerInput.move = Vector2(0, 1)   # walk forward to find enemies
		PlayerInput.fire_held = false
		return
	PlayerInput.move = Vector2.ZERO
	var tgt := best.global_position + Vector3(0, 1.2, 0)
	p.look_at(Vector3(tgt.x, p.global_position.y, tgt.z), Vector3.UP)
	var d2 := tgt - eye
	var pitch := rad_to_deg(atan2(d2.y, Vector2(d2.x, d2.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)
	# Tap the trigger so semi-automatic guns keep firing.
	PlayerInput.fire_held = not PlayerInput.fire_held
