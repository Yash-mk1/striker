extends Node3D
## Renders the four agent body styles side by side (needs xvfb).
func _ready() -> void:
	var sun := WorldStyle.environment(self)
	var floor_mat := WorldStyle.surface(Color(0.4, 0.42, 0.45))
	WorldStyle.static_box(self, Vector3(0, -0.5, 0), Vector3(20, 1, 20), floor_mat)
	var styles := ["duelist", "controller", "initiator", "sentinel"]
	var anims := ["idle", "run", "crouch", "walk"]
	for i in styles.size():
		var scene: PackedScene = load("res://models/characters/agent_%s.glb" % styles[i])
		var inst := scene.instantiate() as Node3D
		add_child(inst)
		inst.position = Vector3(-2.4 + i * 1.6, 0, 0)
		var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
		print(styles[i], " anims: ", ap.get_animation_list() if ap else "NONE")
		if ap:
			ap.play(anims[i])
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(0, 1.3, 4.2)
	cam.look_at(Vector3(0, 1.0, 0))
	cam.current = true
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://agent_preview.png")
	# Back view
	cam.position = Vector3(0, 1.3, -4.2)
	cam.look_at(Vector3(0, 1.0, 0))
	await get_tree().create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://agent_preview_back.png")
	get_tree().quit()
