extends Node
## Screenshots of the first-person hold for rifles, sniper, SMG, pistol and knife (xvfb).
const OUT := "user://shots_fp/"
func _shot(n: String) -> void:
	for i in 8:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = 2
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": OS.get_environment("SF_AGENT") if OS.get_environment("SF_AGENT") != "" else "aria",
		"overrides": {"buy_time": 120.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	var p: Player = ms.manager.human
	for g in ["raptor", "kestrel", "longbow", "wasp"]:
		p.weapons.give(g)
		p.weapons.equip(0, true)
		await get_tree().create_timer(0.8).timeout
		await _shot("fp_" + g)
	p.weapons.equip(1, true)
	await get_tree().create_timer(0.8).timeout
	await _shot("fp_pistol")
	p.weapons.equip(2, true)
	await get_tree().create_timer(0.8).timeout
	await _shot("fp_knife")
	print("FPDONE")
	get_tree().quit()
