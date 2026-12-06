extends Node3D
## Preview rig: builds the real Foundry map and takes eye-level screenshots.
var views := {
	"a_site": [Vector3(-26, 1.7, -8), Vector3(-36, 1.5, -20)],
	"a_site2": [Vector3(-38, 1.7, -24), Vector3(-26, 1.5, -10)],
	"b_site": [Vector3(26, 1.7, -8), Vector3(36, 1.5, -20)],
	"b_site2": [Vector3(38, 1.7, -24), Vector3(26, 1.5, -10)],
	"court": [Vector3(0, 1.7, 8), Vector3(0, 1.6, -6)],
	"mid_s": [Vector3(0, 1.7, 34), Vector3(0, 1.5, 12)],
	"a_main": [Vector3(-31, 1.7, 42), Vector3(-31, 1.5, 8)],
	"spawn": [Vector3(0, 1.7, 46), Vector3(0, 1.5, 36)],
	"link": [Vector3(-20, 1.7, -22), Vector3(-14, 1.5, -12)],
	"top": [Vector3(0, 70, 55), Vector3(0, 0, 0)],
}
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var want: Array = []
	for a in args:
		want.append(a)
	if want.is_empty():
		want = views.keys()
	var m := FoundryMap.new()
	add_child(m)
	var t0 := Time.get_ticks_msec()
	m.build()
	print("MAPBUILD ms=", Time.get_ticks_msec() - t0, " stats=", m.dressing_stats)
	var nmesh := 0
	var ntri := 0
	for n in m.find_children("*", "MeshInstance3D", true, false):
		nmesh += 1
		var mm := (n as MeshInstance3D).mesh
		if mm != null:
			for sidx in mm.get_surface_count():
				var arr := mm.surface_get_arrays(sidx)
				var idx = arr[Mesh.ARRAY_INDEX]
				ntri += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	print("MAPMESH meshes=", nmesh, " tris=", ntri)
	m.set_barriers(false)
	var cam := Camera3D.new()
	cam.fov = 75
	cam.far = 400
	add_child(cam)
	cam.current = true
	for k in want:
		var v: Array = views[k]
		cam.position = v[0]
		cam.look_at(v[1])
		for i in 6:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/map/%s.png" % k)
	get_tree().quit()
