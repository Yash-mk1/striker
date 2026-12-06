extends Node
const OUT := "user://shots_sights/"
const GUNS := [["sidekick", 1], ["hush", 1], ["hammer", 1], ["wasp", 0], ["kestrel", 0], ["raptor", 0], ["longbow", 0]]
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.5).timeout
	var r = get_tree().current_scene
	r.touch.visible = false
	var p: Player = r.player
	r.set_agent("deon")
	for g in GUNS:
		var id: String = g[0]
		if g[1] == 0:
			p.weapons.set_loadout(id, "sidekick")
		elif g[1] == 1:
			p.weapons.set_loadout("", id)
		p.weapons.equip(g[1])
		p.weapons.equip_left = 0.0
		PlayerInput.ads_active = true
		await _f(70)
		print(id, " view reflex=", p.weapons.is_reflex_view(), " iron=", p.weapons.is_iron_view(), " scoped=", p.weapons.is_scoped(), " sight=", p.weapons.sight_id())
		await _shot(id)
		PlayerInput.ads_active = false
		p.weapons.ads = false
		await _f(20)
	for u in ["leech", "innate_hunter"]:
		p.weapons.equip_ult(u)
		p.weapons.equip_left = 0.0
		PlayerInput.ads_active = true
		await _f(70)
		print(u, " view reflex=", p.weapons.is_reflex_view(), " scoped=", p.weapons.is_scoped(), " sight=", p.weapons.sight_id())
		await _shot(u)
		PlayerInput.ads_active = false
		p.weapons.ads = false
		await _f(20)
	get_tree().quit()
func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
