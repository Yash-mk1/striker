extends Node
## Screenshot of Phoenix's curve button in Training (needs xvfb).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots_fixes/")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.5).timeout
	get_tree().current_scene.set_agent("phoenix")
	PlayerInput.curve_side = -1.0
	for i in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots_fixes/03_curve_button.png")
	get_tree().quit()
