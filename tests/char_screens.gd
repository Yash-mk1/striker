extends Node
## Enemy and teammate readability at several distances (xvfb): tests/char_screens.tscn -> user://shots_char/
const OUT := "user://shots_char/"
func _shot(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = int(OS.get_environment("SF_QUALITY")) if OS.get_environment("SF_QUALITY") != "" else 2
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 0.5}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(3.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.touch.visible = false
	ms.match_hud.visible = false
	var m: MatchManager = ms.manager
	var p: Player = m.human
	for b in m.bodies.values():
		if b != p:
			(b as Node).set_physics_process(false)
			(b as Node3D).global_position = Vector3(0, -50, 0)
	var enemies := m.team_bodies(1 - m.human_stats.team)
	var mates := m.team_bodies(m.human_stats.team).filter(func(b): return b != p)
	p.global_position = Vector3(-31, 1.0, 42)
	p.rotation_degrees.y = 0.0
	var spots := [[Vector3(-31, 0, 34), "near"], [Vector3(-31, 0, 24), "mid"], [Vector3(-31, 0, 10), "far"]]
	for i in spots.size():
		var e: Node3D = enemies[i]
		e.global_position = spots[i][0] + Vector3(0.8 * (i - 1), 0, 0)
		e.rotation_degrees.y = 180.0
	mates[0].global_position = Vector3(-33, 0, 38)
	mates[0].rotation_degrees.y = 180.0
	await get_tree().create_timer(0.8).timeout
	await _shot("enemies_line")
	# a teammate behind a wall corner: through-wall visibility
	p.global_position = Vector3(-31, 1.0, 5)
	p.rotation_degrees.y = 180.0
	for e in enemies:
		(e as Node3D).global_position = Vector3(0, -50, 0)
	mates[0].global_position = Vector3(-31, 0, 22)
	await get_tree().create_timer(0.6).timeout
	await _shot("mate_far")
	# through a wall: the mate stands in the link passage while you look at the wall between
	p.global_position = Vector3(-31, 1.0, 5)
	p.rotation_degrees.y = 90.0
	mates[0].global_position = Vector3(-14, 0, -20)
	await get_tree().create_timer(0.6).timeout
	await _shot("mate_wall")
	print("CHARDONE")
	get_tree().quit()
