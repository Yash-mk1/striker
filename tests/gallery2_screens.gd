extends Node
## Direct-spawn effect shots (xvfb): the effects that need a wall or special aim. -> user://shots_gal2/
const OUT := "user://shots_gal2/"
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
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
	p.global_position = Vector3(-31, 1.0, 30)
	var w: AbilityWorld = m.world
	var f := Vector3(-31, 0, 17)
	var specs := {
		"barrier": {"kind": "wall", "pos": f, "yaw": 0.0, "segments": 4, "seg_w": 1.6, "height": 3.0, "health": 100.0,
			"fortified": 150.0, "fortify_delay": 1.0, "duration": 8.0},
		"recon": {"kind": "pulse", "pos": f, "radius": 12.0, "pulses": 3, "interval": 1.0, "reveal": 1.0, "team": 0, "hp": 0.0},
		"flash": {"kind": "flash", "pos": f + Vector3(0, 2.0, 0)},
		"quake": {"kind": "quake", "pos": Vector3(-31, 0, 28), "dir": Vector3(0, 0, -1), "length": 18.0, "width": 4.0, "angle": 0.0,
			"delay": 1.2, "concuss": 2.0, "knockup": 0.0, "team": 0, "caster": 0},
		"cataclysm": {"kind": "cataclysm", "pos": f, "radius": 6.0, "delay": 1.2, "concuss": 2.0, "team": 0, "caster": 0},
	}
	for k in specs:
		w.spawn(specs[k])
		for i in 3:
			await get_tree().create_timer(0.55 if k != "flash" else 0.12).timeout
			await _snap("%s_%d" % [k, i])
		w.clear_all()
		await get_tree().create_timer(0.2).timeout
	print("GAL2DONE")
	get_tree().quit()
