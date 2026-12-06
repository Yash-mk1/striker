extends Node
const OUT := "user://shots_lobby/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	for sc in [["main_menu", "res://scenes/main.tscn"], ["agent_select", ""]]:
		pass
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(2.5).timeout
	await _shot("01_menu")
	var st: LobbyStage = null
	for n in get_tree().current_scene.find_children("*", "LobbyStage", true, false):
		st = n
	if st:
		st.set_lineup([{"agent": "deon", "name": "YASH", "team": 0}, {"agent": "aria", "name": "A", "team": 0}, {"agent": "blaze", "name": "B", "team": 0}, {"agent": "scout", "name": "C", "team": 0}, {"agent": "major", "name": "D", "team": 0}])
		st.screen_shift = 0.0
		await get_tree().create_timer(1.2).timeout
		await _shot("02_squad_centered")
		st.solo = true
		st.set_lineup([{"agent": "deon", "name": "", "team": 0}])
		await get_tree().create_timer(1.8).timeout
		await _shot("03_solo")
	get_tree().quit()
func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
