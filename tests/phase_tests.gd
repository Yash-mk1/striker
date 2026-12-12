extends Node
## Hardening: lag compensation, movement check, rate limits, performance governor.
## Run: godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/phase_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	await get_tree().process_frame
	await _lag_tests()
	_perf_tests()
	await _tutorial_tests()
	_misc_tests()
	await _training_unlimited_tests()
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


func _lag_tests() -> void:
	section("Lag compensation and host checks")
	var roster := []
	for i in 10:
		roster.append({"id": i, "name": "P%d" % i, "team": 0 if i < 5 else 1, "peer": 2 if i == 0 else 0,
			"is_bot": i != 0, "agent": GameData.agent_order[i % GameData.agent_order.size()]})
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.guard.record_always = true
	m.setup({"mode": "swiftplay", "side": "attack", "roster": roster, "my_peer": 1, "human": false,
		"overrides": {"buy_time": 0.2, "round_time": 300.0}})
	await _wait(30)
	check(m.phase == MatchManager.Phase.COMBAT, "combat")
	var shooter: BotCombatant = m.bodies[0]
	var target: BotCombatant = m.bodies[5]
	check(shooter.controller == "remote", "player 0 is a friend's phone (remote)")
	for s in m.stats:
		if s.id != 0:
			m.bodies[s.id].controller = "test"
			if s.id != 5:
				m.bodies[s.id].global_position = Vector3(40, 0.05, 40 + s.id)
	shooter.global_position = Vector3(0, 0.05, 20)
	target.global_position = Vector3(0, 0.05, 10)
	await _wait(20)
	var then := target.global_position + Vector3(0, 1.15, 0)
	# The target strafes 3 m to the side over 200 ms after the friend saw it.
	for i in 12:
		target.global_position.x += 0.25
		await get_tree().physics_frame
	var eye := shooter.eye_position()
	var dir := (then - eye).normalized()
	var hit_now := Ballistics.trace(m.get_world_3d().direct_space_state, eye, dir, 100.0, "low", GameData.penetration, shooter.hitbox_rids(), 0)
	check(hit_now.hitbox == null, "without rewind the shot misses (target already moved 3 m)")
	var hit_back: Dictionary = m.guard.with_rewind(0, 200, func():
		return Ballistics.trace(m.get_world_3d().direct_space_state, eye, dir, 100.0, "low", GameData.penetration, shooter.hitbox_rids(), 0))
	check(hit_back.hitbox != null and hit_back.hitbox.entity == target, "with 200 ms rewind it hits where the friend saw them")
	check(absf(target.global_position.x - 3.0) < 0.01, "everyone is put back afterwards (x %.2f)" % target.global_position.x)
	var hb_back := Ballistics.trace(m.get_world_3d().direct_space_state, eye, ((target.global_position + Vector3(0, 1.15, 0)) - eye).normalized(),
		100.0, "low", GameData.penetration, shooter.hitbox_rids(), 0)
	check(hb_back.hitbox != null, "and their hitboxes are back too")
	check(Net.rewind_ms(2) == 100 and Net.rewind_ms(99) == 100, "rewind = half the ping + 100 ms smoothing")
	Net.rtt[2] = 120
	check(Net.rewind_ms(2) == 160, "120 ms ping -> 160 ms rewind")
	Net.rtt[2] = 2000
	check(Net.rewind_ms(2) == 300, "capped at 300 ms")
	Net.rtt.clear()

	# Movement check
	shooter.set_meta("move_free_until", 0)
	m.guard.last_move.clear()
	m.apply_remote_input(2, {"p": Vector3(0, 0.05, 20)})
	await _wait(6)
	m.apply_remote_input(2, {"p": Vector3(0.6, 0.05, 20)})
	check(m.guard.move_rejects == 0, "walking-speed movement is accepted")
	await _wait(2)
	m.apply_remote_input(2, {"p": Vector3(25, 0.05, 20)})
	check(m.guard.move_rejects == 1, "a 25 m jump in one update is rejected")
	shooter.set_meta("move_free_until", Time.get_ticks_msec() + 1000)
	m.apply_remote_input(2, {"p": Vector3(25, 0.05, 20)})
	check(m.guard.move_rejects == 1, "but allowed right after an ability or respawn moved them")

	# Rate limits
	var n := 0
	for i in 10:
		if m.guard.rate_ok(2, "ability", 150):
			n += 1
	check(n == 1, "ability requests are limited (1 of 10 instant requests accepted)")
	root.queue_free()
	await _wait(3)


func _perf_tests() -> void:
	section("Performance governor")
	var vp := SubViewport.new()
	add_child(vp)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	Settings.quality = 1
	Settings.render_scale = 0.0
	Settings.fps_cap = 60
	Settings.auto_quality = true
	var g := PerfGovernor.attach(self, vp, sun)
	check(Engine.max_fps == 60, "FPS cap applied (60)")
	check(absf(vp.scaling_3d_scale - 0.8) < 0.01, "medium quality renders at 80%")
	for i in 6:
		g.feed(40.0, 0.5)
	check(g.level == 0, "a short dip does nothing")
	for i in 4:
		g.feed(40.0, 0.5)
	check(g.level == 1 and absf(vp.scaling_3d_scale - 0.7) < 0.01, "4 s under 48 FPS lowers resolution a step (70%%)")
	for i in 16:
		g.feed(40.0, 0.5)
	check(g.level == 3 and absf(vp.scaling_3d_scale - 0.5) < 0.01 and sun.shadow_enabled, "down to 50%% first, shadows still on")
	for i in 8:
		g.feed(40.0, 0.5)
	check(g.level == 4 and not sun.shadow_enabled, "then shadows go off")
	check(vp.msaa_3d == Viewport.MSAA_2X, "anti-aliasing still on")
	for i in 8:
		g.feed(40.0, 0.5)
	check(g.level == 5 and vp.msaa_3d == Viewport.MSAA_DISABLED and vp.mesh_lod_threshold > Settings.lod_threshold(), "last step: no anti-aliasing, simpler far meshes")
	for i in 60:
		g.feed(60.0, 0.5)
	check(g.level == 4 and vp.msaa_3d == Viewport.MSAA_2X, "smooth again: anti-aliasing comes back first")
	for i in 60:
		g.feed(60.0, 0.5)
	check(g.level == 3 and sun.shadow_enabled, "smooth again for 25 s: quality comes back a step")
	Settings.auto_quality = false
	g.feed(60.0, 0.5)
	check(g.level == 0 and absf(vp.scaling_3d_scale - 0.8) < 0.01, "turning auto off restores your setting")
	Settings.render_scale = 0.65
	Settings.apply_quality(vp, sun)
	check(absf(vp.scaling_3d_scale - 0.65) < 0.01, "the resolution slider overrides the preset")
	Settings.render_scale = 0.0
	Settings.auto_quality = true
	Settings.fps_cap = 60



func _tutorial_tests() -> void:
	section("Tutorial in Training")
	Settings.tutorial_done = false
	var rs = load("res://scenes/range.tscn").instantiate()
	add_child(rs)
	await _wait(10)
	var t: Tutorial = rs.start_tutorial()
	await _wait(3)
	check(t.step == 0 and t._title.text.contains("1 / 7"), "starts at step 1 of 7")
	var p: Player = rs.player
	p.global_position += Vector3(4, 0, 0)
	await _wait(3)
	check(t.step == 1, "moving ticks off MOVE")
	for i in 8:
		p.rotate_y(0.3)
		await get_tree().process_frame
	await _wait(2)
	check(t.step == 2, "turning around ticks off LOOK")
	t._on_hit({})
	await _wait(2)
	check(t.step == 3, "hitting a target ticks off SHOOT")
	PlayerInput.ads_active = true
	await _wait(20)
	PlayerInput.ads_active = false
	await _wait(20)
	check(t.step == 4, "aiming ticks off AIM")
	p.weapons.state().ammo = 1
	p.weapons.state().start_reload()
	await _wait(2)
	check(t.step == 5, "reloading ticks off RELOAD")
	await _wait(150)
	PlayerInput.jump_requested = true
	await _wait(8)
	check(t.step >= 6, "jumping ticks off JUMP")
	await _wait(60)
	t.step = 6
	t._begin_step()
	rs.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()})
	await _wait(3)
	check(t.step == 7 and t._basics.visible and t._next_btn.visible, "an ability finishes it and shows how a match works")
	t.finish()
	check(Settings.tutorial_done, "the tutorial isn't offered again")
	rs.queue_free()
	await _wait(3)


func _misc_tests() -> void:
	section("Tailscale, crash log, version")
	check(Net.is_tailscale("100.101.2.3") and Net.is_tailscale("100.64.0.1") and not Net.is_tailscale("100.20.1.1") \
		and not Net.is_tailscale("192.168.1.5"), "Tailscale 100.64-127.x addresses are recognised")
	check(FileAccess.file_exists(Settings.RUN_FLAG), "a running flag exists while the game runs")
	Settings._set_run_flag(false)
	check(not FileAccess.file_exists(Settings.RUN_FLAG), "going to the background / closing removes it")
	Settings._set_run_flag(true)
	check(str(ProjectSettings.get_setting("application/config/version", "")).begins_with("0.2"), "version 0.2.x")
	check(bool(ProjectSettings.get_setting("debug/file_logging/enable_file_logging", false)), "file logging is on (phones too)")



func _training_unlimited_tests() -> void:
	section("Training: unlimited ammo and abilities")
	Settings.infinite_ammo = true
	var rs = load("res://scenes/range.tscn").instantiate()
	add_child(rs)
	await _wait(10)
	var p: Player = rs.player
	var kit: AbilityKit = p.kit
	var before := {}
	for sl in ["C", "Q", "E"]:
		before[sl] = int(kit.charges[sl])
	check(before.C == kit.max_charges("C") and before.Q == kit.max_charges("Q"), "abilities start full")
	rs.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()})
	await _wait(2)
	check(int(kit.charges.C) == before.C, "using an ability doesn't take a charge (%d -> %d)" % [before.C, kit.charges.C])
	check(kit.ult_ready(), "ultimate always ready")
	var st: WeaponState = p.weapons.state()
	var mag := st.ammo
	PlayerInput.fire_held = true
	await _wait(20)
	PlayerInput.fire_held = false
	await _wait(2)
	check(st.ammo == mag, "shooting doesn't empty the magazine (%d / %d)" % [st.ammo, mag])
	# Only the held gun is shown.
	p.weapons.equip(1, true)
	await _wait(3)
	var shown := 0
	for id in p.weapons._models:
		if p.weapons._models[id].visible:
			shown += 1
	check(shown <= 1, "only the gun in your hands is visible (%d)" % shown)
	p.weapons._models["raptor"].visible = true      # simulate a stale model left visible
	await _wait(2)
	check(not p.weapons._models["raptor"].visible, "a stale gun model is hidden again straight away")
	rs.queue_free()
	await _wait(3)

