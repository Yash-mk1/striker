extends SceneTree
## Converts the CC0 "Ultimate Gun Pack" by Quaternius (OBJ + MTL) into game-ready .glb gun models:
## barrel along -Z, scaled to the game's gun sizes, with Muzzle / GripR / GripL / Mag / Sight markers.
## Run:  godot --headless --path . --script tools/props/import_guns.gd -- /path/to/pack/OBJ
## Source: https://quaternius.itch.io/50-lowpoly-guns  (CC0 1.0, public domain)

# id -> [obj, target length (m), extra part, gun-specific marker overrides]
const GUNS := {
	"sidekick": ["Pistol_1", 0.21, "", {}],
	"hush": ["Pistol_4", 0.26, "Silencer_Short", {}],
	"hammer": ["Revolver_3", 0.30, "", {}],
	"wasp": ["SubmachineGun_3", 0.56, "", {}],
	"kestrel": ["AssaultRifle2_1", 0.84, "", {}],
	"raptor": ["AssaultRifle_2", 0.90, "", {}],
	"longbow": ["SniperRifle_2", 1.22, "", {}],
	"knife": ["Bayonet_2", 0.29, "", {}],
	"leech": ["Revolver_5", 0.30, "", {}],
	"innate_hunter": ["SniperRifle_3", 1.22, "", {}],
}

var _src := ""
var _reflex := {}      # id -> suggested reflex-sight position (x, y, z) in gun space


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	_src = args[0] if args.size() > 0 else "/tmp/qgun/x/OBJ"
	for id in GUNS:
		var g: Array = GUNS[id]
		var main_path := _src.path_join(g[0] + ".obj")
		if not FileAccess.file_exists(main_path):
			main_path = _src.path_join("Accessories").path_join(g[0] + ".obj")
		var parts: Array = [_load_obj(main_path)]
		if g[2] != "":
			parts.append(_load_obj(_src.path_join("Accessories").path_join(g[2] + ".obj")))
		var root := _build(id, g[0], parts, g[1], g[3])
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		doc.append_from_scene(root, state)
		var out := "res://models/weapons/gun_%s.glb" % id
		var err := doc.write_to_filesystem(state, out)
		print("%-14s %-16s -> %s (%s)" % [id, g[0], out, "ok" if err == OK else "ERROR %d" % err])
		root.free()
	var f := FileAccess.open("/tmp/gun_reflex.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_reflex))
	f.close()
	quit()


## {mats: {name: Color}, faces: {name: [[Vector3 pos, Vector3 normal, Vector2 uv] x3 ...]}}
func _load_obj(path: String) -> Dictionary:
	var mats := {}
	var mtl_path := path.get_basename() + ".mtl"
	if FileAccess.file_exists(mtl_path):
		var cur := ""
		for line in FileAccess.get_file_as_string(mtl_path).split("\n"):
			var t := line.strip_edges().split(" ", false)
			if t.size() >= 2 and t[0] == "newmtl":
				cur = t[1]
			elif t.size() >= 4 and t[0] == "Kd" and cur != "":
				mats[cur] = Color(float(t[1]), float(t[2]), float(t[3])).linear_to_srgb()     # MTL values are linear
	var v: Array[Vector3] = []
	var vn: Array[Vector3] = []
	var vt: Array[Vector2] = []
	var faces := {}
	var mat := "default"
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var t := line.strip_edges().split(" ", false)
		if t.size() < 2:
			continue
		match t[0]:
			"v": v.append(Vector3(float(t[1]), float(t[2]), float(t[3])))
			"vn": vn.append(Vector3(float(t[1]), float(t[2]), float(t[3])))
			"vt": vt.append(Vector2(float(t[1]), 1.0 - float(t[2])))
			"usemtl": mat = t[1]
			"f":
				var corners: Array = []
				for i in range(1, t.size()):
					var ix := t[i].split("/")
					var pi := int(ix[0]) - 1
					var ti := int(ix[1]) - 1 if ix.size() > 1 and ix[1] != "" else -1
					var ni := int(ix[2]) - 1 if ix.size() > 2 else -1
					corners.append([v[pi], vn[ni] if ni >= 0 else Vector3.UP, vt[ti] if ti >= 0 else Vector2.ZERO])
				if not faces.has(mat):
					faces[mat] = []
				for k in range(1, corners.size() - 1):
					(faces[mat] as Array).append_array([corners[0], corners[k], corners[k + 1]])
	return {"mats": mats, "faces": faces}


## Gun space after the rotation: forward = -Z, up = +Y, side = X. Origin stays at the pack's grip origin.
static func _rot(p: Vector3) -> Vector3:
	return Vector3(p.z, p.y, -p.x)


func _build(id: String, obj: String, parts: Array, length: float, over: Dictionary) -> Node3D:
	# Measure the main part in the pack's own axes (barrel along +X).
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	var main: Dictionary = parts[0]
	for m in main.faces:
		for c in main.faces[m]:
			lo = lo.min(c[0])
			hi = hi.max(c[0])
	var is_knife := obj.begins_with("Bayonet")
	var s := length / (hi.x - lo.x)
	var root := Node3D.new()
	root.name = id
	var extra_x := 0.0
	for pi in parts.size():
		var part: Dictionary = parts[pi]
		var shift := Vector3.ZERO
		if pi > 0:
			# Accessories (silencer) sit on the front of the barrel: slide so its back is at the muzzle.
			var plo := Vector3(INF, INF, INF)
			var phi := Vector3(-INF, -INF, -INF)
			for m in part.faces:
				for c in part.faces[m]:
					plo = plo.min(c[0])
					phi = phi.max(c[0])
			var barrel_y := _barrel_y(main, hi.x)
			shift = Vector3(hi.x - plo.x - 0.02, barrel_y - (plo.y + phi.y) * 0.5, -(plo.z + phi.z) * 0.5)
		var mesh := ArrayMesh.new()
		for m in part.faces:
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			var mt := StandardMaterial3D.new()
			mt.albedo_color = part.mats.get(m, Color(0.2, 0.2, 0.22))
			mt.metallic = 0.45
			mt.roughness = 0.5
			st.set_material(mt)
			for c in part.faces[m]:
				st.set_normal(_rot(c[1]))
				st.set_uv(c[2])
				st.add_vertex(_rot(c[0] + shift) * s)
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, st.commit_to_arrays())
			mesh.surface_set_material(mesh.get_surface_count() - 1, mt)
		var mi := MeshInstance3D.new()
		mi.name = "Body" if pi == 0 else "Part%d" % pi
		mi.mesh = mesh
		root.add_child(mi)
		if pi > 0:
			extra_x = (hi.x + shift.x + (hi.x - lo.x) * 0.0)
	# ---- markers (computed in the pack's axes, then converted) ----
	var muzzle_x := hi.x
	if parts.size() > 1:
		var phi2 := -INF
		for m in parts[1].faces:
			for c in parts[1].faces[m]:
				phi2 = maxf(phi2, c[0].x)
		var plo2 := INF
		for m in parts[1].faces:
			for c in parts[1].faces[m]:
				plo2 = minf(plo2, c[0].x)
		muzzle_x = hi.x - 0.02 + (phi2 - plo2)
	var by := _barrel_y(main, hi.x)
	_marker(root, "Muzzle", Vector3(muzzle_x, by, 0.0) , s)
	var spec := _marker_spec(id, lo, hi, by, main, s)
	for k in spec:
		_marker(root, k, spec[k], s)
	for k in over:
		_marker(root, k, over[k], s)
	if is_knife:
		for k in ["GripL", "Mag", "Sight"]:
			var n := root.get_node_or_null(k)
			if n:
				root.remove_child(n)
				n.free()
	return root


## y of the barrel near the front of the gun
func _barrel_y(part: Dictionary, max_x: float) -> float:
	var tot := 0.0
	var n := 0
	for m in part.faces:
		for c in part.faces[m]:
			if c[0].x > max_x - 0.12:
				tot += c[0].y
				n += 1
	return tot / maxf(n, 1)


func _marker(root: Node3D, name: String, p_pack: Vector3, s: float) -> void:
	var mk := Node3D.new()
	mk.name = name
	mk.position = _rot(p_pack) * s
	root.add_child(mk)


## Grip / support hand / magazine / sight points in the pack's axes (x forward, y up).
func _marker_spec(id: String, lo: Vector3, hi: Vector3, by: float, main: Dictionary, s: float) -> Dictionary:
	var len := hi.x - lo.x
	var pistol := id in ["sidekick", "hush", "hammer", "leech"]
	var sniper := id in ["longbow", "innate_hunter"]
	# Highest point over the receiver (not the far-forward barrel, not the stock).
	var top := -INF
	var rail_top := -INF
	for m in main.faces:
		for c in main.faces[m]:
			var p: Vector3 = c[0]
			if p.x > lo.x + len * 0.30 and p.x < lo.x + len * 0.80:
				top = maxf(top, p.y)
			if p.x > 0.0 and p.x < 0.6:
				rail_top = maxf(rail_top, p.y)
	# Pistol grip = the part hanging below the receiver at the back (x < grip_x_max); magazine = hanging part in front of it.
	var grip_x_max := 0.5 if pistol else 0.45
	var gx := 0.0; var gy := 0.0; var gn := 0
	var mx := 0.0; var my := 0.0; var mn := 0
	var low_y := INF
	for m in main.faces:
		for c in main.faces[m]:
			var p: Vector3 = c[0]
			if p.y < -0.12 and p.x > -0.35 and p.x < grip_x_max:
				gx += p.x; gy += p.y; gn += 1
			elif not pistol and p.y < -0.12 and p.x >= grip_x_max and p.x < len * 0.45:
				low_y = minf(low_y, p.y)
	for m in main.faces:
		for c in main.faces[m]:
			var p: Vector3 = c[0]
			if not pistol and p.y < low_y * 0.55 and p.x >= grip_x_max and p.x < len * 0.45:
				mx += p.x; my += p.y; mn += 1
	var grip := Vector3(gx / maxf(gn, 1), gy / maxf(gn, 1) * 0.5, 0.0)   # about the middle of the grip
	var spec := {}
	spec["GripR"] = grip
	if id == "knife":
		spec["GripR"] = Vector3(lo.x + len * 0.2, (lo.y + hi.y) * 0.5, 0.0)
	if pistol:
		# support hand cups the shooting hand: 2.2 cm to the left, 3 cm lower (the game's pistol convention)
		spec["GripL"] = grip + Vector3(0.0, -0.03 / s, 0.0) + Vector3(0.0, 0.0, -0.022 / s * 0.0)
		spec["Mag"] = Vector3(grip.x, lo.y * 0.9, 0.0)
		spec["Sight"] = Vector3(0.3, top, 0.0)
	else:
		spec["GripL"] = Vector3(hi.x * 0.52, by - 0.25, 0.0)
		spec["Mag"] = Vector3(mx / maxf(mn, 1), my / maxf(mn, 1), 0.0) if mn > 0 else Vector3(grip.x + 0.8, grip.y, 0.0)
		spec["Sight"] = Vector3(0.0, (top - 0.2) if sniper else rail_top, 0.0)
	_reflex[id] = [0.0, rail_top * s, -0.35 * s]
	return spec
