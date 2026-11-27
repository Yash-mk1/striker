extends SceneTree
## Turns tiger_sdf.py output into res://assets/props/tiger_statue.res (vertex-coloured mesh).
## Run: godot --headless -s tools/props/tiger_build.gd -- /tmp/tiger.bin
func _init() -> void:
	var path := OS.get_cmdline_user_args()[0]
	var f := FileAccess.open(path, FileAccess.READ)
	var nv := f.get_32()
	var nf := f.get_32()
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	pos.resize(nv)
	nor.resize(nv)
	col.resize(nv)
	for i in nv:
		pos[i] = Vector3(f.get_float(), f.get_float(), f.get_float())
	for i in nv:
		nor[i] = Vector3(f.get_float(), f.get_float(), f.get_float())
	for i in nv:
		col[i] = Color(f.get_float(), f.get_float(), f.get_float())
	var idx := PackedInt32Array()
	idx.resize(nf * 3)
	for i in nf:
		# marching cubes winding -> Godot's clockwise front faces
		idx[i * 3] = f.get_32()
		idx[i * 3 + 2] = f.get_32()
		idx[i * 3 + 1] = f.get_32()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr)
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.metallic = 0.75
	mat.roughness = 0.38
	mesh.surface_set_material(0, mat)
	DirAccess.make_dir_recursive_absolute("res://assets/props")
	print("save ", ResourceSaver.save(mesh, "res://assets/props/tiger_statue.res"), " tris ", nf, " lods ", im.get_surface_lod_count(0))
	quit()
