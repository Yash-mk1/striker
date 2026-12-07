extends Node
## Ability models and teleport effects (xvfb) -> user://shots_abil/
const OUT := "user://shots_abil/"
func _snap(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "scout",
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
	p.rotation_degrees.y = 0.0
	await get_tree().create_timer(0.6).timeout
	for k in ["drone", "recon", "fire"]:
		await get_tree().create_timer(0.1).timeout
		p.weapons.set_held(k)
		await get_tree().create_timer(0.7).timeout
		await _snap("held_" + k)
	p.weapons.set_held("")
	await get_tree().create_timer(0.4).timeout
	var w: AbilityWorld = m.world
	var fw := Vector3(0, 0, -1)
	var base := p.global_position + Vector3(0, 0, 0)
	w.spawn({"kind": "drone", "pos": base + Vector3(-0.7, 1.2, -1.9), "yaw": PI, "dir": fw, "duration": 20.0, "speed": 0.0, "health": 100,
		"reveal": 5.0, "range": 0.0, "scan_range": 1.0, "team": p.team, "caster": p.stats.id})
	w.spawn({"kind": "projectile", "pos": base + Vector3(0.1, 1.2, -1.9), "vel": Vector3(0.2, 0.05, -0.5), "gravity": 0.0, "bounces": 1,
		"team": p.team, "caster": p.stats.id, "hp": 80, "size": 0.2, "look": "recon",
		"payload": {"kind": "pulse", "radius": 30.0, "pulses": 2, "interval": 1.2, "reveal": 2.0, "team": p.team, "hp": 80}})
	w.spawn({"kind": "projectile", "pos": base + Vector3(0.9, 1.2, -1.9), "vel": Vector3(0, 0.0, -0.4), "gravity": 0.0, "bounces": 0,
		"team": p.team, "caster": p.stats.id, "look": "fire",
		"payload": {"kind": "area", "style": "fire", "radius": 3.8, "duration": 4.0, "dps": 60.0, "team": p.team, "caster": p.stats.id, "label": "Flames", "heal_caster": 0.0}})
	await get_tree().create_timer(0.5).timeout
	await _snap("world_models")
	w.clear_all()
	await get_tree().create_timer(0.3).timeout
	for style in ["void", "zap"]:
		for ph in ["charge", "out", "in"]:
			w.spawn({"kind": "tele", "phase": ph, "style": style, "pos": base + Vector3(0, 0.05, -2.6), "duration": 1.6})
			print("tele spawned ", ph, " effects=", w.effects.size())
			await get_tree().create_timer(0.3).timeout
			await _snap("tele_%s_%s" % [style, ph])
			await get_tree().create_timer(0.5).timeout
	print("ABILDONE")
	get_tree().quit()
