extends Node
## Pictures of things in motion: both knife cuts frame by frame, the Molotov (held, thrown, flying) and the smoke map's reach.
const OUT := "user://shots_hands/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.0).timeout
	var r = get_tree().current_scene
	var p: Player = r.player
	r.set_duel_bot(false)
	r.set_agent("major")
	if OS.has_environment("HANDS_ONLY_MOLLY"):
		await _molly(r, p)
		get_tree().quit()
		return
	var w: WeaponController = p.weapons
	w.give("knife")
	w.equip(WeaponController.SLOT_NAMES.find("melee"), true)
	Engine.max_fps = 0
	await _f(20)
	# Slow machines render a few frames a second: drive the cut by hand.
	for kind in 2:
		w._swing_kind = kind
		for t in [0.0, 0.17, 0.26, 0.33, 0.4, 0.48, 0.62, 0.85]:
			w._swing = -1.0
			for back in [0.09, 0.07, 0.05, 0.03, 0.015, 0.0]:
				w._swing = maxf(t - back, 0.0)
				var m: Node3D = w._models["knife"]
				var cut: Array = WeaponController.swing_pose(kind, w._swing)
				m.position = WeaponController.MELEE_POS + cut[0]
				m.rotation_degrees = WeaponController.MELEE_ROT + cut[1]
				w._trail.feed(0.012, w._swing > 0.18 and w._swing < 0.56, m.transform * Vector3(0, 0, -0.1), m.transform * Vector3(0, 0.0075, -0.236))
				w.arms.pose(m, -1.0, true)
			w.set_process(false)
			w.set_physics_process(false)
			p.set_physics_process(false)
			await _shot("k%d_%02d" % [kind, int(t * 100)])
	w.set_process(true)
	w.set_physics_process(true)
	p.set_physics_process(true)
	w._swing = -1.0
	w._trail.stop()
	await _molly(r, p)
	r.set_agent("vatic")
	await _f(10)
	PlayerInput.ability_slot = "E"
	await _f(4)
	var tm: TacticalMap = r.tactical
	tm.tap(tm._to_screen(p.global_position + Vector3(-8, 0, -26)))
	await _f(2)
	await _shot("s1_map")
	tm.tap(tm._map_rect().position + Vector2(6, 6))
	await get_tree().process_frame
	await _shot("s2_refused")
	get_tree().quit()


func _molly(_r, p: Player) -> void:
	p.kit.charges["Q"] = 1
	PlayerInput.ability_slot = "Q"
	await _f(14)
	await _shot("m1_held")
	PlayerInput.ability_slot = "Q"
	await _f(2)
	await _shot("m2_throw")
	await _f(1)
	await _shot("m3_throw")
	await _f(16)
	await _shot("m4_after")


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("VIEW ", n)
