extends Node
## Screenshots of the agent select (xvfb).
const OUT := "user://shots_select/"
func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(2.0).timeout
	var mm = get_tree().current_scene
	await _shot("01_main_menu_card")
	var sel: AgentSelect = mm.open_agent_select()
	await get_tree().create_timer(2.5).timeout
	await _shot("02_agent_select")
	sel.select("scout") if GameData.agents.has("scout") else sel.select(GameData.agent_order[4])
	sel._show_ability("E")
	sel._stage.inspect_yaw = 0.5
	await get_tree().create_timer(0.6).timeout
	await _shot("03_agent_select_other")
	sel.lock()
	await get_tree().create_timer(1.2).timeout
	await _shot("04_menu_after_lock")
	get_tree().quit()
