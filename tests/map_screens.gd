extends Node
## Screenshots: defender on site at round start, Shatterflash far-side glow (needs xvfb).
const OUT := "user://shots_fixes/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "defend", "difficulty": "normal", "human": true, "agent": "tremor",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	await _f(20)
	await _shot("04_defender_on_site")
	# Shatterflash: stand in A main facing the choke wall corner, place the charge, look from the far side.
	var m: MatchManager = ms.manager
	m.phase = MatchManager.Phase.COMBAT
	var p: Player = m.human
	m.map.set_barriers(false)
	# The wall between A Main Choke and A Link is 4 m thick: charge it from the choke side...
	p.global_position = Vector3(-28, 0.05, -5)
	p.rotation = Vector3.ZERO
	p.rotation.y = deg_to_rad(-90)   # face east (+X)
	await _f(10)
	p.kit.charges.Q = 2
	m.world.activate(p, "Q", {"origin": p.eye_position(), "dir": Vector3(1, 0, 0)})
	# Software rendering here runs at ~2 fps: hold the charge so it can be photographed.
	for e in m.world.effects.values():
		if e is AbilityWorld.FlashCharge:
			e.duration = 999.0
			e.t = 0.45
			e.set_process(false)
			e.set_physics_process(false)
			e.step(0.0)
	await _f(3)
	await _shot("05_flashpoint_near_side")
	# ...and see it from the far side (A Link), where it will burst out.
	p.global_position = Vector3(-17, 0.05, -5)
	p.rotation = Vector3.ZERO
	p.rotation.y = deg_to_rad(90)    # face west (-X), toward the wall
	await _f(4)
	await _shot("06_flashpoint_far_side_glow")
	get_tree().quit()

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
