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
	var k := AbilityKit.new(GameData.agent("aria"))
	check(k.charges.E == 1 and k.charges.C == 0, "signature starts with its free charge, others empty")
	check(k.consume("E") and k.charges.E == 0 and not k.can_use("E"), "using a charge spends it")
	k.round_reset()
	check(k.charges.E == 1, "signature refills each round")
	k.consume("E")
	k.on_kill()
	check(k.charges.E == 0, "one kill does not reset Excel")
	k.on_kill()
	check(k.charges.E == 1, "two kills reset Excel")
	check(not k.can_use("X"), "ultimate starts empty")
	for i in 8:
		k.add_ult_point()
	check(k.can_use("X") and k.consume("X") and k.ult_points == 0, "8 points -> ultimate, spent on use")
	var scout := AbilityKit.new(GameData.agent("scout"))
	scout.consume("E")
	scout.tick(39.0)
	check(scout.charges.E == 0, "Recon Gun still recharging at 39 s")
	scout.tick(1.5)
	check(scout.charges.E == 1, "Recon Gun recharges after 40 s")

	section("Buying abilities")
	var s := CombatantStats.new()
	s.kit = AbilityKit.new(GameData.agent("shifa"))
	s.credits = 800
	check(BuyLogic.buy(s, "ability", "Q") and s.kit.charges.Q == 1 and s.credits == 600, "buy Boost for 200")
	check(BuyLogic.buy(s, "ability", "Q") and s.kit.charges.Q == 2, "second Boost")
	check(not BuyLogic.buy(s, "ability", "Q"), "cannot exceed max charges")
	check(not BuyLogic.buy(s, "ability", "E"), "signature cannot be bought")
	check(BuyLogic.sell(s, "ability", "Q") and s.kit.charges.Q == 1 and s.credits == 600, "sell back a charge")
	check(BuyLogic.buy(s, "ability", "C") and s.credits == 300, "Blight Field 300")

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

	# --- Major smokes block vision, not bullets
	range_scene.set_agent("major")
	var mid := bot.global_position + Vector3(0, 0, 5)
	check(w.activate(p, "E", {"targets": [mid]}), "Smokes placed from the map")
	await _wait(45)
	var eye := p.eye_position()
	var bot_head := bot.global_position + Vector3(0, 1.6, 0)
	var q := PhysicsRayQueryParameters3D.create(eye, bot_head, 1 | AbilityWorld.MASK_SMOKE)
	check(not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "smoke blocks line of sight")
	var res := Ballistics.trace(p.get_world_3d().direct_space_state, eye, (bot_head - eye).normalized(), 50, "high", GameData.penetration, p.hitbox_rids())
	check(res.hitbox != null, "bullets still pass through smoke")
	check(w.point_in_smoke(mid + Vector3(0, 1.5, 0)), "inside-smoke check works (screen overlay)")
	w.clear_all()

	# --- Firewall is a tall opaque wall; Veil (hollow smoke) can be seen through; no abilities while scoped
	range_scene.set_agent("blaze")
	check(float(GameData.agent("blaze").abilities.C.params.get("height", 0.0)) >= 4.5, "Firewall is at least 4.5 m tall")
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": (bot.global_position - p.eye_position()).normalized()}), "Firewall cast toward the bot")
	await _wait(70)
	var fq := PhysicsRayQueryParameters3D.create(eye, bot_head, AbilityWorld.MASK_SMOKE)
	fq.hit_from_inside = true
	check(not p.get_world_3d().direct_space_state.intersect_ray(fq).is_empty(), "the Firewall blocks sight like a wall")
	w.clear_all()
	range_scene.set_agent("vatic")
	check(not bool(GameData.agent("vatic").abilities.E.params.get("hollow", false)), "Veil is a solid dark smoke like Omen's")
	check(w.activate(p, "E", {"targets": [mid]}), "Veil placed from the map")
	await _wait(45)
	check(w.point_in_smoke(mid + Vector3(0, 1.5, 0)), "standing inside the Veil you cannot see")
	var vq := PhysicsRayQueryParameters3D.create(eye, bot_head, AbilityWorld.MASK_SMOKE)
	check(not p.get_world_3d().direct_space_state.intersect_ray(vq).is_empty(), "the Veil blocks sight")
	w.clear_all()
	range_scene.set_agent("major")
	var ab_in: AbilityInput = range_scene.ability_input
	check(ab_in != null, "player has an AbilityInput")
	if ab_in != null:
		p.weapons.ads = true
		PlayerInput.ads_active = true
		ab_in._pressed("C", false)
		check(not PlayerInput.ads_active and ab_in.holding == "C", "using an ability while scoped plays it and takes you out of the scope")
		ab_in.release_held()
		p.weapons.ads = false
		PlayerInput.ads_active = false
		ab_in._pressed("C", false)
		check(ab_in.holding == "C" and PlayerInput.held_kind == "grenade", "the Stun Grenade is taken out in the hand first")
		await _wait(45)
		check(ab_in.holding == "C", "and stays there until you tap again")
		ab_in._pressed("C", false)
		await _wait(2)
		# (Training may have infinite ability charges, the default on a fresh install, so count the grenade in the air.)
		var thrown := w.effects.values().filter(func(e): return e is AbilityWorld.Projectile and is_instance_valid(e) \
			and str(e.spec.get("look", "")) == "grenade")
		check(ab_in.holding == "" and thrown.size() == 1, "the second tap throws it")
		w.clear_all()

	# --- Deon's Innate Hunter stays in the pack (slot 4) while you hold another gun, until its 5 bullets are gone
	p.equip_ult_weapon("innate_hunter")
	check(p.ult_weapon_id() == "innate_hunter" and p.weapons.current == 3, "Innate Hunter is out after the ultimate")
	p.weapons.equip(0, true)
	await _wait(5)
	check(p.ult_weapon_id() == "innate_hunter" and p.weapons.slots[3].ammo == 5, "switching to the rifle keeps the ultimate and its 5 bullets")
	PlayerInput.switch_slot = 3
	await _wait(5)
	check(p.weapons.current == 3, "the slot-4 button/key brings the ultimate back out")
	p.unequip_ult_weapon()

	# --- Molotov burns
	var hp_before := bot.health.health
	w.spawn({"kind": "area", "style": "fire", "pos": bot.global_position, "radius": 4.0, "duration": 2.0, "dps": 60.0, "team": -1, "caster": -1, "label": "Molotov"})
	await _wait(70)
	check(bot.health.health < hp_before - 40 or not bot.health.alive, "Molotov burns a target standing in it (%d -> %d)" % [hp_before, bot.health.health])
	await _wait(150)

	# --- Shifa: Boost stims you and teammates, Blight Field hurts and slows enemies
	range_scene.set_agent("shifa")
	p.status.clear()
	check(w.activate(p, "Q", {}), "Boost used")
	await _wait(3)
	check(p.status.has("stim") and absf(p.status.fire_rate_mult() - 1.15) < 0.01 and p.status.has("stim_speed"), "Boost: +15% fire rate and speed")
	check(p.status.time_left("stim") > 5.5, "Boost lasts about 6 s")
	var spark: Node3D = w.aura_on(p, "boost")
	check(spark != null and spark.visible and spark.global_position.distance_to(p.global_position) < 0.05, "stimmed: sparks crackle off you, visible to everyone")
	await _wait(_secs_a(6.2))
	check(w.aura_on(p, "boost") == null, "the sparks stop when the stim wears off")
	p.status.clear()
	bot.status.clear()
	if not bot.health.alive:
		await _wait(130)
	bot.health.reset(0)
	var bh := bot.health.health
	check(w.activate(p, "C", {"targets": [bot.global_position]}), "Blight Field placed from the map")
	await _wait(80)
	check(bot.status.has("slow") and bot.status.speed_mult() < 0.7, "Blight Field slows enemies inside")
	check(bot.status.fire_rate_mult() < 0.75, "and makes them shoot slower")
	check(bot.health.health <= bh - 2, "and does about 2 damage per second (%d -> %d)" % [bh, bot.health.health])
	check(not p.status.has("slow"), "it doesn't touch Shifa")
	w.clear_all()
	p.health.health = 50
	check(w.activate(p, "E", {"origin": p.eye_position(), "dir": Vector3.DOWN}), "Healing Orb on yourself")
	await _wait(3)
	var halo: Node3D = w.aura_on(p, "heal")
	check(halo != null and halo.visible, "a green halo rings whoever is being healed")
	p.global_position += Vector3(1.5, 0, 0)
	await _wait(2)
	check(halo != null and is_instance_valid(halo) and halo.global_position.distance_to(p.global_position) < 0.05, "and it moves with them")
	await _wait(195)
	check(p.health.health >= 79 and p.health.health <= 81, "self-heal restores 30 over 3 s (%d)" % p.health.health)
	p.health.health = 100
	check(not w.activate(p, "E", {"origin": p.eye_position(), "dir": Vector3.DOWN}), "no heal when already full")

	# --- Scout: recon reveals, shock damages, hunter's fury through walls, drone
	range_scene.set_agent("scout")
	bot.status.clear()
	w.spawn({"kind": "pulse", "pos": bot.global_position + Vector3(0, 0, 3), "radius": 30.0, "pulses": 2, "interval": 0.3, "reveal": 2.0, "team": -1})
	await _wait(30)
	check(bot.status.has("revealed"), "Recon pulse reveals a target in line of sight")
	var hp2 := bot.health.health if bot.health.alive else 100
	if not bot.health.alive:
		await _wait(120)
		hp2 = bot.health.health
	# Seeker: homes onto the target, 30 damage + ping; can be shot down.
	bot.status.clear()
	var sk := w.spawn({"kind": "seeker", "pos": bot.global_position + Vector3(0.9, 1.2, 6.0), "dir": Vector3(0, 0, -1), "speed": 15.0,
		"hp": 40, "damage": 30, "reveal": 2.0, "lock": 35.0, "turn": 140.0, "duration": 5.0, "team": -1, "caster": -1, "label": "Seeker"})
	await _wait(60)
	check(bot.health.health <= hp2 - 30 or not bot.health.alive, "Seeker curves onto the target and hits (%d -> %d)" % [hp2, bot.health.health])
	check(bot.status.has("revealed"), "and pings them")
	check(not is_instance_valid(sk), "the missile is gone after the hit")
	var sk2 := w.spawn({"kind": "seeker", "pos": bot.global_position + Vector3(30, 1.2, 30), "dir": Vector3(1, 0, 0), "speed": 15.0,
		"hp": 40, "damage": 30, "reveal": 2.0, "lock": 35.0, "turn": 140.0, "duration": 5.0, "team": -1, "caster": -1})
	await _wait(2)
	var gun: Dictionary = GameData.weapon("raptor")
	sk2.health.take_hit({"amount": DamageModel.damage_for(gun, "body", 10.0), "zone": "body", "attacker": "Test", "weapon": "Raptor"})
	await _wait(2)
	check(not is_instance_valid(sk2) or sk2.is_queued_for_deletion(), "one Raptor body shot destroys the Seeker")
	# Recon Gun: the ball is a shootable object (80 HP = two Raptor body shots).
	check(w.activate(p, "E", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Recon Gun fired")
	await _wait(2)
	var ball: Node = null
	for n in w.effects.values():
		if n is AbilityWorld.Projectile and n.health != null:
			ball = n
	check(ball != null and ball.health.max_health == 80, "the recon ball has 80 HP")
	check(ball != null and ball._driver == null and p.drone == null, "the recon dart flies on its own: your view (and gun) stay with you")
	if ball:
		ball.health.take_hit({"amount": 40, "zone": "body", "attacker": "Test", "weapon": "Raptor"})
		check(is_instance_valid(ball) and ball.health.alive, "one Raptor body shot isn't enough")
		ball.health.take_hit({"amount": 40, "zone": "body", "attacker": "Test", "weapon": "Raptor"})
		await _wait(2)
		var pulses := 0
		for n in w.effects.values():
			if n is AbilityWorld.ReconPulse:
				pulses += 1
		check(not is_instance_valid(ball) and pulses == 0, "two shots destroy it: no ping")
	# Sova-style dart: fired into the floor ahead it sticks there, tip in, and pings.
	p.kit.fill_for_training()
	await _wait(30)
	check(w.activate(p, "E", {"origin": p.eye_position(), "dir": (p.aim_direction() + Vector3(0, -0.45, 0)).normalized()}), "Recon Gun fired at the floor")
	var stuck: Node = null
	for _f in 40:
		await _wait(10)
		for n in w.effects.values():
			if n is AbilityWorld.ReconPulse and is_instance_valid(n) and str(n.spec.get("look", "")) == "recon":
				stuck = n
		if stuck != null:
			break
	check(stuck != null and (stuck.spec.get("normal", Vector3.ZERO) as Vector3).length() > 0.5, "the dart sticks where it lands and pulses")
	w.clear_all()
	# Total Lock: walls across every entrance of the tapped area.
	var walls_before := 0
	await _wait(130)
	check(w.activate(p, "X", {"targets": [Vector3(-32, 0, -16)]}), "Total Lock on A")
	await _wait(3)
	var locks := 0
	for n in w.effects.values():
		if n is AbilityWorld.Barrier and n.spec.get("style", "") == "lock":
			locks += 1
	check(locks == FoundryMap.LAYOUT.lock_entrances["A"].size(), "a wall at each A entrance (%d)" % locks)
	check(AbilityWorld.lock_area_for(Vector3(30, 0, -20)) == "B" and AbilityWorld.lock_area_for(Vector3(2, 0, 3)) == "Mid", "taps pick the nearest area")
	await _wait(_secs_a(6.3))
	locks = 0
	for n in w.effects.values():
		if n is AbilityWorld.Barrier and is_instance_valid(n) and not n.is_queued_for_deletion():
			locks += 1
	check(locks == 0, "the walls drop after 6 s")
	p.global_position = bot.global_position + Vector3(0, 0, 12)
	p.rotation = Vector3.ZERO
	await _wait(5)
	var to_bot := (bot.global_position + Vector3(0, 1.4, 0) - p.eye_position()).normalized()
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": to_bot}), "Recon Drone launched")
	await _wait(2)
	var drones := w.effects.values().filter(func(e): return e is AbilityWorld.Drone and is_instance_valid(e))
	check(drones.size() == 1 and p.drone == drones[0] and drones[0].piloted(), "you fly the drone yourself: your view rides on it")
	var body_at := p.global_position
	var d_at: Vector3 = drones[0].global_position if drones.size() == 1 else Vector3.ZERO
	PlayerInput.move = Vector2(0, 1)
	await _wait(45)
	PlayerInput.move = Vector2.ZERO
	if drones.size() == 1:
		var flown: float = Vector2(drones[0].global_position.x - d_at.x, drones[0].global_position.z - d_at.z).length()
		check(flown > 2.5 and drones[0].global_position.z < d_at.z, "the move stick flies it forward (%.1f m)" % flown)
		check(p.global_position.distance_to(body_at) < 0.3, "your body stays put (and can be shot) while you fly")
		check(not p.weapons.vm_root.visible, "your gun and arms stay home: they don't ride along with the camera")
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": to_bot}), "FIRE / the button again shoots the tracking dart")
	await _wait(3)
	check(bot.status.has("revealed"), "the dart reveals the enemy it hits")
	await _wait(_secs_a(4.2))
	drones = w.effects.values().filter(func(e): return e is AbilityWorld.Drone and is_instance_valid(e) and not e.is_queued_for_deletion())
	check(drones.is_empty() and p.drone == null, "the drone ends after 4 s and your view snaps back")
	await _wait(2)
	check(p.weapons.vm_root.visible, "your gun is back in your hands")
	p.kit.fill_for_training()
	w.activate(p, "C", {"origin": p.eye_position(), "dir": to_bot})
	await _wait(40)
	drones = w.effects.values().filter(func(e): return e is AbilityWorld.Drone and is_instance_valid(e))
	check(drones.size() == 1 and drones[0].health.health == 100, "drone has 100 HP")
	if drones.size() == 1:
		drones[0].health.take_hit({"amount": 150, "zone": "body", "attacker": "x", "weapon": "x", "distance": 5.0, "from": Vector3.ZERO})
		await _wait(5)
		drones = w.effects.values().filter(func(e): return e is AbilityWorld.Drone and is_instance_valid(e) and not e.is_queued_for_deletion())
		check(drones.is_empty(), "it can be shot down")

	# --- Aria: updraft, dash, blade storm
	range_scene.set_agent("aria")
	p.global_position = range_scene.map.player_spawn.origin
	p.velocity = Vector3.ZERO
	await _wait(30)
	var y0 := p.global_position.y
	check(w.activate(p, "Q", {}), "Highglide used")
	await _wait(25)
	check(p.global_position.y > y0 + 1.8, "Highglide launches high (%.1f m)" % (p.global_position.y - y0))
	await _wait(90)
	var x0 := p.global_position
	PlayerInput.move = Vector2(1, 0)
	await _wait(1)
	check(w.activate(p, "E", {}), "Excel dash used")
	await _wait(14)
	PlayerInput.move = Vector2.ZERO
	var dashed := Vector2(p.global_position.x - x0.x, p.global_position.z - x0.z).length()
	check(dashed > 6.0, "Excel dashes ~7.5 m in the move direction (%.1f m)" % dashed)
	await _wait(30)
	bot.status.clear()
	if not bot.health.alive:
		await _wait(130)
	p.global_position = bot.global_position + Vector3(0, 0, 8)
	p.velocity = Vector3.ZERO
	await _wait(5)
	check(w.activate(p, "X", {"origin": p.eye_position(), "dir": Vector3(0, 0, -1)}), "Enraged Gust used")
	await _wait(3)
	check(bot.status.has("float") and bot.status.time_left("float") > 3.5, "an enemy in the gust's line floats for 4 s")
	check(not bot.status.can_act(), "floating enemies can't shoot or use abilities")
	check(not p.status.has("float"), "Aria herself stays on the ground")
	await _wait(_secs_a(4.2))
	check(not bot.status.has("float"), "the float wears off")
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
	# 8 agents now: make sure a Shifa is on the roster for this test.
	m2.setup({"mode": "swiftplay", "side": "attack", "human": false, "agents": ["shifa", "aria", "scout", "major", "vatic"],
		"overrides": {"buy_time": 0.5}})
	await _wait(60)
	var sage_stats: CombatantStats = null
	var mate: CombatantStats = null
	for s in m2.stats:
		if s.agent_id == "shifa" and sage_stats == null:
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


func _secs_a(t: float) -> int:
	return int(t * 60.0)
