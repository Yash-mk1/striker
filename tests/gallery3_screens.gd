extends Node
## Direct-spawn effect shots (xvfb): the effects that need a wall or special aim. -> user://shots_gal3/
const OUT := "user://shots_gal3/"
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
		"aftershock": {"kind": "aftershock", "pos": f, "center": f + Vector3(0, 0, -3), "radius": 4.0, "delay": 1.0, "bursts": 3,
			"interval": 0.5, "damage": 0, "team": 0, "caster": 0, "label": "Aftershock"},
		"flashcharge": {"kind": "flash_charge", "pos": f + Vector3(0, 1.5, 0), "normal": Vector3(0, 0, 1), "far": f + Vector3(0, 1.5, -1),
			"far_normal": Vector3(0, 0, -1), "burst": f + Vector3(0, 1.5, -2), "delay": 1.0, "blind": 2.0, "range": 20.0, "team": 0, "caster": 0},
		"blight": {"kind": "blight", "pos": f, "radius": 5.0, "duration": 6.0, "dps": 0, "fire_slow": 0.5, "team": 0, "caster": 0, "label": "Blight"},
		"trap": {"kind": "trap", "pos": f, "detect": 6.0, "arm": 1.0, "slow": 0.5, "slow_radius": 4.0, "slow_duration": 3.0, "health": 50.0,
			"reveal": 2.0, "team": 0, "caster": 0},
		"anchor": {"kind": "anchor", "pos": f, "team": 0, "caster": 0, "range": 40.0},
		"firewall": {"kind": "firewall", "pos": f + Vector3(4, 0, 0), "yaw": 1.5708, "length": 8.0, "travel": 0.0, "height": 2.5, "duration": 6.0, "dps": 0, "heal": 0,
			"team": 0, "caster": 0, "label": "Wall"},
		"fireball": {"kind": "projectile", "pos": Vector3(-31, 2.0, 26), "vel": Vector3(0, 3, -10), "gravity": 8.0, "bounces": 0, "team": 0,
			"caster": 0, "hp": 0.0, "size": 0.2, "look": "fire", "payload": {"kind": "area", "style": "fire", "radius": 4.0, "duration": 5.0, "dps": 0, "team": 0, "caster": 0, "label": "Molly"}},
		"zapsmoke": {"kind": "smoke", "radius": 4.0, "duration": 6.0, "team": 0, "color": [0.12, 0.3, 0.42]},
	}
	for k in specs:
		w.spawn(specs[k])
		for i in 3:
			await get_tree().create_timer(0.8).timeout
			await _snap("%s_%d" % [k, i])
		w.clear_all()
		await get_tree().create_timer(0.2).timeout
	print("GAL3DONE")
	get_tree().quit()
