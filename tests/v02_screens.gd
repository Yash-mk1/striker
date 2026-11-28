extends Node
## Screenshots: tutorial, graphics settings, Total Lock map hint, ability info, Tailscale help (xvfb).
const OUT := "user://shots_v02/"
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
	Settings.tutorial_done = false
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.6).timeout
	await _shot("01_first_launch_tutorial_offer")
	GameData.start_tutorial = true
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(2.0).timeout
	var rs = get_tree().current_scene
	rs.player.global_position += Vector3(4, 0, 0)
	await get_tree().create_timer(0.5).timeout
	await _shot("02_tutorial_step2")
	SettingsScreen.open(rs, "Graphics")
	await get_tree().create_timer(0.6).timeout
	await _shot("03_graphics_settings")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "scout", "overrides": {"buy_time": 300.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.open()
	ms.buy_menu.show_ability_info()
	await _shot("04_ability_info")
	ms.buy_menu.visible = false
	for c in ms.buy_menu.get_children():
		if c is PanelContainer and c.get_child_count() > 0:
			pass
	ms.tactical.open(1, func(_p): pass, "Total Lock", "tap near A site, B site or Mid, then CONFIRM", true)
	ms.tactical._points.append(Vector3(30, 0, -18))
	ms.tactical.queue_redraw()
	await _shot("05_total_lock_map")
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	await get_tree().create_timer(1.0).timeout
	get_tree().current_scene._show_tailscale_help()
	await _shot("06_tailscale_help")
	get_tree().quit()
