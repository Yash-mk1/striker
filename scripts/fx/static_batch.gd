class_name StaticBatch
extends RefCounted
## Merges static map meshes that share a material into one mesh per area of the map (a "chunk"), the
## way mobile shooters batch their level art (Fortnite's "group smaller objects into one larger asset").
## Same triangles and the same look; fewer draw calls in the main pass and the shadow pass.
## Chunks keep the batches small enough that frustum and occlusion culling still skip far rooms.
## Only plain opaque meshes are merged: anything scripted, transparent, with children, a shader
## material or its own visibility range is left exactly as it was.

const CHUNK := 24.0           # metres per side of a batching chunk


## Returns {"before": draw calls, "after": draw calls}.
static func batch(root: Node3D, chunk := CHUNK) -> Dictionary:
	var groups := {}
	var order: Array = []
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not _mergeable(mi, root):
			continue
		var xf := _relative(mi, root)
		var c := xf * mi.get_aabb().get_center()
		var am := mi.mesh as ArrayMesh
		var key := "%d|%d|%d|%d|%d|%d" % [mi.material_override.get_instance_id(), mi.cast_shadow, mi.layers,
			floori(c.x / chunk), floori(c.z / chunk), am.surface_get_format(0) & _CHANNELS]
		if not groups.has(key):
			groups[key] = []
			order.append(key)
		groups[key].append([mi, xf])
	var before := 0
	var after := 0
	for key in order:
		var list: Array = groups[key]
		before += list.size()
		after += 1
		if list.size() < 2:
			continue
		_merge(root, list)
	return {"before": before, "after": after}


const _CHANNELS := Mesh.ARRAY_FORMAT_NORMAL | Mesh.ARRAY_FORMAT_TANGENT | Mesh.ARRAY_FORMAT_COLOR \
	| Mesh.ARRAY_FORMAT_TEX_UV | Mesh.ARRAY_FORMAT_TEX_UV2


static func _mergeable(mi: MeshInstance3D, root: Node3D) -> bool:
	if mi.get_script() != null or mi.get_child_count() > 0 or not mi.is_visible_in_tree() or mi.top_level:
		return false
	if not (mi.mesh is ArrayMesh) or mi.mesh.get_surface_count() != 1 or mi.skin != null:
		return false
	var mat := mi.material_override as BaseMaterial3D
	if mat == null or mi.material_overlay != null:
		return false
	if mat.transparency in [BaseMaterial3D.TRANSPARENCY_ALPHA, BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS]:
		return false          # sorted per object: merging would change which transparent part draws first
	if mat.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED or mat.blend_mode != BaseMaterial3D.BLEND_MODE_MIX:
		return false
	if mi.visibility_range_end > 0.0 or mi.visibility_range_begin > 0.0 or mi.ignore_occlusion_culling:
		return false
	var am := mi.mesh as ArrayMesh
	if am.surface_get_primitive_type(0) != Mesh.PRIMITIVE_TRIANGLES:
		return false
	var fmt := am.surface_get_format(0)
	if (fmt & (Mesh.ARRAY_FORMAT_BONES | Mesh.ARRAY_FORMAT_WEIGHTS | Mesh.ARRAY_FORMAT_CUSTOM0)) != 0:
		return false
	if am.get_blend_shape_count() > 0:
		return false
	return true


static func _relative(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _merge(root: Node3D, list: Array) -> void:
	var first: MeshInstance3D = list[0][0]
	var fmt := (first.mesh as ArrayMesh).surface_get_format(0)
	var v := PackedVector3Array()
	var nrm := PackedVector3Array()
	var tan := PackedFloat32Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	for it in list:
		var mi: MeshInstance3D = it[0]
		var xf: Transform3D = it[1]
		var a := (mi.mesh as ArrayMesh).surface_get_arrays(0)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var base := v.size()
		var ident := xf.is_equal_approx(Transform3D.IDENTITY)
		v.append_array(verts if ident else xf * verts)
		if fmt & Mesh.ARRAY_FORMAT_NORMAL:
			var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			if not ident:
				nn = Transform3D(xf.basis.inverse().transposed(), Vector3.ZERO) * nn
				for k in nn.size():
					nn[k] = nn[k].normalized()
			nrm.append_array(nn)
		if fmt & Mesh.ARRAY_FORMAT_TANGENT:
			var tt: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			if not ident:
				tt = tt.duplicate()
				for k in range(0, tt.size(), 4):
					var t3 := (xf.basis * Vector3(tt[k], tt[k + 1], tt[k + 2])).normalized()
					tt[k] = t3.x
					tt[k + 1] = t3.y
					tt[k + 2] = t3.z
			tan.append_array(tt)
		if fmt & Mesh.ARRAY_FORMAT_COLOR:
			col.append_array(a[Mesh.ARRAY_COLOR])
		if fmt & Mesh.ARRAY_FORMAT_TEX_UV:
			uv.append_array(a[Mesh.ARRAY_TEX_UV])
		if fmt & Mesh.ARRAY_FORMAT_TEX_UV2:
			uv2.append_array(a[Mesh.ARRAY_TEX_UV2])
		var ii: Variant = a[Mesh.ARRAY_INDEX]
		if ii != null and (ii as PackedInt32Array).size() > 0:
			var src: PackedInt32Array = ii
			var off := PackedInt32Array()
			off.resize(src.size())
			for k in src.size():
				off[k] = src[k] + base
			idx.append_array(off)
		else:
			for k in verts.size():
				idx.append(base + k)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	if fmt & Mesh.ARRAY_FORMAT_NORMAL:
		arrays[Mesh.ARRAY_NORMAL] = nrm
	if fmt & Mesh.ARRAY_FORMAT_TANGENT:
		arrays[Mesh.ARRAY_TANGENT] = tan
	if fmt & Mesh.ARRAY_FORMAT_COLOR:
		arrays[Mesh.ARRAY_COLOR] = col
	if fmt & Mesh.ARRAY_FORMAT_TEX_UV:
		arrays[Mesh.ARRAY_TEX_UV] = uv
	if fmt & Mesh.ARRAY_FORMAT_TEX_UV2:
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var out := MeshInstance3D.new()
	out.name = "Batch_" + first.name
	out.mesh = am
	out.material_override = first.material_override
	out.cast_shadow = first.cast_shadow
	out.layers = first.layers
	out.gi_mode = first.gi_mode
	root.add_child(out)
	for it in list:
		var mi: MeshInstance3D = it[0]
		mi.get_parent().remove_child(mi)
		mi.free()
