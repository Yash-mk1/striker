extends SceneTree
## Renders a side-on silhouette of every gun model (barrel to the right) into assets/icons/guns/<id>.png:
## white on transparent, cropped tight, used by WeaponIcons for the HUD slots, kill feed and shop.
## Run with a display (not --headless):  godot --path . -s tools/icons/render_gun_icons.gd

const OUT := "res://assets/icons/guns/"
const H := 512   # rendered big, then scaled to 256 px wide for the files


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	var weapons: Dictionary = {}
	var optics := {}
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://data/weapons.json"))
	var raw = data.get("weapons", data) if data is Dictionary else data
	var list: Array = raw.values() if raw is Dictionary else raw
	for w in list:
		weapons[str(w.id)] = str(w.get("model", ""))
		optics[str(w.id)] = w.get("optic", {})
	var vp := SubViewport.new()
	vp.size = Vector2i(H * 2, H)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var white := StandardMaterial3D.new()
	white.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	white.albedo_color = Color.WHITE
	for id in weapons:
		var path := "res://models/weapons/%s.glb" % weapons[id]
		if not ResourceLoader.exists(path):
			print("skip ", id)
			continue
		var gun: Node3D = (load(path) as PackedScene).instantiate()
		vp.add_child(gun)
		if not (optics[id] as Dictionary).is_empty():
			var sight: Node3D = (load("res://models/weapons/%s.glb" % optics[id].model) as PackedScene).instantiate()
			sight.position = Vector3(optics[id].pos[0], optics[id].pos[1], optics[id].pos[2])
			gun.add_child(sight)
		var box := AABB()
		var first := true
		for mi in gun.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			m.material_override = white
			var b := m.global_transform * m.get_aabb()
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		# Looking from +X: screen right is -Z, where every gun's muzzle points.
		cam.size = maxf(box.size.y, box.size.z * 0.5) * 1.15
		cam.position = c + Vector3(3, 0, 0)
		cam.look_at(c, Vector3.UP)
		cam.near = 0.01
		cam.far = 10.0
		for i in 4:
			await process_frame
		var img := vp.get_texture().get_image()
		var used := img.get_used_rect()
		img = img.get_region(used)
		img.save_png(OUT + "%s.png" % id)
		print("icon ", id, " ", used.size)
		gun.queue_free()
		await process_frame
	quit()
