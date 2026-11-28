extends Node
## Screenshot: defenders waiting in their own spawn behind blue barriers (needs xvfb).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots_spawn/")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	GameData.match_setup = {"mode": "swiftplay", "side": "defend", "difficulty": "normal", "human": true, "agent": "shifa",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var cam := Camera3D.new()
	ms.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 22, -52)
	cam.look_at(Vector3(0, 0, -34), Vector3.UP)
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots_spawn/defender_spawn.png")
	get_tree().quit()
