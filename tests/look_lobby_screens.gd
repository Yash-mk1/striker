extends Node
## Lobby look loop: the main menu, the empty stage, the mode -> agent flow, the friends room.
## Run with the Mobile renderer like look_loop_screens (LOOK_OUT, LOOK_QUALITY).
var _out := "user://look_lobby/"


func _ready() -> void:
	if OS.get_environment("LOOK_OUT") != "":
		_out = "user://%s/" % OS.get_environment("LOOK_OUT")
	DirAccess.make_dir_recursive_absolute(_out)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.auto_quality = false
	Settings.tutorial_done = true
	Settings.quality = int(OS.get_environment("LOOK_QUALITY")) if OS.get_environment("LOOK_QUALITY") != "" else 2
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(3.0).timeout
	if OS.get_environment("LOOK_ARMORY") != "":
		# Armory only: one gun through the listed finishes (gun:finish,finish...), restoring the saved choice.
		var spec := OS.get_environment("LOOK_ARMORY").split(":")
		var saved: Dictionary = Settings.gun_skins.duplicate()
		Crates.path = "user://crates_look.json"
		for f in spec[1].split(","):
			Crates.grant(spec[0], f)
		var panel := SkinsPanel.open(get_tree().current_scene, spec[0])
		for f in spec[1].split(","):
			panel.pick_finish(f)
			await get_tree().create_timer(1.0).timeout
			await _shot("05_armory_%s_%s" % [spec[0], f])
		Settings.gun_skins = saved
		Settings.save_settings()
		get_tree().quit()
		return
	await _shot("01_menu")
	await get_tree().create_timer(1.2).timeout
	await _shot("02_menu_later")
	var mm = get_tree().current_scene
	if mm.has_method("pick_mode"):
		mm.pick_mode("swiftplay")
		await get_tree().create_timer(2.5).timeout
		await _shot("03_mode_agent_select")
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	await get_tree().create_timer(3.0).timeout
	await _shot("04_friends_room")
	get_tree().quit()


func _shot(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + n + ".png")
	print("VIEW %s draws=%d tris=%d" % [n, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
