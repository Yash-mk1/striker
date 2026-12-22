extends Node
## Gun meshes are merged into few surfaces: same triangles and bounds, markers kept, far fewer draw calls.
var _passed := 0
var _failed := 0

func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  %s" % what)

func _stats(n: Node) -> Dictionary:
	var surfaces := 0
	var tris := 0
	var inst := 0
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.visible:
			continue
		inst += 1
		surfaces += m.mesh.get_surface_count()
		for s in m.mesh.get_surface_count():
			var arr := m.mesh.surface_get_arrays(s)
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			tris += (idx as PackedInt32Array).size() / 3 if idx != null and (idx as PackedInt32Array).size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
		# bounds in the model's root space
		var xf := Transform3D.IDENTITY
		var p: Node = m
		while p != n and p != null:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var b := xf * m.mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return {"surfaces": surfaces, "tris": tris, "inst": inst, "box": box}

func _ready() -> void:
	print("-- every gun, merged vs not merged")
	var total_before := 0
	var total_after := 0
	for id in GameData.weapons:
		var def: Dictionary = GameData.weapon(id)
		var model_name: String = def.get("model", "")
		var rx: Dictionary = def.get("reflex", {})
		# Unmerged reference: build exactly as weapon_for does, minus the merge.
		var ref := ModelFactory.weapon_model(model_name, false)
		var builtin := bool(rx.get("builtin", false))     # the model has its own optic: no attachment
		if not rx.is_empty() and not builtin:
			for hn in rx.get("hide", []):
				var part := ref.find_child(hn, true, false) as Node3D
				if part:
					part.visible = false
			var sight := ModelFactory.reflex_sight()
			var pp: Array = rx.get("pos", [0, 0.09, -0.05])
			sight.position = Vector3(pp[0], pp[1], pp[2])
			ref.add_child(sight)
			var rmk := ref.find_child("Sight", true, false) as Node3D
			if rmk == null:
				rmk = Marker3D.new()
				rmk.name = "Sight"
				ref.add_child(rmk)
			rmk.position = Vector3(0, sight.position.y + ModelFactory.REFLEX_WINDOW_Y, 0)
		if def.has("optic"):
			var og := (load("res://models/weapons/%s.glb" % def.optic.model) as PackedScene).instantiate() as Node3D
			og.position = Vector3(def.optic.pos[0], def.optic.pos[1], def.optic.pos[2])
			ref.add_child(og)
			(ref.find_child("Sight", true, false) as Node3D).position = og.position
		var merged := ModelFactory.weapon_for(def)
		var a := _stats(ref)
		var b := _stats(merged)
		total_before += a.surfaces
		total_after += b.surfaces
		print("  %-14s draw calls %3d -> %2d   tris %6d -> %6d" % [id, a.surfaces, b.surfaces, a.tris, b.tris])
		check(a.tris == b.tris, "%s: same triangle count" % id)
		var ab: AABB = a.box
		var bb: AABB = b.box
		# Part boxes are inflated when a part is rotated, the merged mesh has exact vertex bounds:
		# it must sit inside the old box and still be nearly as large.
		var inside := ab.grow(0.002).encloses(bb)
		var close := bb.size.x >= ab.size.x * 0.85 and bb.size.y >= ab.size.y * 0.85 and bb.size.z >= ab.size.z * 0.85
		if not (inside and close):
			print("      ref %s  merged %s" % [ab, bb])
		check(inside and close, "%s: same bounds (merged is exact, inside the old box)" % id)
		check(b.surfaces <= a.surfaces, "%s: never more draw calls" % id)
		for marker in ["Muzzle", "GripR", "GripL"]:
			var had := ref.find_child(marker, true, false) != null
			var has := merged.find_child(marker, true, false) != null
			if had:
				var pa := (ref.find_child(marker, true, false) as Node3D)
				var pb := (merged.find_child(marker, true, false) as Node3D)
				var xa := _rel(pa, ref)
				var xb := _rel(pb, merged)
				check(has and xa.origin.distance_to(xb.origin) < 0.0005, "%s: %s marker kept in place" % [id, marker])
		if not rx.is_empty() and not builtin:
			var sa := ref.find_child("Sight", true, false) as Node3D
			var sb := merged.find_child("Sight", true, false) as Node3D
			check(sa != null and sb != null and _rel(sa, ref).origin.distance_to(_rel(sb, merged).origin) < 0.0005, "%s: sight marker kept in place" % id)
		ref.free()
		merged.free()
	print("  total draw calls across all guns: %d -> %d" % [total_before, total_after])
	# The CC0 guns arrive as few meshes with one material each, so there is little left to merge.
	check(total_after <= total_before and total_after <= 6 * 10, "all guns together stay within 6 draw calls each")
	print("-- timing")
	var t0 := Time.get_ticks_usec()
	for i in 20:
		var g := ModelFactory.weapon_for(GameData.weapon("wasp"))
		g.free()
	print("  building a merged Wasp: %.2f ms each" % ((Time.get_ticks_usec() - t0) / 20000.0))
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)

func _rel(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != root and p != null:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
