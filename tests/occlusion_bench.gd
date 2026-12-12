extends Node
## Draw calls / objects with occlusion culling off vs on from fixed spots. Run under xvfb:
##   xvfb-run godot --rendering-driver opengl3 --path . tests/occlusion_bench.tscn
const SPOTS := [  # position, look-at
	[Vector3(0, 1.6, 42), Vector3(0, 1.4, 0)],
	[Vector3(-31, 1.6, 30), Vector3(-31, 1.4, 0)],
	[Vector3(0, 1.6, -42), Vector3(0, 1.4, 0)],
	[Vector3(-42, 1.6, -10), Vector3(0, 1.4, -10)],
	[Vector3(42, 1.6, -10), Vector3(0, 1.4, -10)],
	[Vector3(0, 1.6, 10), Vector3(20, 1.4, -20)],
]

func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	scene.manager.time_left = 9999.0
	if scene.buy_menu:
		scene.buy_menu.visible = false
	var cam := Camera3D.new()
	cam.fov = 90
	get_tree().root.add_child(cam)
	cam.current = true
	var tot := {false: [0.0, 0.0, 0.0], true: [0.0, 0.0, 0.0]}
	for s in SPOTS:
		cam.global_position = s[0]
		cam.look_at(s[1])
		for occ in [false, true]:
			get_tree().root.use_occlusion_culling = occ
			var c := 0.0
			var o := 0.0
			var p := 0.0
			for f in 5:
				await get_tree().process_frame
				if f >= 3:
					c += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) / 2.0
					o += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME) / 2.0
					p += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 2.0
			print("OCC spot %s occ=%s draws %.0f objects %.0f prims %.0f" % [s[0], occ, c, o, p])
			tot[occ][0] += c / SPOTS.size()
			tot[occ][1] += o / SPOTS.size()
			tot[occ][2] += p / SPOTS.size()
	for occ in [false, true]:
		print("OCC AVG occ=%s draws %.0f objects %.0f prims %.0f" % [occ, tot[occ][0], tot[occ][1], tot[occ][2]])
	get_tree().quit()
