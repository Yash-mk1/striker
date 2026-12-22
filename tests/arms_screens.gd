extends Node
## First-person arms in Training: every agent with a rifle, plus pistol, reload, aiming and knife (needs a GPU or lavapipe).
const OUT := "user://shots_arms/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = int(OS.get_environment("LOOK_QUALITY")) if OS.has_environment("LOOK_QUALITY") else 2
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.5).timeout
	var r = get_tree().current_scene
	var p: Player = r.player
	r.set_duel_bot(false)
	r.set_bots_strafe(false)
	for id in ["aria", "major", "scout", "shifa", "blaze", "vatic", "tremor", "deon"]:
		r.set_agent(id)
		await _f(12)
		await _shot("rifle_" + id)
	p.weapons.equip(1, true)
	await _f(20)
	await _shot("pistol")
	p.weapons.equip(2, true)
	await _f(20)
	await _shot("knife")
	p.weapons.equip(0, true)
	await _f(20)
	p.weapons.arms.get_parent().set_process(false)
	PlayerInput.reload_requested = true
	await get_tree().create_timer(1.1).timeout
	await _shot("reload")
	await get_tree().create_timer(2.0).timeout
	PlayerInput.ads_active = true
	await _f(25)
	await _shot("aim")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("VIEW ", n)
