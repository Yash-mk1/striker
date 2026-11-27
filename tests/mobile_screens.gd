extends Node
## Screenshots: footstep markers, killer panel, quick-buy menu, new controls settings (xvfb).
const OUT := "user://shots_mobile/"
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
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	m.human_stats.credits = 3200
	Settings.buy_presets = {}
	ms.buy_menu.open()
	await _shot("01_quick_buy_unset")
	BuyPresets.set_field("half", "gun", "spectre")
	BuyPresets.set_field("half", "shield", "light")
	BuyPresets.set_field("half", "abil", 1, "C")
	ms.buy_menu._refresh_quick()
	await _shot("01b_quick_buy_half_set")
	ms.buy_menu.quick_buy("half")
	await _shot("02_after_quick_half")
	ms.buy_menu.visible = false
	# footsteps: two enemies running around the player
	m.phase = MatchManager.Phase.COMBAT
	var foes: Array = []
	for b in m.bodies.values():
		if b is BotCombatant and b.team != p.team:
			foes.append(b)
	p.global_position = Vector3(0, 0.1, 20)
	p.rotation.y = 0.0
	var spots := [Vector3(-10, 0.1, 12), Vector3(6, 0.1, 30), Vector3(14, 0.1, 18)]
	for i in mini(foes.size(), 3):
		foes[i].set_physics_process(false)
		foes[i].global_position = spots[i]
		foes[i].velocity = Vector3(0, 0, 6.0)
	for i in range(3, foes.size()):
		foes[i].global_position = Vector3(0, 0.1, -40)
	await get_tree().create_timer(0.17).timeout
	await _shot("03_footstep_markers")
	# killer panel
	var k = foes[0]
	p.health.take_hit({"amount": 500, "zone": "head", "attacker": k.display_name, "attacker_node": k, "weapon": "Vandal"})
	await get_tree().create_timer(1.0).timeout
	await _shot("04_killed_by")
	# settings
	var s := SettingsScreen.open(ms, "Buy presets")
	await get_tree().create_timer(0.5).timeout
	await _shot("05_settings_presets")
	get_tree().quit()
