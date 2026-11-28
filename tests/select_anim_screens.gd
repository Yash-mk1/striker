extends Node
const OUT := "user://shots_selanim/"
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.tutorial_done = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.5).timeout
	var sel: AgentSelect = get_tree().current_scene.open_agent_select()
	await get_tree().create_timer(0.15).timeout
	await _shot("01_opening")
	await get_tree().create_timer(1.5).timeout
	sel.select("blaze")
	await get_tree().create_timer(0.25).timeout
	await _shot("02_walk_in")
	await get_tree().create_timer(0.9).timeout
	await _shot("03_settled")
	sel.lock()
	await get_tree().create_timer(0.2).timeout
	await _shot("04_lock_slam")
	await get_tree().create_timer(0.5).timeout
	await _shot("05_locked")
	get_tree().quit()
