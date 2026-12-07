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
	for g in ["raptor", "wasp"]:
		p.weapons.give(g)
		p.weapons.equip(0, true)
		await get_tree().create_timer(1.0).timeout
		for i in 5:
			var s: WeaponState = p.weapons.state()
			s.cooldown = 0.0
			s.ammo = maxi(s.ammo, 8)
			p.weapons._fire(s)
			await get_tree().create_timer(0.08).timeout
		await _snap("fire_%s_a" % g)
		print(g, " casings in flight: ", pool._shells.size(), " first at ", (pool._shells[0].pos if pool._shells.size() else "-"))
		await get_tree().create_timer(0.25).timeout
		await _snap("fire_%s_b" % g)
		print(g, " smokes emitting: ", pool._smokes.filter(func(x): return x.emitting).size(), " dust pools: ", pool._dusts.size(), " holes: ", pool._holes.size())
	print("FIREDONE")
	get_tree().quit()
