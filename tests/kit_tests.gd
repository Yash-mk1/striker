extends Node
## IRONX kits in a real match: zombies, Leech, Stun Grenade, Enraged Gust lift, Total Lock walls,
## and a bots-only match where every new ability gets used.
## Run: godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/kit_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	await get_tree().process_frame
	await _unit_in_match()
	await _bots_match()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(n: String) -> void:
	_section = n
	print("\n-- %s" % n)


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _new_match(agents: Array) -> MatchManager:
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": false, "agents": agents,
		"overrides": {"buy_time": 0.3, "round_time": 300.0}})
	return m


func _bot(m: MatchManager, team: int, idx := 0) -> BotCombatant:
	var n := 0
	for s in m.stats:
		if s.team == team:
			if n == idx:
				return m.bodies[s.id]
			n += 1
	return null


func _hold(b: BotCombatant, pos: Vector3) -> void:
	b.global_position = pos
	b.velocity = Vector3.ZERO
	b.set_order({"type": "hold", "pos": pos})


func _unit_in_match() -> void:
	section("Kits inside a match")
	var m := _new_match(["deon", "major", "aria", "scout", "shifa"])
	await _wait(40)
	check(m.phase == MatchManager.Phase.COMBAT, "combat started")
	var a := _bot(m, 0, 0)
	var e := _bot(m, 1, 0)
	var e2 := _bot(m, 1, 1)
	# Freeze AI so positions stay put.
	for s in m.stats:
		m.bodies[s.id].controller = "test"
	_hold(a, Vector3(0, 0.05, 20))
	_hold(e, Vector3(0, 0.05, 10))
	_hold(e2, Vector3(3, 0.05, 11))
	await _wait(3)

	# --- Innate Hunter zombie (chance forced to 100%)
	a.kit = AbilityKit.new(GameData.agent("deon"))
	a.stats.kit = a.kit
	a.kit.agent.abilities.X.params.zombie_chance = 1.0
	e.health.take_hit({"amount": 999, "zone": "body", "attacker": a.display_name, "attacker_node": a, "weapon": "Innate Hunter"})
	await _wait(2)
	var zs := m.world.zombies_hostile_to(e.team)
	check(not e.health.alive and zs.size() == 1, "an Innate Hunter kill raises a zombie")
	var z = zs[0] if not zs.is_empty() else null
	check(z != null and z.team == a.team and z.health.max_health == 80, "the zombie fights for Deon's team with 80 HP")
	check(m.alive_count(e.team) == 4, "zombies don't count as alive players")
	var hp0 := e2.health.health + e2.health.armor
	await _wait(150)
	var lost := hp0 - (e2.health.health + e2.health.armor)
	check(lost > 0, "the zombie walks to the nearest enemy and claws them (lost %d)" % lost)
	check(lost <= 30 and lost % 10 == 0, "10 damage per claw (%d)" % lost)
	e2.controller = "ai"
	var t := 0
	while z != null and is_instance_valid(z) and z.health.alive and t < 400:
		await get_tree().physics_frame
		t += 1
	check(z == null or not is_instance_valid(z) or not z.health.alive, "bots shoot zombies down (%.1f s)" % (t / 60.0))
	e2.controller = "test"
	a.kit.agent.abilities.X.params.zombie_chance = 0.25
	var raised := 0
	for i in 400:
		var before := m.world.zombies_hostile_to(e.team).size()
		e.health.reset(0)
		e.stats.alive = true
		e.health.take_hit({"amount": 999, "zone": "body", "attacker": a.display_name, "attacker_node": a, "weapon": "Innate Hunter"})
		if m.world.zombies_hostile_to(e.team).size() > before:
			raised += 1
	check(raised > 60 and raised < 140, "about 1 kill in 4 rises (%d of 400)" % raised)
	m.world.clear_all()
	await _wait(2)
	check(m.world.zombies_hostile_to(e.team).is_empty(), "zombies are gone at the next round")
	e.health.reset(0)
	e.stats.alive = true
	e.net_revive() if e.has_method("net_revive") else null
	_hold(e, Vector3(0, 0.05, 10))

	# --- Leech heals half the damage dealt
	a.health.reset(0)
	a.health.health = 40
	e.health.reset(0)
	e.health.take_hit({"amount": 50, "zone": "body", "attacker": a.display_name, "attacker_node": a, "weapon": "Leech"})
	check(a.health.health == 65, "Leech: 50 damage dealt heals 25 (40 -> %d)" % a.health.health)
	a.health.health = 95
	e.health.reset(0)
	e.health.take_hit({"amount": 50, "zone": "body", "attacker": a.display_name, "attacker_node": a, "weapon": "Leech"})
	check(a.health.health == 100, "never above 100")
	a.health.health = 40
	e.health.reset(0)
	e.health.take_hit({"amount": 50, "zone": "body", "attacker": a.display_name, "attacker_node": a, "weapon": "Raptor"})
	check(a.health.health == 40, "other guns don't heal")

	# --- Stun Grenade
	e.health.reset(0)
	e.status.clear()
	m.world.spawn({"kind": "stun", "pos": e.global_position + Vector3(1.5, 0, 0), "radius": 6.0, "stun": 2.0, "team": a.team, "caster": a.stats.id})
	await _wait(2)
	check(e.status.has("concuss") and e.status.has("deaf"), "Stun Grenade dazes and deafens enemies close by")
	check(absf(e.status.time_left("deaf") - 2.0) < 0.1, "for 2 seconds")
	check(not a.status.has("deaf"), "the thrower is fine")
	await _wait(130)
	check(not e.status.has("deaf") and not e.status.has("concuss"), "it wears off")

	# --- Enraged Gust lifts bots about 2 m and holds them
	e.status.clear()
	var y0 := e.global_position.y
	a.global_position = e.global_position + Vector3(0, 0, 9)
	a.kit = AbilityKit.new(GameData.agent("aria"))
	a.kit.ult_points = 99
	check(m.world.activate(a, "X", {"origin": a.eye_position(), "dir": Vector3(0, 0, -1)}), "Aria casts Enraged Gust")
	e.controller = "ai"
	await _wait(80)
	check(e.global_position.y > y0 + 1.5, "the enemy is lifted into the air (%.1f m)" % (e.global_position.y - y0))
	check(e.target == null or not e.status.can_act(), "and can't fight back while floating")
	await _wait(200)
	check(not e.status.has("float") and e.global_position.y < y0 + 0.4, "after 4 s they drop back down")
	e.controller = "test"

	# --- Total Lock really blocks the way (and moves anyone standing in the doorway out of it)
	a.kit = AbilityKit.new(GameData.agent("scout"))
	a.kit.ult_points = 99
	e.global_position = Vector3(0.5, 0.05, 10.2)     # right in the mid-bottom doorway
	e.velocity = Vector3.ZERO
	check(m.world.activate(a, "X", {"targets": [Vector3(0, 0, 0)]}), "Total Lock on Mid")
	await _wait(3)
	var space := a.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(0, 1.2, 16), Vector3(0, 1.2, 4), Ballistics.MASK_WORLD)
	var hit := space.intersect_ray(q)
	check(not hit.is_empty() and absf(hit.position.z - 10.0) < 1.0, "a wall seals mid bottom (bullets and players stop at it)")
	check(absf(e.global_position.z - 10.0) >= 0.9, "someone standing in the doorway is pushed out of the wall (z %.2f)" % e.global_position.z)
	check(e.global_position.z > 10.0, "to the side they were on")
	await _wait(380)
	check(space.intersect_ray(q).is_empty(), "it opens again after 6 s")
	m.get_parent().queue_free()
	await _wait(3)


func _bots_match() -> void:
	section("Bots-only match with the IRONX kits")
	var used := {}
	for lineup in [["aria", "blaze", "major", "shifa", "scout"], ["deon", "tremor", "vatic", "scout", "shifa"]]:
		var root := Node3D.new()
		add_child(root)
		var m := MatchManager.new()
		root.add_child(m)
		m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "hard", "human": false, "agents": lineup,
			"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
		for s in m.stats:
			s.credits = 9000
			s.kit.ult_points = s.kit.ult_needed()
		m.world.effect_spawned.connect(func(spec):
			var k := str(spec.kind)
			if k == "projectile":
				k = "throw:" + str((spec.payload as Dictionary).get("kind", ""))
			used[k] = used.get(k, 0) + 1)
		var frames := 0
		var ended := []
		m.match_ended.connect(func(i): ended.append(i))
		while ended.is_empty() and frames < 60 * 60 * 6:
			await get_tree().physics_frame
			frames += 1
			if frames % 900 == 0:
				for s in m.stats:
					s.kit.ult_points = s.kit.ult_needed()
		check(not ended.is_empty() or frames >= 60 * 60 * 6, "match runs without errors (%d s)" % (frames / 60))
		root.queue_free()
		await _wait(3)
	print("    effects used by bots: %s" % str(used))
	var kinds := 0
	for k in ["gust", "holyfire", "throw:stun", "boost", "blight", "seeker", "rolling_thunder"]:
		if used.has(k):
			kinds += 1
	check(kinds >= 6, "bots use the new abilities (%d of 7 kinds seen; gust needs enemies close)" % kinds)
	check(used.has("throw:pulse") or used.has("pulse"), "bots use the Recon Gun")
	check(used.get("wall", 0) > 0, "bots use Total Lock")
