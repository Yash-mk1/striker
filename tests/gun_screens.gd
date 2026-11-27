extends Node
## First-person screenshots of every gun at the hip and aiming (needs xvfb).
const OUT := "user://shots_guns/"
const GUNS := [["classic", 1], ["ghost", 1], ["sheriff", 1], ["spectre", 0], ["vandal", 0], ["phantom", 0], ["operator", 0], ["knife", 2]]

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
	r.set_agent("chamber")
	for g in GUNS:
		var id: String = g[0]
		if g[1] == 0:
			p.weapons.set_loadout(id, "classic")
		elif g[1] == 1:
			p.weapons.set_loadout("", id)
		p.weapons.equip(g[1])
		p.weapons.equip_left = 0.0
		PlayerInput.ads_active = false
		p.weapons.ads = false
		await _f(40)
		await _shot(id + "_hip")
		if g[1] != 2:
			PlayerInput.ads_active = true
			await _f(40)
			await _shot(id + "_ads")
			PlayerInput.ads_active = false
	for u in ["headhunter", "tour_de_force"]:
		p.weapons.equip_ult(u)
		p.weapons.equip_left = 0.0
		await _f(60)
		await _shot(u + "_hip")
	get_tree().quit()

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
