extends Node
## HUD feedback (xvfb): kill feed with weapon icons, hit marker, damage arrows, vignette. -> user://shots_feed/
const OUT := "user://shots_feed/"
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
	var m: MatchManager = ms.manager
	var p: Player = m.human
	for b in m.bodies.values():
		if b != p:
			(b as Node).set_physics_process(false)
			(b as Node3D).global_position = Vector3(0, -50, 0)
	p.global_position = Vector3(-31, 1.0, 30)
	p.rotation_degrees.y = 0.0
	var names := ["Raptor", "Wasp", "Longbow", "Sidekick", "Knife"]
	var i := 0
	for w in names:
		Events.kill.emit({"attacker": "Nova" if i % 2 == 0 else p.display_name, "victim": "Rook%d" % i, "weapon": w,
			"headshot": i % 2 == 0, "penetrated": i == 2, "victim_is_player": false,
			"attacker_team": p.team, "victim_team": 1 - p.team, "attacker_id": 3})
		i += 1
	Events.kill.emit({"attacker": "Viper", "victim": p.display_name, "weapon": "Firewall", "headshot": false,
		"victim_is_player": true, "attacker_team": 1 - p.team, "victim_team": p.team})
	Events.player_hit_confirmed.emit({"zone": "head", "lethal": false})
	Events.player_damaged.emit({"from": p.global_position + Vector3(8, 0, 0)})
	Events.player_damaged.emit({"from": p.global_position + Vector3(0, 0, 8)})
	await get_tree().create_timer(0.06).timeout
	await _snap("feed_a")
	print("FEEDDONE")
	get_tree().quit()
