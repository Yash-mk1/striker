extends Node
## Every gun and the knife in the first-person hands: hip view, both sides close up, and aimed.
## GRIP_ONLY=raptor,knife picks guns; GRIP_VIEWS=hip,left,right,aim picks views.
const OUT := "user://shots_grip/"
const ALL := ["sidekick", "hush", "hammer", "wasp", "hornet", "kestrel", "raptor", "falcon", "boar", "rhino", "longbow", "heron", "leech", "innate_hunter", "knife"]


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.quality = int(OS.get_environment("LOOK_QUALITY")) if OS.has_environment("LOOK_QUALITY") else 2
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.0).timeout
	var r = get_tree().current_scene
	var p: Player = r.player
	r.set_duel_bot(false)
	r.set_bots_strafe(false)
	r.set_agent(OS.get_environment("GRIP_AGENT") if OS.has_environment("GRIP_AGENT") else "major")
	var only := OS.get_environment("GRIP_ONLY").split(",", false)
	var views := OS.get_environment("GRIP_VIEWS").split(",", false)
	if views.is_empty():
		views = PackedStringArray(["hip", "left", "right", "aim"])
	var hud: CanvasLayer = null
	var w: WeaponController = p.weapons
	var side := Camera3D.new()
	side.near = 0.01
	side.fov = 38.0
	w.vm_root.add_child(side)
	for id in ALL:
		if not only.is_empty() and not id in only:
			continue
		w.give(id)
		w.equip(WeaponController.SLOT_NAMES.find(GameData.weapon(id).slot), true)
		await _f(14)
		if "hip" in views:
			await _shot(id + "_hip")
		var m: Node3D = w._models[id]
		var mid := m.position + m.basis.orthonormalized() * Vector3(0, 0.02, -0.12)
		for v in [["left", Vector3(-0.85, 0.12, -0.25)], ["right", Vector3(0.85, 0.12, 0.25)], ["under", Vector3(-0.35, -0.75, -0.3)]]:
			if v[0] in views:
				side.position = mid + m.basis.orthonormalized() * (v[1] as Vector3)
				side.look_at(w.vm_root.to_global(mid), Vector3.UP)
				side.current = true
				await _f(2)
				await _shot(id + "_" + v[0])
		p.camera.current = true
		if "aim" in views and id != "knife":
			PlayerInput.ads_active = true
			await _f(16)
			await _shot(id + "_aim")
			PlayerInput.ads_active = false
			await _f(8)
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("VIEW ", n)
