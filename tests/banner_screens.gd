extends Node
## Screenshots: skyline backdrop, kill banners, banner in the layout editor, Headhunter sight (xvfb).
const OUT := "user://shots_banner/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "chamber",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.0).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	var p: Player = m.human
	for b in m.bodies.values():
		if b != p:
			(b as Node3D).visible = false
			(b as Node).set_physics_process(false)
	# 1) looking far over the walls from A main: the skyline fills the horizon
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	ms.add_child(cam)
	cam.current = true
	for v in [["01_skyline_from_a_site", Vector3(-25, 1.7, -9), Vector3(-60, 6, -60)], ["02_skyline_from_b", Vector3(30, 1.7, -8), Vector3(90, 10, 10)],
			["03_skyline_from_spawn", Vector3(0, 1.7, 42), Vector3(0, 8, 160)]]:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await _shot(v[0])
	cam.current = false
	ms.hud.visible = true
	ms.match_hud.visible = true
	ms.touch.visible = true
	# 2) kill banners
	ms.hud._show_kill_banner(false)
	ms.hud._kb_t = KillBanner.SHOW_TIME - 0.5
	await _shot("04_kill_banner")
	ms.hud._show_kill_banner(true)
	ms.hud._kb_t = KillBanner.SHOW_TIME - 0.5
	await _shot("05_kill_banner_headshot")
	ms.hud._kb_t = 0.0
	# 3) Headhunter through the reflex sight
	m.phase = MatchManager.Phase.COMBAT
	p.kit.charges.Q = 8
	p.weapons.equip_ult("headhunter")
	await get_tree().create_timer(1.3).timeout
	PlayerInput.ads_active = true
	await get_tree().create_timer(0.6).timeout
	await _shot("06_headhunter_sight")
	PlayerInput.ads_active = false
	await get_tree().create_timer(0.5).timeout
	await _shot("07_headhunter_hip")
	# 4) layout editor with the banner
	var s := SettingsScreen.open(ms)
	var ed := LayoutEditor.new()
	s.add_child(ed)
	await get_tree().process_frame
	ed._touch.selected_id = KillBanner.ID
	ed._on_select(KillBanner.ID)
	await _shot("08_layout_editor_banner")
	get_tree().quit()

func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
