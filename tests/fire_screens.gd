extends Node
## Gun feel (xvfb): muzzle flash on the shot frame, then smoke, casings and bullet holes. -> user://shots_fire/
const OUT := "user://shots_fire/"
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
	p.global_position = Vector3(-31, 1.0, 22)
	p.rotation_degrees.y = 0.0
	p.global_position = Vector3(-31, 1.0, 30)
	var pool := EffectsPool.of(p)
	for g in ["raptor", "wasp", "sidekick"]:
		p.weapons.give(g)
		p.weapons.equip(1 if g == "sidekick" else 0, true)
		await get_tree().create_timer(1.0).timeout
		for i in 5:
			var s: WeaponState = p.weapons.state()
			s.cooldown = 0.0
			s.ammo = maxi(s.ammo, 8)
			p.weapons._fire(s)
			if i == 3:
				await _snap("flash_%s" % g)
			await get_tree().create_timer(0.08).timeout
		await _snap("fire_%s_a" % g)
		print(g, " casings in flight: ", pool._shells.size(), " first at ", (pool._shells[0].pos if pool._shells.size() else "-"))
		await get_tree().create_timer(0.25).timeout
		await _snap("fire_%s_b" % g)
		print(g, " smokes emitting: ", pool._smokes.filter(func(x): return x.emitting).size(), " dust pools: ", pool._dusts.size(), " holes: ", pool._holes.size())
	# Impacts up close on each surface (stone wall, wooden crate, steel container).
	p.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 60
	ms.add_child(cam)
	cam.current = true
	for t in [["stone", Vector3(-34.99, 1.5, 24.5), Vector3.RIGHT], ["wood", Vector3(33.0, 0.9, 22.8), Vector3.BACK], ["metal", Vector3(-37.0, 1.5, -19.7), Vector3.BACK]]:
		var at: Vector3 = t[1]
		var n: Vector3 = t[2]
		cam.global_position = at + n * 1.5 + Vector3(0.5, 0.35, 0.5)
		cam.look_at(at, Vector3.UP)
		await get_tree().create_timer(0.3).timeout
		print(t[0], " reads as ", FoundryCover.surface_at(at))
		for k in 5:
			Effects.impact(ms, at + n.cross(Vector3.UP) * (k * 0.22 - 0.44) + Vector3.UP * (k % 2) * 0.2, n)
		await _snap("hit_" + str(t[0]))
	pool.eject_shell(cam.global_position + cam.global_basis * Vector3(0, 0, -0.16), Vector3(0, 0.2, 0), 1.0)
	await _snap("casing")
	print("FIREDONE")
	get_tree().quit()
