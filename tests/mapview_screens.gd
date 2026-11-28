extends Node
## Screenshot of the HUD minimap and the opened big map (needs xvfb).
const OUT := "user://shots_mapview/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	await get_tree().create_timer(2.0).timeout
	scene.buy_menu.visible = false
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + "01_minimap.png")
	scene.map_view.open()
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + "02_big_map.png")
	get_tree().quit()
