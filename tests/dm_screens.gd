extends Node
## Screenshots of Deathmatch (xvfb).
const OUT := "user://shots_dm/"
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
	await get_tree().create_timer(1.5).timeout
	get_tree().current_scene._mode = "deathmatch"
	await _shot("01_menu")
	GameData.match_setup = {"mode": "deathmatch", "difficulty": "normal", "human": true, "agent": "aria", "human_name": "Piyush"}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(9.0).timeout
	var m: DeathmatchManager = get_tree().current_scene.manager
	m.stats[0].kills = 7
	await _shot("02_in_game")
	m.human.health.take_hit({"amount": 999, "zone": "body", "attacker": "test", "weapon": "raptor"})
	await get_tree().create_timer(1.0).timeout
	await _shot("03_respawn_countdown")
	await get_tree().create_timer(3.0).timeout
	m.stats[1].kills = 30
	await get_tree().create_timer(1.2).timeout
	await _shot("04_ceremony")
	var cer = get_tree().root.find_children("*", "MvpCeremony", true, false)
	if not cer.is_empty():
		cer[0].skip()
		cer[0].skip()
	await get_tree().create_timer(1.2).timeout
	await _shot("05_end_board")
	get_tree().quit()
