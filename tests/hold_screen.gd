extends Node
## Screenshot: bots holding rifles / sniper / pistol with both hands on the gun (needs xvfb).
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute("user://shots_hold/")
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "tremor",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	var mates := m.team_bodies(0).filter(func(b): return b is BotCombatant)
	var base: Vector3 = mates[0].global_position
	var guns := ["raptor", "kestrel", "longbow", "sidekick"]
	for i in mates.size():
		mates[i].set_physics_process(false)
		mates[i].global_position = base + Vector3(i * 1.2 - 1.8, 0, 0)
		mates[i].rotation = Vector3.ZERO
		mates[i].give_primary(guns[i % guns.size()]) if guns[i % guns.size()] != "sidekick" else null
		mates[i]._update_anim(0.016)
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var cam := Camera3D.new()
	ms.add_child(cam)
	cam.current = true
	for view in [["front", Vector3(0, 1.6, 3.4)], ["side", Vector3(4.2, 1.5, 0.6)]]:
		cam.global_position = base + view[1]
		cam.look_at(base + Vector3(0, 1.2, 0), Vector3.UP)
		for i in 10:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("user://shots_hold/hold_%s.png" % view[0])
	get_tree().quit()
