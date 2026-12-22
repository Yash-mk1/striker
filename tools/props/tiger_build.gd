extends SceneTree
## Turns tiger_make.py output into res://assets/props/tiger_statue.res (baked bronze textures, with LODs).
## Run: godot --headless -s tools/props/tiger_build.gd -- /tmp/tiger.bin
func _init() -> void:
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.READ)
	var nv := f.get_32()
	var nf := f.get_32()
	var pos := f.get_buffer(nv * 12).to_vector3_array()
	var nor := f.get_buffer(nv * 12).to_vector3_array()
	var uv := f.get_buffer(nv * 8).to_vector2_array()
	var idx := f.get_buffer(nf * 12).to_int32_array()
	for i in nf:                       # Godot's front faces are clockwise
		var t := idx[i * 3 + 1]
		idx[i * 3 + 1] = idx[i * 3 + 2]
		idx[i * 3 + 2] = t
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var st := SurfaceTool.new()
	st.create_from_arrays(arr)
	st.generate_tangents()
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
	im.generate_lods(25.0, 60.0, [])
	var mesh := im.get_mesh()
	var mat := ORMMaterial3D.new()
	mat.albedo_color = Color(0.58, 0.52, 0.47)
	mat.metallic = 1.0                 # shaders/map_surface multiplies the texture by this
	mat.albedo_texture = load("res://assets/props/tiger_diff.jpg")
	mat.orm_texture = load("res://assets/props/tiger_orm.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://assets/props/tiger_nor.png")
	mesh.surface_set_material(0, mat)
	print("save ", ResourceSaver.save(mesh, "res://assets/props/tiger_statue.res"), " tris ", nf, " lods ", im.get_surface_lod_count(0))
	quit()
