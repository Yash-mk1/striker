extends Node
## Automated tests. Run headless:
##   godot --headless --path . res://tests/test_runner.tscn
## Exits with code 0 when everything passes, 1 otherwise.

var _passed := 0
var _failed := 0
var _section := ""
var pin: Node
var ev: Node


func _ready() -> void:
	# Autoloads are created as children of root before this runs.
	await get_tree().process_frame
	await get_tree().process_frame
	pin = get_tree().root.get_node("PlayerInput")
	ev = get_tree().root.get_node("Events")
	_unit_tests()
	await _scene_tests()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(name: String) -> void:
	_section = name
	print("\n-- %s" % name)


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func approx(a: float, b: float, eps := 0.01) -> bool:
	return absf(a - b) <= eps


func gd() -> Node:
	return get_tree().root.get_node("GameData")


# --------------------------------------------------------------------- unit tests

func _unit_tests() -> void:
	var G := gd()
	var raptor: Dictionary = G.weapon("raptor")
	var kestrel: Dictionary = G.weapon("kestrel")
	var sidekick: Dictionary = G.weapon("sidekick")
	var op: Dictionary = G.weapon("longbow")
	var hammer: Dictionary = G.weapon("hammer")

	section("Weapon data")
	check(G.weapon_order.size() == 10, "10 weapons loaded incl. Leech and Innate Hunter (got %d)" % G.weapon_order.size())
	for id in G.weapon_order:
		var w: Dictionary = G.weapon(id)
		for key in ["name", "slot", "fire_mode", "fire_rate", "damage", "spread", "recoil", "ads"]:
			if not w.has(key):
				check(false, "%s has %s" % [id, key])
	check(G.weapons_for_slot("primary").size() == 4, "4 primaries")
	check(G.weapons_for_slot("sidearm").size() == 3, "3 sidearms")

	section("Damage & falloff")
	check(DamageModel.damage_for(raptor, "head", 49.0) == 160, "Raptor head 160 at 49 m (no falloff)")
	check(DamageModel.damage_for(kestrel, "head", 10.0) == 156, "Kestrel head 156 at 10 m")
	check(DamageModel.damage_for(kestrel, "head", 20.0) == 140, "Kestrel head 140 at 20 m")
	check(DamageModel.damage_for(kestrel, "head", 40.0) == 124, "Kestrel head 124 at 40 m")
	check(DamageModel.damage_for(sidekick, "body", 35.0) == 22, "Sidekick body falls off to 22 past 30 m")
	check(DamageModel.damage_for(raptor, "leg", 5.0) == 34, "Raptor leg 34")

	section("Health & armor")
	var r := DamageModel.apply(100, 50, 160, 1.0)
	check(r.lethal, "Raptor headshot kills through heavy armor")
	var hp := 100
	var ar := 50
	for i in 3:
		var x := DamageModel.apply(hp, ar, 40, 1.0)
		hp = x.health
		ar = x.armor
	check(hp > 0, "3 Raptor body shots do not kill 100 HP + 50 armor (hp=%d)" % hp)
	var x4 := DamageModel.apply(hp, ar, 40, 1.0)
	check(x4.lethal, "4th Raptor body shot kills")
	var half := DamageModel.apply(100, 25, 40, 0.66)
	check(half.armor_dealt == 25 and half.health == 85, "absorb ratio 0.66: armor soaks 25, 15 to health")
	check(DamageModel.apply(100, 0, 26, 1.0).health == 74, "no armor: full damage to health")
	var one_tap := DamageModel.apply(100, 50, DamageModel.damage_for(hammer, "head", 20), 1.0)
	check(one_tap.lethal, "Hammer headshot one-taps heavy armor")

	section("Wall penetration")
	var pen: Dictionary = G.penetration
	check(approx(DamageModel.penetration_mult(pen, "low", 0.2), 0.5), "low pen goes through 0.2 m at 50%")
	check(DamageModel.penetration_mult(pen, "low", 0.45) < 0.0, "low pen blocked by 0.45 m")
	check(DamageModel.penetration_mult(pen, "medium", 0.45) > 0.0, "medium pen goes through 0.45 m")
	check(DamageModel.penetration_mult(pen, "high", 1.0) < 0.0, "1 m concrete blocks high pen")

	section("Spread vs movement")
	var ws: float = G.p("walk_speed")
	var rs: float = G.p("run_speed")
	var still := Ballistics.spread_deg(raptor, 0.0, true, false, false, 0.0, ws, rs)
	var walk := Ballistics.spread_deg(raptor, ws, true, false, false, 0.0, ws, rs)
	var run := Ballistics.spread_deg(raptor, rs, true, false, false, 0.0, ws, rs)
	var air := Ballistics.spread_deg(raptor, 0.0, false, false, false, 0.0, ws, rs)
	var crouch := Ballistics.spread_deg(raptor, 0.0, true, true, false, 0.0, ws, rs)
	var spray5 := Ballistics.spread_deg(raptor, 0.0, true, false, false, 5.0, ws, rs)
	check(approx(still, float(GameData.weapon("raptor").spread.base)), "standing first shot = base spread %.2f deg (got %.3f)" % [float(GameData.weapon("raptor").spread.base), still])
	check(walk > still and run > walk, "run > walk > standing (%.2f > %.2f > %.2f)" % [run, walk, still])
	check(run >= 2.0 and run > still * 10.0, "running is very inaccurate (%.2f deg)" % run)
	check(air > run, "jumping is the least accurate (%.2f)" % air)
	check(crouch < still, "crouching tightens spread")
	check(spray5 > still, "spraying widens spread")
	check(approx(Ballistics.spread_deg(op, 0.0, true, false, true, 0.0, ws, rs), 0.0), "Longbow scoped & still = perfect")
	check(Ballistics.spread_deg(op, 0.0, true, false, false, 0.0, ws, rs) >= 3.0, "Longbow unscoped is inaccurate")
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var fwd := Vector3.FORWARD
	var max_dev := 0.0
	for i in 500:
		var d := Ballistics.apply_spread(fwd, 2.0, rng)
		max_dev = maxf(max_dev, rad_to_deg(fwd.angle_to(d)))
	check(max_dev <= 2.001 and max_dev > 1.5, "spread cone stays within half-angle (max %.2f)" % max_dev)

	section("Recoil pattern: up, then left, then right (every gun)")
	rng.seed = 2
	check(Ballistics.recoil_offset(raptor, 0, rng) == Vector2.ZERO, "first bullet has no recoil")
	var signatures := {}
	for id in ["sidekick", "hush", "hammer", "wasp", "kestrel", "raptor"]:
		var w: Dictionary = G.weapon(id)
		var rc: Dictionary = w.recoil
		var climb := int(rc.climb_shots)
		var lft := int(rc.left_shots)
		var rgt := int(rc.right_shots)
		var top := Ballistics.recoil_path_point(w, climb)
		var left_end := Ballistics.recoil_path_point(w, climb + lft)
		var right_end := Ballistics.recoil_path_point(w, climb + lft + rgt)
		var up_ok := top.y > Ballistics.recoil_path_point(w, 1).y and absf(top.x) < 0.001
		check(up_ok, "%s: climbs straight up for %d shots" % [id, climb])
		check(left_end.x < -0.1, "%s: then swings left (%.2f deg)" % [id, left_end.x])
		check(right_end.x > left_end.x + 0.5 and right_end.x > 0.0, "%s: then swings right (%.2f deg)" % [id, right_end.x])
		signatures[id] = [top, left_end, right_end]
	var unique := true
	var ids := signatures.keys()
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			if signatures[ids[i]] == signatures[ids[j]]:
				unique = false
	check(unique, "every gun has its own spray pattern")
	var long_spray := Ballistics.recoil_path_point(raptor, 25)
	check(long_spray.x > -2.5 and long_spray.x < 2.0, "long sprays keep sweeping inside the left/right range (%.2f)" % long_spray.x)

	section("Weapon state: ammo, fire rate, reload")
	var st := WeaponState.new(raptor)
	check(st.ammo == 25 and st.reserve == 50, "Raptor starts 25/50")
	check(st.can_fire(), "can fire when ready")
	st.consume_shot()
	check(st.ammo == 24, "ammo decrements")
	check(not st.can_fire(), "fire-rate cooldown blocks next shot")
	st.tick(1.0 / 9.75 + 0.001)
	check(st.can_fire(), "can fire after 1/fire_rate seconds")
	check(st.start_reload(), "reload starts with partial mag")
	st.tick(1.0)
	check(st.reloading, "still reloading at 1.0 s")
	var done := st.tick(1.6)
	check(done and st.ammo == 25 and st.reserve == 49, "reload refills from reserve (25/49)")
	check(not st.start_reload(), "cannot reload a full mag")
	for i in 10:
		st.consume_shot()
		st.cooldown = 0.0
	check(st.spray >= 9.0, "spray index grows while firing")
	for i in 60:
		st.tick(1.0 / 60.0)
	check(st.spray < 0.5 and st.shots_in_burst == 0, "spray recovers after pausing (%.2f)" % st.spray)
	var empty := WeaponState.new(hammer)
	empty.ammo = 0
	empty.reserve = 0
	check(not empty.can_fire() and not empty.can_reload(), "empty with no reserve cannot fire or reload")
	var kn := WeaponState.new(G.weapon("knife"))
	check(kn.is_melee() and kn.can_fire(), "knife always ready, no ammo")


# -------------------------------------------------------------------- scene tests

func _wait(frames: int) -> void:
	for i in frames:
		await get_tree().physics_frame


func _scene_tests() -> void:
	section("Scene: range loads")
	# Drive the player through the same input path the touch controls use.
	get_tree().root.get_node("Settings").force_touch_ui = true
	# Training's infinite ammo is on by default and puts every fired bullet straight back, which hides
	# what the shot and reload checks measure. A fresh machine (CI) has no saved settings, so set it here.
	get_tree().root.get_node("Settings").infinite_ammo = false
	var packed: PackedScene = load("res://scenes/range.tscn")
	var main := packed.instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await _wait(10)
	var player: Player = main.player
	check(player != null and player.is_inside_tree(), "player spawned")
	check(main.map.lane_bots.size() >= 16, "lane bots spawned (%d)" % main.map.lane_bots.size())
	check(player.weapons.state().def["id"] == "raptor", "starts with Raptor equipped")
	check(player.health.health == 100 and player.health.armor == 50, "player 100 HP + 50 armor")
	main.set_duel_bot(false)

	section("Scene: movement")
	await _wait(30)
	check(player.is_on_floor(), "player stands on the floor")
	var start := player.global_position
	pin.move = Vector2(0, 1)
	await _wait(60)
	var run_speed := player.horizontal_speed()
	check(approx(run_speed, gd().p("run_speed"), 0.15), "runs at %.2f m/s" % run_speed)
	pin.walk_held = true
	await _wait(30)
	check(approx(player.horizontal_speed(), gd().p("walk_speed"), 0.15), "walks at %.2f m/s" % player.horizontal_speed())
	pin.walk_held = false
	pin.move = Vector2.ZERO
	await _wait(12)
	check(player.horizontal_speed() < 0.3, "stops quickly (counter-strafe) in 0.2 s")
	check(player.global_position.distance_to(start) > 4.0, "moved forward")
	pin.jump_requested = true
	await _wait(10)
	check(player.global_position.y > 0.4, "jump lifts the player (y=%.2f)" % player.global_position.y)
	await _wait(60)
	check(player.is_on_floor(), "lands again")
	pin.crouch_held = true
	await _wait(20)
	check(player.crouched and player.head.position.y < 1.3, "crouch lowers the camera")
	pin.crouch_held = false
	await _wait(20)

	section("Scene: hitscan vs hitboxes")
	var bot: TrainingBot = main.map.lane_bots[0]
	bot.set_armor("none")
	var space := player.get_world_3d().direct_space_state
	var bot_head := bot.global_position + Vector3(0, 1.66, 0)
	var from := bot_head + Vector3(0, 0, 8)
	var res := Ballistics.trace(space, from, (bot_head - from).normalized(), 50.0, "high", gd().penetration, player.hitbox_rids())
	check(res.hitbox != null and res.hitbox.zone == "head", "ray at head hits head hitbox")
	var bot_leg := bot.global_position + Vector3(0, 0.4, 0)
	from = bot_leg + Vector3(0, 0, 8)
	res = Ballistics.trace(space, from, (bot_leg - from).normalized(), 50.0, "high", gd().penetration, player.hitbox_rids())
	check(res.hitbox != null and res.hitbox.zone == "leg", "ray at legs hits leg hitbox")

	section("Scene: shooting the player's gun")
	player.global_position = bot.global_position + Vector3(0, 0, 10)
	player.velocity = Vector3.ZERO
	player.rotation = Vector3.ZERO
	await _wait(20)
	# Aim at the head: pitch so the camera looks at the bot head.
	var eye := player.eye_position()
	var to_head := bot_head - eye
	player.look_at(Vector3(bot_head.x, player.global_position.y, bot_head.z), Vector3.UP)
	var pitch := rad_to_deg(atan2(to_head.y, Vector2(to_head.x, to_head.z).length()))
	player.head.rotation_degrees.x = pitch
	player.set("_pitch", pitch)
	await _wait(5)
	var kills := []
	var cb := func(info): kills.append(info)
	ev.kill.connect(cb)
	var ammo_before: int = player.weapons.state().ammo
	pin.fire_held = true
	await _wait(2)
	pin.fire_held = false
	await _wait(5)
	check(player.weapons.state().ammo == ammo_before - 1, "one tap fires one bullet")
	check(kills.size() == 1 and kills[0].get("headshot", false), "first-shot Raptor headshot kills the bot")
	await _wait(140)
	check(bot.health.alive and bot.health.health == 100, "bot respawns with full health")

	section("Scene: wall penetration in the map")
	var wood_bot: TrainingBot = null
	var concrete_bot: TrainingBot = null
	for b in main.map.lane_bots:
		if b.bot_name == "Wall Bot":
			if wood_bot == null:
				wood_bot = b
			else:
				concrete_bot = b
	var body := wood_bot.global_position + Vector3(0, 1.2, 0)
	from = body + Vector3(0, 0, 8)
	res = Ballistics.trace(space, from, Vector3(0, 0, -1), 50.0, "low", gd().penetration, player.hitbox_rids())
	check(res.hitbox != null and approx(res.damage_mult, 0.5), "Sidekick-class bullet passes wood at 50%")
	body = concrete_bot.global_position + Vector3(0, 1.2, 0)
	from = body + Vector3(0, 0, 8)
	res = Ballistics.trace(space, from, Vector3(0, 0, -1), 50.0, "high", gd().penetration, player.hitbox_rids())
	check(res.hitbox == null, "1 m concrete stops even high-penetration rounds")

	section("Scene: reload & switching")
	player.global_position = main.map.player_spawn.origin
	await _wait(5)
	# Own the setup: make sure the primary is in hand with a part-empty magazine, so this does not
	# depend on how many shots the scene above managed to fire on a slow machine.
	if player.weapons.current != 0:
		pin.switch_slot = 0
		await _wait(10)
	var rs: WeaponState = player.weapons.state()
	rs.cancel_reload()
	rs.ammo = 10
	pin.reload_requested = true
	for i in 30:
		await _wait(1)
		if rs.reloading:
			break
	check(rs.reloading, "reload started")
	for i in 600:
		await _wait(1)
		if not rs.reloading:
			break
	check(player.weapons.state().ammo == 25, "mag full after reload")
	pin.switch_slot = 1
	await _wait(3)
	check(player.weapons.state().def["id"] == "sidekick", "switched to sidearm")
	pin.switch_slot = 2
	await _wait(3)
	check(player.weapons.state().is_melee(), "switched to knife")
	pin.switch_slot = 0
	await _wait(3)

	section("Scene: player death & respawn")
	main.set_duel_bot(true)
	var duel: TrainingBot = main.map.duel_bot
	duel.aim_error_deg = 0.0
	duel.reaction_time = 0.05
	player.set_armor_kind("none")
	var deaths := []
	var dcb := func(info): deaths.append(info)
	ev.player_died.connect(dcb)
	player.global_position = duel.global_position + Vector3(0, 0, 8)
	await _wait(150)
	check(deaths.size() >= 1, "duel bot shoots and kills the player")
	check(deaths.size() >= 1 and deaths[0].get("attacker") == "Duel Bot", "death credited to Duel Bot")
	check(not player.health.alive, "player is dead (respawn pending %.1f s)" % player.respawn_seconds_left())
	ev.player_died.disconnect(dcb)
	main.set_duel_bot(false)
	await _wait(int(gd().p("respawn_time") * 60) + 20)
	check(player.health.alive and player.health.health == 100, "player respawns with full health")

	ev.kill.disconnect(cb)
	main.queue_free()
	await _wait(2)
