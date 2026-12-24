extends Node3D
## Blaze's Firewall: today's particles (left) next to the Effekseer one (right), same moment, on the phone's renderer.
##   godot --rendering-method mobile --fixed-fps 60 --path . res://tests/firewall_compare.tscn       (a screen or xvfb)
## Pictures -> user://shots_fw/ , and what each wall adds in draw calls and triangles.
const OUT := "user://shots_fw/"
var cam: Camera3D


func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wall(new_look: bool, at: Vector3, seconds := 8.0) -> Node3D:
	Settings.new_fx = new_look
	var w := AbilityWorld.FireWall.new()
	w.authority = false
	w.spec = {"pos": at, "yaw": PI, "length": 12.0, "height": 4.5, "duration": seconds, "travel": 24.0, "dps": 0.0, "heal": 0.0}
	add_child(w)
	return w


func _cost() -> Array:
	var s := [0.0, 0.0]
	for i in 20:
		await RenderingServer.frame_post_draw
		s[0] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME) / 20.0
		s[1] += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 20.0
	return s


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color(0.45, 0.62, 0.85)
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color(0.6, 0.62, 0.72)
	we.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.light_color = Color(1.0, 0.93, 0.8)
	add_child(sun)
	for b in [[Vector3(0, -0.1, -8), Vector3(40, 0.2, 40), Color(0.62, 0.55, 0.46)], [Vector3(0, 4, -20), Vector3(40, 8, 1), Color(0.72, 0.5, 0.36)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.mesh.size = b[1]
		mi.position = b[0]
		mi.material_override = StandardMaterial3D.new()
		mi.material_override.albedo_color = b[2]
		add_child(mi)
	cam = Camera3D.new()
	cam.fov = 70
	add_child(cam)
	_run()


func _run() -> void:
	var keep := Settings.new_fx
	print("Effekseer ", Efk.available(), ", ", RenderingServer.get_current_rendering_method())
	cam.look_at_from_position(Vector3(0, 1.7, 7.5), Vector3(0, 2.3, -4), Vector3.UP)
	await _wait(10)
	cam.look_at_from_position(Vector3(1.6, 1.6, -2.0), Vector3(0, 2.0, -6.0), Vector3.UP)
	await _wait(5)
	var e0 := Time.get_ticks_usec()
	for i in 90:
		await RenderingServer.frame_post_draw
	print("CLOSE nothing: %.1f ms" % ((Time.get_ticks_usec() - e0) / 90000.0))
	cam.look_at_from_position(Vector3(0, 1.7, 7.5), Vector3(0, 2.3, -4), Vector3.UP)
	# What each costs, alone
	for n in [false, true]:
		var before := await _cost()
		var w := _wall(n, Vector3(0, 0, 0))
		await _wait(110)
		var c := await _cost()
		print("COST ", "new" if n else "old", ": +%d draw calls, +%d triangles" % [roundi(c[0] - before[0]), roundi(c[1] - before[1])])
		# Fill cost where it is worst: right up against the wall, which then covers the whole picture
		cam.look_at_from_position(Vector3(1.6, 1.6, -2.0), Vector3(0, 2.0, -6.0), Vector3.UP)
		await _wait(5)
		var t0 := Time.get_ticks_usec()
		for i in 90:
			await RenderingServer.frame_post_draw
		print("CLOSE ", "new" if n else "old", ": %.1f ms a frame here" % ((Time.get_ticks_usec() - t0) / 90000.0))
		cam.look_at_from_position(Vector3(0, 1.7, 7.5), Vector3(0, 2.3, -4), Vector3.UP)
		w.queue_free()
		await _wait(80)
	_wall(false, Vector3(-3.6, 0, 1))
	_wall(true, Vector3(3.6, 0, 1))
	await _wait(14)
	await _snap("1_race")
	await _wait(110)
	await _snap("2_side")
	await _wait(12)
	await _snap("2_side_b")
	cam.look_at_from_position(Vector3(0, 1.6, -4.0), Vector3(-4, 2.2, -7.0), Vector3.UP)
	await _wait(3)
	await _snap("3_close_old")
	cam.look_at_from_position(Vector3(0, 1.6, -4.0), Vector3(4, 2.2, -7.0), Vector3.UP)
	await _wait(3)
	await _snap("3_close_new")
	cam.look_at_from_position(Vector3(0, 1.7, 7.5), Vector3(0, 2.3, -4), Vector3.UP)
	await _wait(480 - 14 - 110 - 12 - 6 - 12)
	await _snap("4_dying")
	Settings.new_fx = keep
	get_tree().quit()
