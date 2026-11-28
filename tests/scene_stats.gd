extends Node
func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	var total := 0
	var by_class := {}
	var by_mat := {}
	var shadow := 0
	var skinned := 0
	var lights := 0
	var parts := 0
	var labels := 0
	var tris := 0
	var static_meshes := 0
	var under_body := 0
	var stack := [scene]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			total += 1
			var cls := mi.mesh.get_class()
			by_class[cls] = by_class.get(cls, 0) + 1
			var m: Material = mi.material_override if mi.material_override else mi.get_active_material(0)
			var key := "%s|%s" % [m.get_class() if m else "none", m.resource_name if m else ""]
			by_mat[key] = by_mat.get(key, 0) + 1
			if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				shadow += 1
			if mi.skin != null or mi.get_skeleton_path() != NodePath(""):
				skinned += 1
			var p := n.get_parent()
			var is_char := false
			while p:
				if p is CharacterBody3D:
					is_char = true
					break
				p = p.get_parent()
			if not is_char:
				static_meshes += 1
			tris += mi.mesh.get_faces().size() / 3 if mi.mesh is PrimitiveMesh else 0
		elif n is Light3D:
			lights += 1
		elif n is CPUParticles3D or n is GPUParticles3D:
			parts += 1
		elif n is Label3D:
			labels += 1
	var owners := {}
	var st2 := [scene]
	while not st2.is_empty():
		var n2: Node = st2.pop_back()
		for c2 in n2.get_children():
			st2.append(c2)
		if n2 is MeshInstance3D and (n2 as MeshInstance3D).is_visible_in_tree() and (n2 as MeshInstance3D).mesh != null:
			var pp := n2
			var chain := ""
			var depth := 0
			while pp and depth < 4:
				chain = "%s/%s" % [pp.name, chain]
				pp = pp.get_parent()
				depth += 1
			var k2 := chain.get_slice("/", 1) if false else chain
			owners[k2] = owners.get(k2, 0) + 1
	var ok := owners.keys()
	ok.sort_custom(func(a, b): return owners[a] > owners[b])
	for k3 in ok.slice(0, 25):
		print("  OWNER %s x%d" % [k3, owners[k3]])
	print("STATS visible meshes %d (non-character %d), casting shadows %d, skinned-ish %d, lights %d, particles %d, label3d %d" % [total, static_meshes, shadow, skinned, lights, parts, labels])
	print("  by mesh class: ", by_class)
	var keys := by_mat.keys()
	keys.sort_custom(func(a, b): return by_mat[a] > by_mat[b])
	for k in keys.slice(0, 14):
		print("  mat %s x%d" % [k, by_mat[k]])
	get_tree().quit()
