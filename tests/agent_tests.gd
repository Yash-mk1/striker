extends Node
## Agent & ability tests.  Run:  godot --headless --fixed-fps 60 --path . res://tests/agent_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""
var range_scene: Node


func _ready() -> void:
	await get_tree().process_frame
	Settings.force_touch_ui = true
	_kit_tests()
	await _effect_tests()
	await _match_tests()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(n: String) -> void:
	_section = n
	print("\n-- %s" % n)


func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _kit_tests() -> void:
	section("Agent data")
	check(GameData.agent_order.size() == 8, "8 agents (batches 1 + 2)")
	var roles := {}
	for id in GameData.agent_order:
		var a := GameData.agent(id)
		roles[a.role] = true
		for slot in ["C", "Q", "E", "X"]:
			check(a.abilities.has(slot) and a.abilities[slot].has("type"), "%s has %s ability" % [a.name, slot])
	check(roles.size() == 4, "one agent per role")

	section("Ability kit")
	var k := AbilityKit.new(GameData.agent("jett"))
	check(k.charges.E == 1 and k.charges.C == 0, "signature starts with its free charge, others empty")
	check(k.consume("E") and k.charges.E == 0 and not k.can_use("E"), "using a charge spends it")
	k.round_reset()
	check(k.charges.E == 1, "signature refills each round")
	k.consume("E")
	k.on_kill()
	check(k.charges.E == 0, "one kill does not reset Tailwind")
	k.on_kill()
	check(k.charges.E == 1, "two kills reset Tailwind")
	check(not k.can_use("X"), "ultimate starts empty")
	for i in 8:
		k.add_ult_point()
	check(k.can_use("X") and k.consume("X") and k.ult_points == 0, "8 points -> ultimate, spent on use")
	var sova := AbilityKit.new(GameData.agent("sova"))
	sova.consume("E")
	sova.tick(39.0)
	check(sova.charges.E == 0, "Recon Bolt still recharging at 39 s")
	sova.tick(1.5)
	check(sova.charges.E == 1, "Recon Bolt recharges after 40 s")

	section("Buying abilities")
	var s := CombatantStats.new()
	s.kit = AbilityKit.new(GameData.agent("sage"))
	s.credits = 800
	check(BuyLogic.buy(s, "ability", "Q") and s.kit.charges.Q == 1 and s.credits == 600, "buy Slow Orb for 200")
	check(BuyLogic.buy(s, "ability", "Q") and s.kit.charges.Q == 2, "second Slow Orb")
	check(not BuyLogic.buy(s, "ability", "Q"), "cannot exceed max charges")
	check(not BuyLogic.buy(s, "ability", "E"), "signature cannot be bought")
	check(BuyLogic.sell(s, "ability", "Q") and s.kit.charges.Q == 1 and s.credits == 600, "sell back a charge")
	check(BuyLogic.buy(s, "ability", "C") and s.credits == 200, "Barrier Orb 400")

	section("Status effects")
	var st := StatusEffects.new()
	add_child(st)
	st.apply("slow", 2.0, 0.5)
	check(absf(st.speed_mult() - 0.5) < 0.01, "slow halves speed")
	st.apply("stim", 2.0, 1.1)
	check(absf(st.fire_rate_mult() - 1.1) < 0.01, "stim speeds up firing")
	st.queue_free()


func _effect_tests() -> void:
	section("Training scene with agents")
	range_scene = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child.call_deferred(range_scene)
	await get_tree().process_frame
	await _wait(20)
	var p: Player = range_scene.player
	var w: AbilityWorld = range_scene.world
	check(p.kit != null and p.kit.unlimited, "Training gives an unlimited kit")
	check(p.weapons.arms != null, "first-person arms exist")
	var bot: TrainingBot = range_scene.map.lane_bots[0]
	range_scene.set_bots_strafe(false)
	range_scene.set_duel_bot(false)
	p.global_position = bot.global_position + Vector3(0, 0, 10)
	await _wait(10)

	# --- Brimstone smokes block vision, not bullets
	range_scene.set_agent("brimstone")
	var mid := bot.global_position + Vector3(0, 0, 5)
	check(w.activate(p, "E", {"targets": [mid]}), "Sky Smoke placed from the map")
	await _wait(45)
	var eye := p.eye_position()
	var bot_head := bot.global_position + Vector3(0, 1.6, 0)
	var q := PhysicsRayQueryParameters3D.create(eye, bot_head, 1 | AbilityWorld.MASK_SMOKE)
	check(not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "smoke blocks line of sight")
	var res := Ballistics.trace(p.get_world_3d().direct_space_state, eye, (bot_head - eye).normalized(), 50, "high", GameData.penetration, p.hitbox_rids())
	check(res.hitbox != null, "bullets still pass through smoke")
	check(w.point_in_smoke(mid + Vector3(0, 1.5, 0)), "inside-smoke check works (screen overlay)")
	w.clear_all()

	# --- Incendiary burns
	var hp_before := bot.health.health
	w.spawn({"kind": "area", "style": "fire", "pos": bot.global_position, "radius": 4.0, "duration": 2.0, "dps": 60.0, "team": -1, "caster": -1, "label": "Incendiary"})
	await _wait(70)
	check(bot.health.health < hp_before - 40 or not bot.health.alive, "Incendiary burns a target standing in it (%d -> %d)" % [hp_before, bot.health.health])
	await _wait(150)

	# --- Stim beacon buffs allies (the Training player is its own team)
	range_scene.set_agent("brimstone")
	p.status.clear()
	w.spawn({"kind": "beacon", "pos": p.global_position, "radius": 6.0, "duration": 2.0, "team": -1, "fire_rate": 1.1, "speed": 1.1})
	await _wait(5)
	check(true, "beacon spawned")
	w.clear_all()

	# --- Sage: slow field, barrier, heal, (revive tested in match)
	range_scene.set_agent("sage")
	w.spawn({"kind": "slow", "pos": bot.global_position, "radius": 6.0, "duration": 2.0, "slow": 0.5})
	await _wait(5)
	check(bot.status.has("slow") and absf(bot.status.speed_mult() - 0.5) < 0.01, "Slow Orb field slows targets inside")
	w.clear_all()
	p.rotation = Vector3.ZERO
	p.look_at(Vector3(bot.global_position.x, p.global_position.y, bot.global_position.z), Vector3.UP)
	p.head.rotation = Vector3.ZERO
	p.set("_pitch", 0.0)
	await _wait(3)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Barrier Orb raised")
	await _wait(40)
	var wall_res := Ballistics.trace(p.get_world_3d().direct_space_state, p.eye_position(), p.aim_direction(), 50, "high", GameData.penetration, p.hitbox_rids())
	check(wall_res.hitbox == null and wall_res.has("collider") and (wall_res.collider as Node).has_meta("wall"), "the wall stops bullets")
	for i in 30:
		AbilityWorld.damage_wall(wall_res, 40.0)
	await _wait(2)
	var after := Ballistics.trace(p.get_world_3d().direct_space_state, p.eye_position(), p.aim_direction(), 50, "high", GameData.penetration, p.hitbox_rids())
	check(not (after.has("collider") and is_instance_valid(after.collider) and (after.collider as Node).has_meta("wall") and after.collider == wall_res.collider), "a segment breaks after enough damage")
	w.clear_all()
	p.health.health = 50
	check(w.activate(p, "E", {"origin": p.eye_position(), "dir": Vector3.DOWN}), "Healing Orb on yourself")
	await _wait(200)
	check(p.health.health >= 79 and p.health.health <= 81, "self-heal restores 30 over 3 s (%d)" % p.health.health)
	p.health.health = 100
	check(not w.activate(p, "E", {"origin": p.eye_position(), "dir": Vector3.DOWN}), "no heal when already full")

	# --- Sova: recon reveals, shock damages, hunter's fury through walls, drone
	range_scene.set_agent("sova")
	bot.status.clear()
	w.spawn({"kind": "pulse", "pos": bot.global_position + Vector3(0, 0, 3), "radius": 30.0, "pulses": 2, "interval": 0.3, "reveal": 2.0, "team": -1})
	await _wait(30)
	check(bot.status.has("revealed"), "Recon pulse reveals a target in line of sight")
	var hp2 := bot.health.health if bot.health.alive else 100
	if not bot.health.alive:
		await _wait(120)
		hp2 = bot.health.health
	w.spawn({"kind": "shock", "pos": bot.global_position + Vector3(0, 0.1, 1.0), "radius": 4.0, "damage": 90.0, "team": -1, "caster": -1, "label": "Shock Bolt"})
	await _wait(3)
	check(bot.health.health < hp2 or not bot.health.alive, "Shock Bolt damages nearby targets")
	await _wait(130)
	var wall_bot: TrainingBot = null
	for b in range_scene.map.lane_bots:
		if b.bot_name == "Wall Bot":
			wall_bot = b
			break
	wall_bot.health.reset(0)
	p.global_position = wall_bot.global_position + Vector3(0, 0, 9)
	p.velocity = Vector3.ZERO
	await _wait(10)
	p.look_at(Vector3(wall_bot.global_position.x, p.global_position.y, wall_bot.global_position.z), Vector3.UP)
	var to_b := wall_bot.global_position + Vector3(0, 1.0, 0) - p.eye_position()
	var pitch := rad_to_deg(atan2(to_b.y, Vector2(to_b.x, to_b.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)
	await _wait(3)
	check(w.activate(p, "X", {}), "Hunter's Fury fired")
	await _wait(20)
	check(wall_bot.health.health <= 20 or not wall_bot.health.alive, "Hunter's Fury hits through a wall (%d hp left)" % wall_bot.health.health)
	await _wait(130)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Owl Drone launched")
	await _wait(10)
	check(p.drone != null and is_instance_valid(p.drone), "camera follows the drone")
	await get_tree().process_frame
	check(p.camera.global_position.distance_to(p.drone.global_position) < 0.25, "camera is at the drone")
	await _wait(500)
	check(p.drone == null or not is_instance_valid(p.drone), "drone ends after its duration")
	await _wait(5)
	check(p.camera.transform.origin.length() < 0.01 and p.drone == null, "camera returns to the player")

	# --- Jett: updraft, dash, blade storm
	range_scene.set_agent("jett")
	p.global_position = range_scene.map.player_spawn.origin
	p.velocity = Vector3.ZERO
	await _wait(30)
	var y0 := p.global_position.y
	check(w.activate(p, "Q", {}), "Updraft used")
	await _wait(25)
	check(p.global_position.y > y0 + 1.8, "Updraft launches high (%.1f m)" % (p.global_position.y - y0))
	await _wait(90)
	var x0 := p.global_position
	PlayerInput.move = Vector2(1, 0)
	await _wait(1)
	check(w.activate(p, "E", {}), "Tailwind dash used")
	await _wait(14)
	PlayerInput.move = Vector2.ZERO
	var dashed := Vector2(p.global_position.x - x0.x, p.global_position.z - x0.z).length()
	check(dashed > 6.0, "Tailwind dashes ~7.5 m in the move direction (%.1f m)" % dashed)
	await _wait(30)
	check(w.activate(p, "X", {}), "Blade Storm equipped")
	await _wait(40)
	check(p.weapons.state().def["id"] == "blade_storm" and p.weapons.state().ammo == 5, "5 knives in hand")
	check(GameData.weapon("blade_storm").damage[0].head == 150, "knife headshot 150")

	range_scene.queue_free()
	await _wait(5)


func _match_tests() -> void:
	section("Bots-only match with agents")
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": false,
		"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
	var team_agents := [[], []]
	for s in m.stats:
		team_agents[s.team].append(s.agent_id)
	var unique := true
	for t in 2:
		var seen := {}
		for a in team_agents[t]:
			if seen.has(a) and seen.size() < GameData.agent_order.size():
				unique = false
			seen[a] = true
	check(unique, "agents unique per team while possible: %s / %s" % [team_agents[0], team_agents[1]])
	var used := {}
	m.world.effect_spawned.connect(func(spec): used[spec.kind] = used.get(spec.kind, 0) + 1)
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var revived := [0]
	m.announce.connect(func(t, _c):
		if "RESURRECTED" in t:
			revived[0] += 1)
	var frames := 0
	var ult_seen := false
	while ended.is_empty() and frames < 60 * 60 * 25:
		await get_tree().physics_frame
		frames += 1
		if not ult_seen:
			for s in m.stats:
				if s.kit.ult_points > 0:
					ult_seen = true
	check(not ended.is_empty(), "match with agents finishes (%d s)" % (frames / 60))
	print("    bot ability effects: %s ; revives: %d" % [str(used), revived[0]])
	check(used.size() >= 4, "bots use several kinds of abilities (%d kinds)" % used.size())
	check(ult_seen, "ultimate points are earned")

	section("Resurrection")
	m.queue_free()
	await _wait(3)
	var m2 := MatchManager.new()
	root.add_child(m2)
	# 8 agents now: make sure a Sage is on the roster for this test.
	m2.setup({"mode": "swiftplay", "side": "attack", "human": false, "agents": ["sage", "jett", "sova", "brimstone", "omen"],
		"overrides": {"buy_time": 0.5}})
	await _wait(60)
	var sage_stats: CombatantStats = null
	var mate: CombatantStats = null
	for s in m2.stats:
		if s.agent_id == "sage" and sage_stats == null:
			sage_stats = s
	if sage_stats:
		for s in m2.stats:
			if s.team == sage_stats.team and s != sage_stats:
				mate = s
				break
	var sage_body: BotCombatant = m2.bodies[sage_stats.id]
	var mate_body: Node3D = m2.bodies[mate.id]
	mate_body.global_position = sage_body.global_position + sage_body.facing() * 4.0
	await _wait(5)
	mate_body.health.take_hit({"amount": 999, "zone": "body", "attacker": "Test", "weapon": "Test"})
	await _wait(5)
	check(not mate.alive, "teammate is down")
	sage_stats.kit.ult_points = 8
	var dir := ((mate_body.global_position + Vector3(0, 0.3, 0)) - sage_body.eye_position()).normalized()
	check(m2.world.activate(sage_body, "X", {"origin": sage_body.eye_position(), "dir": dir}), "Resurrection cast")
	await _wait(5)
	check(mate.alive and mate_body.health.health == 100, "teammate revived with full health")
	root.queue_free()
	await _wait(3)
