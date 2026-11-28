extends Node
## Screenshots: settings screen, button layout editor, tap-to-pick-up hint (needs xvfb).
const OUT := "user://shots_ux/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.0).timeout
	var s := SettingsScreen.open(get_tree().current_scene)
	await _shot("01_settings")
	var ed := LayoutEditor.new()
	s.add_child(ed)
	await get_tree().process_frame
	ed._touch.selected_id = "fire"
	ed._on_select("fire")
	await _shot("02_layout_editor")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "tremor",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	var p: Player = m.human
	m._spawn_pickup("raptor", p.global_position + p.look_direction() * Vector3(2.2, 0, 2.2))
	await get_tree().create_timer(0.5).timeout
	await _shot("03_tap_to_pick_up")
	get_tree().quit()

func _shot(n: String) -> void:
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
