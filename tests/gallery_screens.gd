extends Node
## Ability gallery (xvfb): every agent's four abilities through the real activate() path, two frames each. -> user://shots_gal/
const OUT := "user://shots_gal/"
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
	p.rotation_degrees.y = 0.0
	var w: AbilityWorld = m.world
	var only: String = OS.get_environment("GAL_AGENTS")
	for id in ["aria", "major", "scout", "shifa", "blaze", "vatic", "tremor", "deon"]:
		if only != "" and not (id in only.split(",")):
			continue
		p.kit = AbilityKit.new(GameData.agent(id))
		p.kit.unlimited = true
		for slot in ["C", "Q", "E", "X"]:
			for cs in ["C", "Q", "E"]:
				p.kit.charges[cs] = 5
			p.kit.ult_points = 99
			var origin: Vector3 = p.eye_position()
			var dir := Vector3(0, -0.1, -1).normalized()
			var aim := {"origin": origin, "dir": dir, "targets": [p.global_position + Vector3(0, 0, -13)], "side": 1.0,
				"pos": p.global_position + Vector3(0, 0, -6)}
			var ok := w.activate(p, slot, aim)
			print("GAL ", id, " ", slot, " ", p.kit.ability(slot).get("type"), " ok=", ok)
			await get_tree().create_timer(1.3).timeout
			await _snap("%s_%s_a" % [id, slot])
			await get_tree().create_timer(1.6).timeout
			await _snap("%s_%s_b" % [id, slot])
			w.clear_all()
			p.global_position = Vector3(-31, 1.0, 30)
			p.health.heal(200) if p.health.has_method("heal") else null
			await get_tree().create_timer(0.3).timeout
	print("GALDONE")
	get_tree().quit()
