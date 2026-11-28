extends Node
func _tris(n: Node) -> int:
	var t := 0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		if m:
			for s in m.get_surface_count():
				var arr := m.surface_get_arrays(s)
				var idx = arr[Mesh.ARRAY_INDEX]
				if idx != null and (idx as PackedInt32Array).size() > 0:
					t += (idx as PackedInt32Array).size() / 3
				else:
					t += (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return t
func _ready() -> void:
	print("TRIS guns:")
	for id in GameData.weapons:
		var def: Dictionary = GameData.weapon(id)
		var g := ModelFactory.weapon_for(def)
		add_child(g)
		print("  %-10s %6d tris  (%d meshes)" % [id, _tris(g), g.find_children("*", "MeshInstance3D", true, false).size()])
		g.queue_free()
	for a in ["aria", "scout", "blaze"]:
		if GameData.agent(a).is_empty():
			continue
		var b: Node3D = AgentVisuals.body(GameData.agent(a), Color.WHITE)
		add_child(b)
		print("  body %-7s %6d tris  (%d meshes)" % [a, _tris(b), b.find_children("*", "MeshInstance3D", true, false).size()])
	get_tree().quit()
