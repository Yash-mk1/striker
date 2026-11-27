extends Node
## Screenshots: weapon slot buttons, training agent list + infinite ammo, bots moving (xvfb).
const OUT := "user://shots_ui3/"
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	# 1) training: slots + menus
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.5).timeout
	var rs = get_tree().current_scene
	rs.player.weapons.give("vandal")
	rs.player.weapons.equip(0, true)
	await _shot("01_slots_rifle")
	PlayerInput.switch_slot = 1
	await get_tree().create_timer(1.0).timeout
	await _shot("02_slots_pistol")
	rs.menu.open()
	await get_tree().process_frame
	rs.menu._tabs.current_tab = 0
	await _shot("03_training_agents")
	for i in rs.menu._tabs.get_tab_count():
		if rs.menu._tabs.get_tab_title(i) == "Range":
			rs.menu._tabs.current_tab = i
	await _shot("04_training_range_ammo")
	rs.menu.close()
	# 2) match: bots walking / strafing in the open
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.0).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var m: MatchManager = ms.manager
	var bots := m.team_bodies(0).filter(func(b): return b is BotCombatant)
	var base := Vector3(-31, 0.05, 30)
	var cam := Camera3D.new()
	ms.add_child(cam)
	cam.fov = 50
	cam.current = true
	cam.global_position = base + Vector3(4.5, 1.8, -3.5)
	cam.look_at(base + Vector3(0, 1.1, -2.0), Vector3.UP)
	# bot 0 walks forward, bot 1 strafes, bot 2 backpedals, bot 3 runs
	var moves := [Vector3(0, 0, -3.8), Vector3(3.5, 0, 0), Vector3(0, 0, 3.0), Vector3(0, 0, -6.75)]
	for i in mini(4, bots.size()):
		var b: BotCombatant = bots[i]
		b.set_physics_process(false)
		b.global_position = base + Vector3(-1.5 + i * 1.2, 0, 0)
		b.rotation.y = PI     # facing -Z
	for f in 50:
		var dt := 1.0 / 30.0
		for i in mini(4, bots.size()):
			var b: BotCombatant = bots[i]
			b.global_position += moves[i] * dt * 0.25   # slowed so they stay in frame
			b._vel_est = moves[i]
			b._speed_est = moves[i].length()
			b._update_anim(dt)
			b.global_position.y = 0.05
		await get_tree().process_frame
		if f == 30 or f == 45:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(OUT + "05_moving_%d.png" % f)
	get_tree().quit()

func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
