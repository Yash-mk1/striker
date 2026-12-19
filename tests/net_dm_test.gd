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
	Net.settings.mode = "deathmatch"
	Net.match_overrides = {"kill_target": 12, "time_limit": 50.0, "respawn_time": 2.0}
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
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var start := _secs()
	var spawn_pos := body.global_position
	var max_moved := 0.0
	while _secs() - start < 70 and ended.is_empty() and Net.players.size() == 2:
		await get_tree().create_timer(0.25).timeout
		max_moved = maxf(max_moved, body.global_position.distance_to(spawn_pos))
	results.remote_moved_m = snappedf(max_moved, 0.1)
	results.ended = not ended.is_empty()
	results.ffa_roster = m.stats.size()
	results.client_kills = cs.kills
	results.client_deaths = cs.deaths
	results.total_kills = m.stats.reduce(func(a, s): return a + s.kills, 0)
	results.mvp = (ended[0].mvp.name if not ended.is_empty() else "")
	results.client_abilities_locked = cs.kit.locked
	await get_tree().create_timer(2.0).timeout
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
	var died_once := false
	var respawned := false
	var flags := {"end": false}
	var mvp_ui := false
	m.match_ended.connect(func(_i): flags.end = true)
	while _secs() - start < 75 and not flags.end:
		await get_tree().physics_frame
		phases[m.phase] = true
		if not m.human_stats.alive:
			died_once = true
		elif died_once:
			respawned = true
		_aim_and_shoot(m)
	PlayerInput.fire_held = false
	await get_tree().create_timer(1.0).timeout
	for n in get_tree().root.find_children("*", "MvpCeremony", true, false):
		mvp_ui = true
	results.client_died = died_once
	results.client_respawned = respawned or not died_once
	results.match_end_seen = flags.end
	results.mvp_ceremony_shown = mvp_ui
	results.client_kills = m.human_stats.kills
	results.client_alive_at_end = m.human_stats.alive
	results.phases_seen = phases.keys()
	results.hit_confirms = hits
	results.damage_events_received = damage_events
	results.is_ffa = m.is_ffa()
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
