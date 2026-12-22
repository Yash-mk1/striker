class_name FoundryKitbash
extends RefCounted
## Kitbash pass (graphics loop): breaks up the flat walls the way high-end games do, with a mix of
##  - 3D trim: a stone plinth along every wall base, a stucco string course, stone quoins on outside corners
##  - 3D fragments: conduit runs with brackets and junction boxes, small clutter at wall bases (pots with
##    plants, bins, sacks)
##  - 2D pieces from an atlas (tools/art/make_kitbash_decals.py): climbing ivy, hanging vines, patches of
##    exposed brick where the plaster has broken away
## Visual only (no collision), merged per material: ~6 draw calls for the whole map. Low quality keeps
## the plinth only.

const DEC := "res://assets/textures/decals/kitbash.png"
const PLINTH_H := 0.42
const COURSE_Y := 3.05
const CONDUIT_Y := 3.42
const GREENS := [Color(0.22, 0.42, 0.2), Color(0.3, 0.5, 0.24), Color(0.18, 0.36, 0.22)]

static var _dec_mat: StandardMaterial3D


static func build(map: FoundryMap, root: Node3D) -> Dictionary:
	var q := Settings.quality
	var b := {}
	var node := Node3D.new()
	node.name = "Kitbash"
	root.add_child(node)
	var scan := FoundryDetail._scan()
	var faces: Array = scan.faces
	for f in faces:
		_face(b, str(f[0]), f[1], f[2], f[3], q)
	if q >= 1:
		_quoins(b, faces)
		if bool(FoundryMap.LAYOUT.get("puddles", false)):
			_puddles(b, scan.cells)
	_commit(b, node)
	return {"kitbash_quads": FoundryDetail._count(b)}


static func _h(a: Vector3, n: Vector3, salt: int) -> float:
	return FoundryDressing._hash01(a, n, salt)


## Same value for every face on one straight wall line (so pipes run the whole wall, not one cell).
static func _line_hash(a: Vector3, n: Vector3, salt: int) -> float:
	var key := Vector3(a.x if absf(n.x) > 0.5 else 0.0, 0.0, a.z if absf(n.z) > 0.5 else 0.0)
	return FoundryDressing._hash01(key, n, salt)


static func _face(b: Dictionary, area: String, a: Vector3, c: Vector3, n: Vector3, q: int) -> void:
	if area == "courtyard":          # the library's bookshelf walls stay as they are
		return
	var up := Vector3.UP
	var along := (c - a).normalized()
	var left := n.cross(Vector3.UP)
	var mid := (a + c) * 0.5
	var length := a.distance_to(c)
	var roofed := FoundryMap.ROOFED.has(area)

	# --- stone plinth along the wall base (every quality)
	var st := FoundryDetail._b(b, "kbstone|stone_blocks")
	FoundryDressing.uv_box(st, mid + n * 0.035 + up * PLINTH_H * 0.5, FoundryDressing._sz(n, length, PLINTH_H, 0.07), 1.2)
	FoundryDetail._box_full(st, mid + n * 0.05 + up * (PLINTH_H + 0.03), FoundryDressing._sz(n, length, 0.06, 0.1), 1.2)
	if q < 1:
		return

	# --- string course: a thin cream band across open-air walls
	if not roofed:
		var cr := FoundryDetail._b(b, "kbcream|stucco_cream")
		FoundryDetail._box_full(cr, mid + n * 0.03 + up * COURSE_Y, FoundryDressing._sz(n, length, 0.14, 0.06), 1.0)

	# --- conduit run (whole wall line), brackets every cell, a junction box now and then
	if _line_hash(a, n, 40) < 0.24:
		var p := FoundryDetail._b(b, "kbpipe|_paint")
		FoundryDetail._color(p, Color(0.32, 0.34, 0.36))
		FoundryDressing.uv_box(p, mid + n * 0.07 + up * CONDUIT_Y, FoundryDressing._sz(n, length, 0.07, 0.07), 1.0)
		FoundryDressing.uv_box(p, mid + n * 0.07 + up * (CONDUIT_Y + 0.12), FoundryDressing._sz(n, length, 0.045, 0.045), 1.0)
		FoundryDetail._color(p, Color(0.2, 0.21, 0.23))
		FoundryDressing.uv_box(p, a + along * 0.2 + n * 0.05 + up * (CONDUIT_Y + 0.06), FoundryDressing._sz(n, 0.06, 0.26, 0.1), 1.0)
		if _h(a, n, 41) < 0.3:
			FoundryDetail._color(p, Color(0.62, 0.64, 0.6))
			FoundryDressing.uv_box(p, mid + n * 0.1 + up * (CONDUIT_Y - 0.12), FoundryDressing._sz(n, 0.34, 0.42, 0.14), 1.0)
			FoundryDetail._color(p, Color(0.95, 0.75, 0.2))     # warning label
			FoundryDressing.uv_box(p, mid + n * 0.175 + up * (CONDUIT_Y - 0.05), FoundryDressing._sz(n, 0.16, 0.1, 0.01), 1.0)
			FoundryDetail._color(p, Color(0.32, 0.34, 0.36))     # drop to a meter box
			FoundryDressing.uv_box(p, mid + left * 0.1 + n * 0.07 + up * (CONDUIT_Y - 0.95), FoundryDressing._sz(n, 0.05, 1.5, 0.05), 1.0)
			FoundryDressing.uv_box(p, mid + left * 0.1 + n * 0.11 + up * 1.75, FoundryDressing._sz(n, 0.3, 0.38, 0.16), 1.0)

	# --- 2D pieces: exposed brick, climbing ivy, hanging vines
	var d := FoundryDetail._b(b, "kbdec|kbdec")
	var rb := _h(a, n, 42)
	if rb < 0.13:
		var y := 1.25 + _h(a, n, 43) * 1.2
		_cell(d, mid + left * ((_h(a, n, 44) - 0.5) * 0.6) + n * 0.009 + up * y, left * (0.5 + rb * 2.0), up * 0.38, 1, n)
	if not roofed:
		if _h(a, n, 45) < 0.1:
			_cell(d, mid + n * 0.085 + up * 1.25, left * 0.85, up * 1.25, 0, n)
		elif _h(a, n, 46) < 0.07:
			_cell(d, mid + left * 0.3 + n * 0.08 + up * (COURSE_Y - 0.75), left * 0.55, up * 0.75, 2, n)

	# --- clutter at the wall base (small, tucked against the wall)
	var ch := _h(a, n, 47)
	if ch < 0.085 and length >= 1.9:
		var spot := mid + left * ((_h(a, n, 48) - 0.5) * 0.8) + n * 0.32
		var kind := int(_h(a, n, 49) * 3.0)
		var cl := FoundryDetail._b(b, "kbclut|_paint")
		match kind:
			0:   # two terracotta pots with plants
				var pot := FoundryDetail._b(b, "kbpot|terracotta_tiles")
				for k in 2:
					var pp := spot + left * (k * 0.42 - 0.21)
					var s := 0.3 + k * 0.06
					FoundryDressing.uv_box(pot, pp + up * s * 0.45, Vector3(s * 0.9, s * 0.9, s * 0.9), 0.6)
					FoundryDressing.uv_box(pot, pp + up * (s * 0.9 + 0.03), Vector3(s, 0.06, s), 0.6)       # rim
					# The plant: two crossed leafy cards (2D) instead of green blocks.
					var dd := FoundryDetail._b(b, "kbdec|kbdec")
					var ph := 0.55 + s * 0.6
					for r in 2:
						var ax := (left if r == 0 else n) * (ph * 0.42)
						_cell(dd, pp + up * (s * 0.9 + ph * 0.5), ax, up * (ph * 0.5), 0, n if r == 0 else left)
			1:   # wheelie bin
				FoundryDetail._color(cl, Color(0.2, 0.36, 0.26))
				FoundryDressing.uv_box(cl, spot + up * 0.36, FoundryDressing._sz(n, 0.5, 0.72, 0.44), 1.0)
				FoundryDetail._color(cl, Color(0.15, 0.27, 0.2))
				FoundryDressing.uv_box(cl, spot + up * 0.75 - n * 0.02, FoundryDressing._sz(n, 0.54, 0.06, 0.5), 1.0)
			_:   # stacked sacks
				FoundryDetail._color(cl, Color(0.72, 0.63, 0.46))
				FoundryDressing.uv_box(cl, spot + up * 0.14, FoundryDressing._sz(n, 0.62, 0.28, 0.38), 1.0)
				FoundryDetail._color(cl, Color(0.66, 0.57, 0.4))
				FoundryDressing.uv_box(cl, spot + up * 0.4 + left * 0.06, FoundryDressing._sz(n, 0.56, 0.24, 0.34), 1.0)


## A leafy bush: three crossed leaf cards (atlas ivy cell) round a point, h metres tall. Used instead of
## the old solid green blobs in pots and planters everywhere on the maps.
static func bush(batch: FoundryDressing.Batch, base: Vector3, h: float, seed: float = 0.0) -> void:
	var w := h * 0.95
	for r in 3:
		var a := seed * TAU + r * PI / 3.0
		var ax := Vector3(cos(a), 0, sin(a)) * (w * 0.5)
		_cell(batch, base + Vector3(0, h * 0.5, 0), ax, Vector3(0, h * 0.5, 0), 0, Vector3(-sin(a), 0, cos(a)))


## Atlas cell quad (4 columns, 1 row). ax / ay are half-extents.
static func _cell(batch: FoundryDressing.Batch, centre: Vector3, ax: Vector3, ay: Vector3, cell: int, n: Vector3) -> void:
	var e := 0.004
	var u0 := cell / 4.0 + e
	var u1 := (cell + 1) / 4.0 - e
	FoundryDressing.quad(batch, [centre - ax - ay, centre + ax - ay, centre + ax + ay, centre - ax + ay],
		[Vector2(u0, 1.0 - e), Vector2(u1, 1.0 - e), Vector2(u1, e), Vector2(u0, e)], n)


## Stone quoins on outside wall corners: alternating long and short blocks up the corner.
static func _quoins(b: Dictionary, faces: Array) -> void:
	var at := {}
	for f in faces:
		for p in [f[1], f[2]]:
			var k := "%d,%d" % [roundi((p as Vector3).x * 10), roundi((p as Vector3).z * 10)]
			if not at.has(k):
				at[k] = []
			at[k].append(f)
	var st := FoundryDetail._b(b, "kbstone|stone_blocks")
	for k in at:
		var fs: Array = at[k]
		if fs.size() != 2 or str(fs[0][0]) == "courtyard":
			continue
		var n1: Vector3 = fs[0][3]
		var n2: Vector3 = fs[1][3]
		if absf(n1.dot(n2)) > 0.1:
			continue
		var p: Vector3 = fs[0][1] if (fs[0][1] as Vector3).distance_to(fs[1][1]) < 0.01 or (fs[0][1] as Vector3).distance_to(fs[1][2]) < 0.01 else fs[0][2]
		var other: Vector3 = fs[0][2] if p.distance_to(fs[0][1]) < 0.01 else fs[0][1]
		var other2: Vector3 = fs[1][2] if p.distance_to(fs[1][1]) < 0.01 else fs[1][1]
		var d1 := (other - p).normalized()
		var d2 := (other2 - p).normalized()
		if d1.dot(n2) >= 0.0:
			continue          # inside corner
		var y := PLINTH_H + 0.06
		var i := 0
		while y < 4.35:
			var h := 0.34
			var long := i % 2 == 0
			var s1 := 0.55 if long else 0.32
			var s2 := 0.32 if long else 0.55
			# block hugs both faces (sits inside the wall corner, 2 cm proud of each face)
			var centre := p + d1 * (s1 * 0.5) + d2 * (s2 * 0.5) + n1 * 0.02 + n2 * 0.02 + Vector3.UP * (y + h * 0.5)
			var size := Vector3.ZERO
			size.x = absf(d1.x) * s1 + absf(d2.x) * s2 + 0.04
			size.z = absf(d1.z) * s1 + absf(d2.z) * s2 + 0.04
			size.y = h - 0.03
			FoundryDressing.uv_box(st, centre, size, 1.0)
			y += h
			i += 1


## Monsoon: rain puddles on the open streets. Near-mirror water (sky and sun glints), alpha-blended
## shapes from tools/art/make_kitbash_decals.py.
static func _puddles(b: Dictionary, cells: Array) -> void:
	var pb := FoundryDetail._b(b, "kbpud|kbpud")
	for c in cells:
		var p: Vector3 = c[0]
		var area: String = c[1]
		if FoundryMap.ROOFED.has(area):
			continue
		var h := FoundryDressing._hash01(p, Vector3.UP, 50)
		if h > 0.16:
			continue
		var s := 0.7 + FoundryDressing._hash01(p, Vector3.UP, 51) * 1.1
		var cell := int(FoundryDressing._hash01(p, Vector3.UP, 52) * 4.0) % 4
		var rot := FoundryDressing._hash01(p, Vector3.UP, 53) * TAU
		var ax := Vector3(cos(rot), 0, sin(rot)) * s
		var az := Vector3(-sin(rot), 0, cos(rot)) * s * 0.7
		var centre := p + Vector3((FoundryDressing._hash01(p, Vector3.UP, 54) - 0.5) * 0.8, 0.014, 0)
		var cx := cell % 2
		var cy := cell / 2
		var u0 := cx * 0.5 + 0.004
		var u1 := cx * 0.5 + 0.496
		var v0 := cy * 0.5 + 0.004
		var v1 := cy * 0.5 + 0.496
		FoundryDressing.quad(pb, [centre - ax - az, centre + ax - az, centre + ax + az, centre - ax + az],
			[Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)], Vector3.UP)


static var _pud_mat: ShaderMaterial

static func _puddle_mat() -> ShaderMaterial:
	if _pud_mat == null:
		_pud_mat = ShaderMaterial.new()
		_pud_mat.shader = load("res://shaders/puddle.gdshader")
		_pud_mat.set_shader_parameter("mask_tex", load("res://assets/textures/decals/puddles.png"))
	var bd: Rect2 = FoundryMap.BOUNDS
	_pud_mat.set_shader_parameter("plan_tex", ImageTexture.create_from_image(floor_plan()))
	_pud_mat.set_shader_parameter("plan_box", Vector4(bd.position.x, bd.position.y, bd.size.x, bd.size.y))
	return _pud_mat


## Top-down plan of the current map for the puddle reflections, 0.5 m per pixel:
## white = open street, grey = under a roof, black = wall.
static func floor_plan() -> Image:
	var bd: Rect2 = FoundryMap.BOUNDS
	var img := Image.create(int(bd.size.x * 2), int(bd.size.y * 2), false, Image.FORMAT_L8)
	for roofed in [true, false]:          # open areas last: where they overlap a roofed one, there is sky
		for area in FoundryMap.AREAS:
			if FoundryMap.ROOFED.has(area) != roofed:
				continue
			var r: Array = FoundryMap.AREAS[area]
			var at := Vector2i(roundi((r[0] - bd.position.x) * 2), roundi((r[2] - bd.position.y) * 2))
			img.fill_rect(Rect2i(at, Vector2i(roundi((r[1] - r[0]) * 2), roundi((r[3] - r[2]) * 2))),
				Color(0.5, 0.5, 0.5) if roofed else Color.WHITE)
	return img


static func _commit(b: Dictionary, parent: Node3D) -> void:
	for key in b:
		var batch: FoundryDressing.Batch = b[key]
		if batch.count == 0:
			continue
		var k := str(key)
		var id := k.split("|")[1]
		var mi := MeshInstance3D.new()
		mi.name = "kitbash__" + k.replace("|", "__")
		# Tangents for everything, decals included: the static batcher merges alpha-scissor meshes and a
		# missing tangent there turned the ivy black.
		batch.st.generate_tangents()
		mi.mesh = batch.st.commit()
		if id == "kbdec":
			mi.material_override = _decal_mat()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif id == "kbpud":
			mi.material_override = _puddle_mat()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var custom := FoundryDetail._mat(id)
			mi.material_override = custom if custom != null else FoundryDressing.material(id)
			if k.begins_with("kbpipe") or k.begins_with("kbclut") or k.begins_with("kbpot"):
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # thin: their shadows are noise
		parent.add_child(mi)


static func _decal_mat() -> StandardMaterial3D:
	if _dec_mat == null:
		_dec_mat = StandardMaterial3D.new()
		_dec_mat.albedo_texture = load(DEC)
		# Alpha-blended like the other wall decals (alpha-scissor leaves came out black once merged into
		# the static batches on the Mobile renderer).
		_dec_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_dec_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_dec_mat.roughness = 0.9
		_dec_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_dec_mat.texture_repeat = false
	return _dec_mat
