extends Node
## Step 1 of the bounce-light bake: builds a map exactly as a High-quality match does and writes every opaque
## triangle with its average colour (texture x tint x vertex colour, linear) and glow. Needs a real renderer
## (texture pixels), so run the scene, not --script:
##   BAKE_MAP=foundry BAKE_OUT=/tmp/foundry_tris.bin godot --rendering-method mobile res://tools/art/export_map_tris.tscn
## Then: python3 tools/art/bake_bounce.py foundry
## File: per triangle 15 floats: 3 corners, albedo rgb, emission rgb.
var _mean := {}


func _ready() -> void:
	var id := OS.get_environment("BAKE_MAP")
	Settings.quality = 2
	FoundryMap.use(id)
	var map := FoundryMap.new()
	add_child(map)
	map.build()
	for b in map.barrier_bodies:      # buy-phase barriers are only there for a few seconds
		b.visible = false
	for i in 5:
		await get_tree().process_frame
	var out := PackedFloat32Array()
	var skipped := {}
	for n in map.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if not g.is_visible_in_tree() or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue
		if g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var mi := g as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				_surface(out, mi.mesh, s, mi.get_active_material(s), [mi.global_transform], [], skipped)
		elif g is MultiMeshInstance3D and (g as MultiMeshInstance3D).multimesh and (g as MultiMeshInstance3D).multimesh.mesh:
			var mm := (g as MultiMeshInstance3D).multimesh
			var xf := []
			var cols := []
			for i in (mm.instance_count if mm.visible_instance_count < 0 else mm.visible_instance_count):
				xf.append(g.global_transform * mm.get_instance_transform(i))
				if mm.use_colors:
					cols.append(mm.get_instance_color(i))
			for s in mm.mesh.get_surface_count():
				var mat := g.material_override if g.material_override else mm.mesh.surface_get_material(s)
				_surface(out, mm.mesh, s, mat, xf, cols, skipped)
	var f := FileAccess.open(OS.get_environment("BAKE_OUT"), FileAccess.WRITE)
	f.store_buffer(out.to_byte_array())
	f.close()
	var L: Dictionary = FoundryMap.LAYOUT.light
	var b: Rect2 = FoundryMap.BOUNDS
	var d := -map.sun.global_basis.z
	var sc := (L.sun_color as Color).srgb_to_linear()
	var j := FileAccess.open(OS.get_environment("BAKE_OUT") + ".json", FileAccess.WRITE)
	j.store_string(JSON.stringify({"to_sun": [-d.x, -d.y, -d.z], "sun": [sc.r, sc.g, sc.b], "sun_energy": map.sun.light_energy,
		"x0": b.position.x, "z0": b.position.y, "sx": b.size.x, "sz": b.size.y}))
	j.close()
	print("BAKE tris ", out.size() / 15, " skipped ", skipped)
	get_tree().quit()


func _tex_mean(t: Texture2D) -> Color:
	if t == null:
		return Color.WHITE
	if _mean.has(t):
		return _mean[t]
	var img := t.get_image()
	if img == null:
		return Color(0.5, 0.5, 0.5)
	if img.is_compressed():
		img.decompress()
	img.clear_mipmaps()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(32, 32, Image.INTERPOLATE_TRILINEAR if img.get_width() > 64 else Image.INTERPOLATE_BILINEAR)
	var c := Vector3.ZERO
	var w := 0.0001
	for y in 32:
		for x in 32:
			var p := img.get_pixel(x, y)
			var l := p.srgb_to_linear()
			c += Vector3(l.r, l.g, l.b) * p.a
			w += p.a
	c /= w
	_mean[t] = Color(c.x, c.y, c.z)
	return _mean[t]


func _surface(out: PackedFloat32Array, mesh: Mesh, s: int, mat: Material, xfs: Array, cols: Array, skipped: Dictionary) -> void:
	var alb := Color(0.4, 0.4, 0.4)
	var emi := Color.BLACK
	var vc := false
	if mat is BaseMaterial3D:
		var m := mat as BaseMaterial3D
		if m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA or m.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
			skipped["alpha"] = int(skipped.get("alpha", 0)) + 1
			return
		alb = m.albedo_color.srgb_to_linear() * _tex_mean(m.albedo_texture)
		vc = m.vertex_color_use_as_albedo
		if m.emission_enabled:
			emi = m.emission.srgb_to_linear() * m.emission_energy_multiplier
			if m.emission_texture:
				emi = emi * _tex_mean(m.emission_texture)
		if m.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			emi = alb
	elif mat is ShaderMaterial:
		var m := mat as ShaderMaterial
		var path := m.shader.resource_path
		if path.contains("map_surface"):
			alb = (m.get_shader_parameter("albedo_color") as Color).srgb_to_linear() * _tex_mean(m.get_shader_parameter("albedo_tex"))
			vc = float(m.get_shader_parameter("use_vertex_color")) > 0.5
		elif path.contains("window_glass"):
			alb = _tex_mean(m.get_shader_parameter("atlas"))
		else:
			skipped[path] = int(skipped.get(path, 0)) + 1
			return
	var arr := mesh.surface_get_arrays(s)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = arr[Mesh.ARRAY_COLOR] if vc and arr[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var n := idx.size() if idx.size() > 0 else v.size()
	for k in xfs.size():
		var xf: Transform3D = xfs[k]
		var ic: Color = cols[k] if cols.size() > 0 and vc else Color.WHITE
		for t in range(0, n - 2, 3):
			var a := idx[t] if idx.size() > 0 else t
			var b := idx[t + 1] if idx.size() > 0 else t + 1
			var d := idx[t + 2] if idx.size() > 0 else t + 2
			var pa := xf * v[a]
			var pb := xf * v[b]
			var pd := xf * v[d]
			var col := alb * ic
			if c.size() > 0:
				col = col * ((c[a] + c[b] + c[d]) / 3.0)
			out.append_array([pa.x, pa.y, pa.z, pb.x, pb.y, pb.z, pd.x, pd.y, pd.z, col.r, col.g, col.b, emi.r, emi.g, emi.b])
