extends Node
## Screenshots: pistol iron sights, Shifa wall hologram (free and flush on an entrance),
## defender barriers on the map, the new default layout (xvfb).
const OUT := "user://shots_aim/"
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
	Settings.button_layout = {}
	GameData.match_setup = {"mode": "swiftplay", "side": "defend", "difficulty": "normal", "human": true, "agent": "shifa",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	var p: Player = m.human
	# 1) default layout, buy phase, pistol in hand
	p.weapons.equip(1, true)
	await get_tree().create_timer(1.0).timeout
	await _shot("01_default_layout")
	# 2) pistol iron sights
	PlayerInput.ads_active = true
	await get_tree().create_timer(0.8).timeout
	await _shot("02_pistol_iron_sights")
	PlayerInput.ads_active = false
	# 3) defender barriers from above
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var cam := Camera3D.new()
	cam.fov = 60
	ms.add_child(cam)
	cam.current = true
	cam.global_position = Vector3(0, 70, -10)
	cam.look_at(Vector3(0, 0, -14), Vector3.UP)
	await _shot("03_defender_barriers_top")
	cam.current = false
	ms.hud.visible = true
	ms.match_hud.visible = true
	ms.touch.visible = true
	# 4) Shifa wall hologram: free, then snapped flush across A main's site entrance
	var ai: AbilityInput = ms.ability_input
	p.kit.charges.C = 1
	p.global_position = Vector3(-33, 0.1, -12)
	p.rotation.y = 0.5
	p.head.rotation.x = 0.0
	PlayerInput.ability_slot = "C"
	await get_tree().create_timer(0.5).timeout
	await _shot("04_hologram_free")
	p.global_position = Vector3(-30, 0.1, -2.0)
	p.rotation.y = 0.0   # facing -Z: the wall spot lands on the A main site opening
	await get_tree().create_timer(0.5).timeout
	await _shot("05_hologram_snapped")
	PlayerInput.ability_slot = "C"
	await get_tree().create_timer(1.2).timeout
	await _shot("06_wall_placed")
	get_tree().quit()
