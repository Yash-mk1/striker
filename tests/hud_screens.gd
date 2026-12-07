extends Node
## HUD screenshots (xvfb): ability bar, location callout, marker beacon (in view and off screen), minimap pin, big map.
const OUT := "user://shots_hud/"
func _shot(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 0.5}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(3.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.touch.visible = false
	var m: MatchManager = ms.manager
	var p: Player = m.human
	p.global_position = Vector3(-31, 1.0, 30)
	p.rotation_degrees.y = 0.0
	MapMarker.place(Vector3(-31, 0, 10), m.round_no)
	await get_tree().create_timer(0.6).timeout
	await _shot("hud_marker_ahead")
	p.rotation_degrees.y = 90.0
	await get_tree().create_timer(0.3).timeout
	await _shot("hud_marker_edge")
	p.rotation_degrees.y = 0.0
	p.global_position = Vector3(-31, 1.0, 6)
	MapMarker.place(Vector3(-31, 0, 40), m.round_no)   # behind the player
	await get_tree().create_timer(0.3).timeout
	await _shot("hud_marker_behind")
	ms.map_view.open()
	await get_tree().create_timer(0.3).timeout
	await _shot("hud_bigmap")
	print("HUDDONE active=", MapMarker.active, " place=", MapMarker.place_name())
	get_tree().quit()
