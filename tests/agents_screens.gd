extends Node
## Every agent on a neutral street corner of Foundry: a line-up, faces and torsos, and frames of each animation.
## AG_SHOTS=lineup,face,anim  AG_ONLY=aria,blaze  (needs a GPU or lavapipe)
const OUT := "user://shots_agents2/"
const IDS := ["aria", "blaze", "major", "vatic", "scout", "tremor", "shifa", "deon"]
var cam := Camera3D.new()


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	Settings.quality = int(OS.get_environment("LOOK_QUALITY")) if OS.has_environment("LOOK_QUALITY") else 2
	var want := OS.get_environment("AG_SHOTS").split(",", false)
	var only := OS.get_environment("AG_ONLY").split(",", false)
	FoundryMap.use("foundry")
	var map := FoundryMap.new()
	add_child(map)
	map.build()
	Settings.apply_quality(get_viewport(), map.sun)
	add_child(cam)
	cam.fov = 40.0
	cam.current = true
	var ids := IDS.filter(func(i): return only.is_empty() or i in only)
	var bodies := []
	for i in ids.size():
		var b := AgentVisuals.body(GameData.agent(ids[i]), Color(0.25, 0.6, 1.0) if i % 2 == 0 else Color(1.0, 0.3, 0.25))
		add_child(b)
		b.position = Vector3(-36.0 + i * 1.1, 0.0, -17.0)
		b.rotation.y = PI
		var ap := b.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play("idle")
		bodies.append([ids[i], b, ap])
	await _f(8)
	if want.is_empty() or "lineup" in want:
		var cx: float = -36.0 + (ids.size() - 1) * 0.55
		cam.position = Vector3(cx, 1.25, -17.0 - 1.0 * ids.size() - 1.2)
		cam.look_at(Vector3(cx, 0.95, -17.0))
		await _shot("lineup")
	if want.is_empty() or "face" in want:
		for e in bodies:
			var p: Vector3 = e[1].position
			for q in bodies:
				q[1].visible = q == e
			cam.position = p + Vector3(0.12, 1.66, -0.95)
			cam.look_at(p + Vector3(0, 1.58, 0))
			await _shot("face_" + str(e[0]))
			cam.position = p + Vector3(-1.1, 1.3, -2.6)
			cam.look_at(p + Vector3(0, 0.95, 0))
			await _shot("body_" + str(e[0]))
	if "anim" in want:
		var e: Array = bodies[0]
		var ap: AnimationPlayer = e[2]
		for q in bodies:
			q[1].visible = q == e
		cam.position = e[1].position + Vector3(2.6, 1.2, -1.6)
		cam.look_at(e[1].position + Vector3(0, 0.95, 0))
		for a in ap.get_animation_list():
			ap.play(a)
			for k in 6:
				ap.seek(ap.get_animation(a).length * k / 6.0, true)
				ap.pause()
				await _shot("anim_%s_%d" % [a, k])
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await _f(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("VIEW ", n)
