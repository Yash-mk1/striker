extends Node
## Screenshot: blinded agents show a yellow face (needs xvfb).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots_fixes/")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "breach",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	var mates := m.team_bodies(0).filter(func(b): return b is BotCombatant)
	var base: Vector3 = mates[0].global_position
	for i in mates.size():
		mates[i].set_physics_process(false)
		mates[i].global_position = base + Vector3(i * 1.2 - 1.8, 0, 0)
		mates[i].rotation = Vector3.ZERO
		if i % 2 == 0:
			mates[i].status.apply("blind", 60.0)
		mates[i]._update_anim(0.016)
	var cam := Camera3D.new()
	ms.add_child(cam)
	cam.global_position = base + Vector3(0, 1.65, 3.2)
	cam.look_at(base + Vector3(0, 1.3, 0), Vector3.UP)
	cam.current = true
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots_fixes/07_flashed_faces.png")
	get_tree().quit()
