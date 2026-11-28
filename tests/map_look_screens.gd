extends Node
## Screenshots of the dressed map + draw-call/triangle counts per view (needs xvfb).
const OUT := "user://shots_look/"
const VIEWS := [
	["01_a_site", Vector3(-20, 1.7, -18), Vector3(-35, 1.6, -17)],
	["02_b_site", Vector3(20, 1.7, -18), Vector3(35, 1.8, -17)],
	["03_library", Vector3(0, 1.7, 9.5), Vector3(0, 2.6, 0)],
	["04_court_to_link", Vector3(-2, 1.7, -7), Vector3(-18, 1.6, -7)],
	["05_mid_hall", Vector3(0, 1.7, 33), Vector3(0, 1.5, 10)],
	["06_a_main", Vector3(-31, 1.7, 40), Vector3(-31, 1.6, 0)],
	["07_def_spawn", Vector3(0, 1.7, -32), Vector3(0, 2.0, -48)],
	["08_overview", Vector3(0, 55, 48), Vector3(0, 0, -6)],
	["09_link_bend", Vector3(-14, 1.7, -8), Vector3(-14, 1.6, -22)],
	["10_link_to_site", Vector3(-15, 1.7, -20), Vector3(-30, 1.6, -19)],
]
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	var q := int(OS.get_environment("SF_QUALITY")) if OS.get_environment("SF_QUALITY") != "" else 1
	Settings.quality = q
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.0).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var m: MatchManager = ms.manager
	print("dressing ", m.map.dressing_stats)
	for b in m.bodies.values():
		(b as Node3D).visible = false   # map-only numbers (agents measured separately)
		(b as Node).set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 75
	ms.add_child(cam)
	cam.current = true
	for v in VIEWS:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		for i in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(OUT + v[0] + ".png")
		print("VIEW %s draws=%d tris=%d objs=%d" % [v[0],
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
	get_tree().quit()
