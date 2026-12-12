class_name MeshMerge
extends RefCounted
## Combines the many small meshes of a static model (a gun is often 10-50 separate meshes) into a
## single mesh with one surface per material. Same picture, but one draw call per material instead of
## one per part. Markers and other non-mesh nodes (Muzzle, GripR, Sight...) are kept where they were.

const MIN_MESHES := 4        # smaller models are not worth merging


## Returns how many draw calls the merge saved (0 if the model was left alone).
static func merge(root: Node3D) -> int:
	var items: Array = []     # [MeshInstance3D, transform relative to root]
	_collect(root, Transform3D.IDENTITY, items)
	if items.size() < MIN_MESHES:
		return 0
	var before := 0
	var groups := {}          # material instance id -> group dict
	var order: Array = []
	var used: Array[MeshInstance3D] = []
	for it in items:
		var mi: MeshInstance3D = it[0]
		var xf: Transform3D = it[1]
		var mesh := mi.mesh
		if not _mergeable(mesh):
			continue
		for s in mesh.get_surface_count():
			var mat := mi.get_active_material(s)
			var key := mat.get_instance_id() if mat else 0
			if not groups.has(key):
				groups[key] = _new_group(mat)
				order.append(key)
			_append(groups[key], mesh.surface_get_arrays(s), xf)
			before += 1
		used.append(mi)
	if used.is_empty():
		return 0
	var am := ArrayMesh.new()
	var idx := 0
	for key in order:
		var g: Dictionary = groups[key]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g.v
		arrays[Mesh.ARRAY_NORMAL] = g.n
		arrays[Mesh.ARRAY_TEX_UV] = g.uv
		if g.has_col:
			arrays[Mesh.ARRAY_COLOR] = g.col
		if g.all_tan:
			arrays[Mesh.ARRAY_TANGENT] = g.tan
		arrays[Mesh.ARRAY_INDEX] = g.idx
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if g.mat:
			am.surface_set_material(idx, g.mat)
		idx += 1
	# Take the originals out (keeping any marker/child that hung off them).
	for mi in used:
		var parent := mi.get_parent()
		for c in mi.get_children():
			var local: Transform3D = mi.transform
			mi.remove_child(c)
			if c is Node3D:
				(c as Node3D).transform = local * (c as Node3D).transform
			c.owner = null          # the old owner (the imported scene root) no longer applies
			parent.add_child(c)
		parent.remove_child(mi)
		mi.free()
	var merged := MeshInstance3D.new()
	merged.name = "Merged"
	merged.mesh = with_lods(am)
	merged.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(merged)
	return before - am.get_surface_count()


## The merged mesh is new geometry, so it lost the LODs Godot generated for the imported parts. Build
## them again (same simplifier the importer uses), so a gun in a bot's hands 20 m away isn't drawn
## with its full 5-6k triangles. Small meshes, or a build without the simplifier, keep the plain mesh.
const LOD_MIN_TRIS := 1200


static func with_lods(am: ArrayMesh) -> ArrayMesh:
	var tris := 0
	for s in am.get_surface_count():
		var idx: Variant = am.surface_get_arrays(s)[Mesh.ARRAY_INDEX]
		tris += (idx as PackedInt32Array).size() / 3 if idx != null else 0
	if tris < LOD_MIN_TRIS:
		return am
	var im := ImporterMesh.new()
	for s in am.get_surface_count():
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, am.surface_get_arrays(s), [], {}, am.surface_get_material(s))
	im.generate_lods(25.0, 60.0, [])
	if im.get_surface_count() == 0 or im.get_surface_lod_count(0) == 0:
		return am
	var out := im.get_mesh()
	if out == null or out.get_surface_count() != am.get_surface_count():
		return am
	out.set_meta("lods", im.get_surface_lod_count(0))
	return out


static func _collect(n: Node, xf: Transform3D, out: Array) -> void:
	for c in n.get_children():
		if not (c is Node3D):
			continue
		var c3 := c as Node3D
		if not c3.visible or c3.top_level:
			continue
		var cx := xf * c3.transform
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			out.append([c, cx])
		_collect(c, cx, out)


static func _mergeable(mesh: Mesh) -> bool:
	if mesh is ArrayMesh:
		var am := mesh as ArrayMesh
		for s in am.get_surface_count():
			if am.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES:
				return false
			var fmt: int = am.surface_get_format(s)
			if (fmt & Mesh.ARRAY_FORMAT_BONES) != 0 or (fmt & Mesh.ARRAY_FORMAT_WEIGHTS) != 0:
				return false
	elif not (mesh is PrimitiveMesh):
		return false          # other mesh kinds: leave alone
	return mesh.get_surface_count() > 0


static func _new_group(mat: Material) -> Dictionary:
	return {"mat": mat, "v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
		"col": PackedColorArray(), "tan": PackedFloat32Array(), "idx": PackedInt32Array(),
		"has_col": false, "all_tan": true}


static func _append(g: Dictionary, arr: Array, xf: Transform3D) -> void:
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var count := verts.size()
	if count == 0:
		return
	# NB: typed locals share the dictionary's arrays; `(g.v as PackedVector3Array)` would be a copy.
	var gv: PackedVector3Array = g.v
	var gn: PackedVector3Array = g.n
	var guv: PackedVector2Array = g.uv
	var gcol: PackedColorArray = g.col
	var gtan: PackedFloat32Array = g.tan
	var gidx: PackedInt32Array = g.idx
	var base := gv.size()
	var nb := xf.basis.inverse().transposed()
	gv.append_array(xf * verts)
	var norms: Variant = arr[Mesh.ARRAY_NORMAL]
	if norms != null and (norms as PackedVector3Array).size() == count:
		var tn: PackedVector3Array = Transform3D(nb, Vector3.ZERO) * (norms as PackedVector3Array)
		var sc := xf.basis.get_scale()
		if absf(sc.x - 1.0) > 0.001 or absf(sc.y - 1.0) > 0.001 or absf(sc.z - 1.0) > 0.001:
			for k in count:
				tn[k] = tn[k].normalized()      # scaled parts: bring the normals back to unit length
		gn.append_array(tn)
	else:
		var up := PackedVector3Array()
		up.resize(count)
		up.fill(Vector3.UP)
		gn.append_array(up)
	var uvs: Variant = arr[Mesh.ARRAY_TEX_UV]
	if uvs != null and (uvs as PackedVector2Array).size() == count:
		guv.append_array(uvs as PackedVector2Array)
	else:
		var z := PackedVector2Array()
		z.resize(count)
		guv.append_array(z)
	var cols: Variant = arr[Mesh.ARRAY_COLOR]
	var have_cols: bool = cols != null and (cols as PackedColorArray).size() == count
	if have_cols and not g.has_col:
		# Earlier parts had no colours: back-fill white so the arrays line up.
		g.has_col = true
		for k in base:
			gcol.append(Color.WHITE)
	if g.has_col:
		if have_cols:
			gcol.append_array(cols as PackedColorArray)
		else:
			for k in count:
				gcol.append(Color.WHITE)
	var tans: Variant = arr[Mesh.ARRAY_TANGENT]
	if tans != null and (tans as PackedFloat32Array).size() == count * 4:
		var t: PackedFloat32Array = tans
		for k in count:
			var tv := (xf.basis * Vector3(t[k * 4], t[k * 4 + 1], t[k * 4 + 2])).normalized()
			gtan.append(tv.x)
			gtan.append(tv.y)
			gtan.append(tv.z)
			gtan.append(t[k * 4 + 3])
	else:
		g.all_tan = false
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var src: PackedInt32Array
	if idx != null and (idx as PackedInt32Array).size() > 0:
		src = idx
	else:
		src = PackedInt32Array()
		src.resize(count)
		for k in count:
			src[k] = k
	var flip := xf.basis.determinant() < 0.0
	var n := src.size() - src.size() % 3
	var out := PackedInt32Array()
	out.resize(n)
	var j := 0
	while j < n:
		out[j] = src[j] + base
		out[j + 1] = src[j + 2] + base if flip else src[j + 1] + base
		out[j + 2] = src[j + 1] + base if flip else src[j + 2] + base
		j += 3
	gidx.append_array(out)
