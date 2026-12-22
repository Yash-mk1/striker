extends Node
## Third-person bodies in a real match: running, strafing, aiming up and down, firing, crouching, dying.
const OUT := "user://shots_moves/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
	Settings.enemy_outline = 0
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria", "map": "foundry"}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	for c in ms.find_children("*", "CanvasLayer", true, false):
		c.visible = false
	ms.set_process(false)
	m.set_physics_process(false)
	m.set_process(false)
	var bots := []
	for t in 2:
		for b in m.team_bodies(t):
			if b is BotCombatant:
				bots.append(b)
	var cam := Camera3D.new()
	cam.fov = 42.0
	ms.add_child(cam)
	cam.current = true
	var i := 0
	for b in bots.slice(0, 6):
		b.set_physics_process(false)
		b.give_primary(["raptor", "kestrel", "wasp"][i % 3])
		b.global_position = Vector3(-37.0 + i * 1.7, 0.05, -17.5)
		b.rotation.y = PI
		b.controller = "puppet"
		b._net_aim = Vector3(0, 0, -1)
		i += 1
	cam.global_position = Vector3(-32.8, 1.35, -25.2)
	cam.look_at(Vector3(-32.8, 0.95, -17.5))
	await _run(bots, 40, func(b, k, t): pass)
	await _shot("1_idle")
	await _run(bots, 40, func(b, k, t):
		b._net_aim = Vector3(0, [0.5, -0.45, 0.0, 0.3, -0.25, 0.55][k], -1).normalized())
	await _shot("2_aim")
	await _run(bots, 40, func(b, k, t):
		b.global_position += [Vector3(0, 0, -6), Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 4), Vector3(3, 0, -5), Vector3(0, 0, -6)][k] * t
		b.global_position.z = wrapf(b.global_position.z, -18.6, -16.4)
		b.global_position.x = -37.0 + k * 1.7 + wrapf(b.global_position.x + 37.0 - k * 1.7, -0.6, 0.6)
		b._prev_pos_v = b.global_position - [Vector3(0, 0, -6), Vector3(5, 0, 0), Vector3(-5, 0, 0), Vector3(0, 0, 4), Vector3(3, 0, -5), Vector3(0, 0, -6)][k] * t
		b._prev_pos = b._prev_pos_v)
	await _shot("3_run")
	for b in bots.slice(0, 6):
		b.show_recoil()
		b.health.take_hit({"amount": 10, "zone": "body", "from": b.global_position + Vector3(4, 1, -1)})
	await _run(bots, 2, func(b, k, t): pass)
	await _shot("4_hit")
	for b in bots.slice(0, 6):
		b.health.take_hit({"amount": 999, "zone": "body", "from": b.global_position + Vector3([5, -5, 0, 3, -3, 0][bots.find(b)], 1, [0, 0, -5, -4, -4, 5][bots.find(b)])})
	await _run(bots, 24, func(b, k, t): pass)
	await _shot("5_death")
	get_tree().quit()


func _run(bots: Array, n: int, f: Callable) -> void:
	for j in n:
		var t := get_process_delta_time()
		for k in 6:
			f.call(bots[k], k, minf(t, 0.05))
			bots[k]._update_anim(minf(t, 0.05))
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("VIEW ", n)
