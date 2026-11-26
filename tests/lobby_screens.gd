extends Node
## Renders the main menu and lobby (needs a display or xvfb).
const OUT := "user://shots_lobby/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("01_main_menu")
	Settings.player_name = "Piyush"
	Net.host_room()
	Net.players[2] = {"name": "Rahul", "team": 0}
	Net.players[3] = {"name": "Aman", "team": 1}
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("02_lobby_host_room")
	Net.leave()
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	await get_tree().create_timer(0.8).timeout
	await _shot("03_lobby_choose")
	get_tree().quit()

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + name + ".png")
	print("shot ", name)
