class_name FoundryCover
extends RefCounted
## Turns the plain cover boxes into things: crate stacks, stone blocks with corner posts, market counters with
## draped cloth and fruit, a shrine, shipping containers. The collision box is untouched, and everything solid
## stays within ~8 cm of it, so what you see is still what stops a bullet. All pieces go into FoundryDetail's
## shared batches (one mesh per material).

const CLOTH := [[Color(0.72, 0.2, 0.16), Color(0.93, 0.87, 0.74)], [Color(0.12, 0.42, 0.45), Color(0.93, 0.87, 0.74)],
	[Color(0.85, 0.58, 0.16), Color(0.55, 0.16, 0.2)]]
const FRUIT := [Color(0.86, 0.36, 0.08), Color(0.75, 0.12, 0.1), Color(0.55, 0.62, 0.14), Color(0.9, 0.7, 0.16)]
const PANEL_PAINT := [Color(0.16, 0.36, 0.42), Color(0.62, 0.27, 0.13), Color(0.3, 0.38, 0.24)]


## Solid props and what they're made of, for bullet impacts: [AABB, "metal" | "wood"]. Anything else is stone.
static var _solids: Array = []


static func clear_solids() -> void:
	_solids.clear()


static func add_solid(centre: Vector3, size: Vector3, surface: String) -> void:
	_solids.append([AABB(centre - size * 0.5, size).grow(0.06), surface])


static func surface_at(pos: Vector3) -> String:
	for s in _solids:
		if (s[0] as AABB).has_point(pos):
			return s[1]
	return "stone"


## Called by FoundryMap for every cover box.
static func register(c: Array) -> void:
	var surface: String = {"crates": "wood", "desk": "wood", "stall": "wood", "shrine": "wood", "container": "metal"}.get(kind(c), "")
	if surface != "":
		add_solid(Vector3(c[0], float(c[3]) * 0.5, c[1]), Vector3(c[2], c[3], c[4]), surface)


## Which prop a cover box becomes.
static func kind(c: Array) -> String:
	var tex := FoundryDressing.cover_texture(c)
	var area := FoundryDressing.area_of(float(c[0]), float(c[1]))
	match tex:
		"wood_planks":
			return "crates"
		"stone_blocks":
			return "stone"
		"rusty_metal_sheet":
			return "container"
		"dark_wood":
			if area == "courtyard":
				return "desk"
			return "shrine" if float(c[3]) >= 3.0 else "stall"
	return ""


## The dressing's own box is pulled in a little where this pass adds a frame flush with the collision box.
static func inset(c: Array) -> float:
	if Settings.quality < 1:
		return 0.0
	return {"crates": 0.09, "stone": 0.1, "container": 0.12, "desk": 0.06, "stall": 0.04, "shrine": 0.24}.get(kind(c), 0.0)


static func build(b: Dictionary, c: Array, index: int) -> void:
	var pos := Vector3(c[0], 0, c[1])
	var sz := Vector3(c[2], c[3], c[4])
	match kind(c):
		"crates": _crates(b, pos, sz, index)
		"stone": _stone(b, pos, sz, index)
		"container": _container(b, pos, sz, index)
		"desk": _desk(b, pos, sz)
		"stall": _stall(b, pos, sz, index)
		"shrine": _shrine(b, pos, sz)


## The teleport ledges: weathered shipping containers in the site's colour.
static func build_perch(b: Dictionary, xz: Array, size: Vector3, index: int) -> void:
	_container(b, Vector3(xz[0], 0, xz[1]), size, index)


## The Training range's crates ([centre, size]) and teleport ledges ([x, z]), merged under `parent`.
static func build_range(parent: Node3D, crates: Array, ledges: Array, ledge_size: Vector3) -> void:
	var b := {}
	for i in crates.size():
		var s: Vector3 = crates[i][1]
		var base: Vector3 = crates[i][0] - Vector3.UP * s.y * 0.5
		_crates(b, base, s, i)
	for i in ledges.size():
		build_perch(b, ledges[i], ledge_size, i)
	FoundryDetail._commit(b, parent)


static func _tex(b: Dictionary, id: String, tint := Color.WHITE) -> FoundryDressing.Batch:
	var bt := FoundryDetail._b(b, "cover3|" + id)
	bt.st.set_color(tint)
	return bt


static func _paint(b: Dictionary, col: Color) -> FoundryDressing.Batch:
	var bt := FoundryDetail._b(b, "cvr|_paint")
	FoundryDetail._color(bt, col.srgb_to_linear())      # vertex colours are read as linear
	return bt


static func _bx(bt: FoundryDressing.Batch, at: Vector3, s: Vector3, tile := 1.6) -> void:
	FoundryDressing.uv_box(bt, at, s, tile)


## [normal, left, half width, face centre at floor level] of the four sides.
static func _sides(pos: Vector3, sz: Vector3) -> Array:
	var out := []
	for n in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var x := absf(n.x) > 0.5
		out.append([n, (n as Vector3).cross(Vector3.UP), (sz.z if x else sz.x) * 0.5, pos + n * ((sz.x if x else sz.z) * 0.5)])
	return out


## A plank lying on a face from p0 to p1, `d` thick.
static func _strip(bt: FoundryDressing.Batch, p0: Vector3, p1: Vector3, w: float, n: Vector3, d: float) -> void:
	var dir := (p1 - p0).normalized()
	var s := dir.cross(n) * w * 0.5
	var o := n * d
	var l := p0.distance_to(p1)
	FoundryDressing.quad(bt, [p0 - s + o, p1 - s + o, p1 + s + o, p0 + s + o],
		[Vector2(0, 0), Vector2(l / 1.6, 0), Vector2(l / 1.6, w / 1.6), Vector2(0, w / 1.6)], n)
	for sg in [-1.0, 1.0]:
		var e := s * float(sg)
		FoundryDressing.quad(bt, [p0 + e, p1 + e, p1 + e + o, p0 + e + o],
			[Vector2(0, 0), Vector2(l / 1.6, 0), Vector2(l / 1.6, d / 1.6), Vector2(0, d / 1.6)], (e as Vector3).normalized())


# ------------------------------------------------------------------ crates

## Splits the box into crates of about 1.1 m, each with its own frame, brace and wood tone.
static func _crates(b: Dictionary, pos: Vector3, sz: Vector3, index: int) -> void:
	var nx := maxi(1, roundi(sz.x / 1.25))
	var ny := maxi(1, roundi(sz.y / 1.15))
	var nz := maxi(1, roundi(sz.z / 1.25))
	var cs := Vector3(sz.x / nx, sz.y / ny, sz.z / nz)
	for iy in ny:
		for ix in nx:
			for iz in nz:
				if ix > 0 and ix < nx - 1 and iz > 0 and iz < nz - 1:
					continue
				var h := FoundryDressing._hash01(Vector3(ix, iy, iz) + pos, Vector3.UP, 70 + index)
				var ctr := pos + Vector3((ix + 0.5) * cs.x - sz.x * 0.5, iy * cs.y, (iz + 0.5) * cs.z - sz.z * 0.5)
				_crate(b, ctr, cs - Vector3(0.025, 0.012, 0.025), h)


static func _crate(b: Dictionary, base: Vector3, s: Vector3, h: float) -> void:
	var tone := Color(1.0, 0.93, 0.84).lerp(Color(0.66, 0.54, 0.44), h)
	_bx(_tex(b, "wood_planks", tone), base + Vector3.UP * s.y * 0.5, s - Vector3(0.09, 0.02, 0.09), 1.1 + h * 0.4)
	var fr := _tex(b, "wood_planks", tone * Color(0.72, 0.66, 0.6))
	var w := 0.11
	for f in _sides(base, s):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var hw: float = f[2]
		var at: Vector3 = f[3] - n * 0.045
		for sg in [-1.0, 1.0]:
			_strip(fr, at + l * (hw - w * 0.5) * sg, at + l * (hw - w * 0.5) * sg + Vector3.UP * s.y, w, n, 0.045)
		for y in [w * 0.5, s.y - w * 0.5]:
			_strip(fr, at + l * -(hw - w) + Vector3.UP * y, at + l * (hw - w) + Vector3.UP * y, w, n, 0.045)
		if h > 0.35:
			var dr := 1.0 if h > 0.68 else -1.0
			_strip(fr, at + l * -(hw - w) * dr + Vector3.UP * w, at + l * (hw - w) * dr + Vector3.UP * (s.y - w), w * 0.9, n, 0.03)
	# Steel corner brackets and a lid rim.
	var st := _paint(b, Color(0.3, 0.31, 0.33))
	for sx in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			for y in [0.07, s.y - 0.07]:
				_bx(st, base + Vector3(sx * (s.x * 0.5 - 0.055), y, sz2 * (s.z * 0.5 - 0.055)), Vector3(0.13, 0.13, 0.13))


# ------------------------------------------------------------------ stone

static func _stone(b: Dictionary, pos: Vector3, sz: Vector3, index: int) -> void:
	var pale := _tex(b, "stone_blocks", Color(1.12, 1.08, 1.0))
	FoundryDetail._box_full(pale, pos + Vector3.UP * (sz.y + 0.02), Vector3(sz.x + 0.14, 0.07, sz.z + 0.14), 1.6)
	_bx(pale, pos + Vector3.UP * (sz.y - 0.06), Vector3(sz.x + 0.06, 0.1, sz.z + 0.06))
	_bx(pale, pos + Vector3.UP * 0.12, Vector3(sz.x + 0.1, 0.24, sz.z + 0.1))
	var pw := minf(0.26, minf(sz.x, sz.z) * 0.22)
	for sx in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			_bx(pale, pos + Vector3(sx * (sz.x * 0.5 - pw * 0.5 + 0.02), sz.y * 0.5, sz2 * (sz.z * 0.5 - pw * 0.5 + 0.02)), Vector3(pw, sz.y - 0.1, pw))
	# A glazed tile band round the middle, or a carved panel on the small ones.
	var tile := _paint(b, [Color(0.13, 0.38, 0.45), Color(0.66, 0.3, 0.16), Color(0.75, 0.6, 0.3)][index % 3])
	for f in _sides(pos, sz):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var hw: float = f[2] - pw - 0.05
		var at: Vector3 = f[3] - n * 0.05
		if hw < 0.15:
			continue
		var y := sz.y * 0.66
		var cnt := maxi(1, int(hw * 2.0 / 0.24))
		var step := hw * 2.0 / cnt
		for k in cnt:
			var p := at + l * (-hw + step * (k + 0.5)) + Vector3.UP * y
			var r := step * 0.42
			FoundryDressing.quad(tile, [p - l * r + n * 0.012, p + Vector3.UP * r + n * 0.012, p + l * r + n * 0.012, p - Vector3.UP * r + n * 0.012],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n)
		for dy in [-0.17, 0.17]:
			_strip(pale, at + l * -hw + Vector3.UP * (y + dy), at + l * hw + Vector3.UP * (y + dy), 0.05, n, 0.03)


# ------------------------------------------------------------------ container

static func _container(b: Dictionary, pos: Vector3, sz: Vector3, index: int) -> void:
	var col: Color = PANEL_PAINT[index % PANEL_PAINT.size()]
	var rib := _paint(b, col)
	var frame := _tex(b, "rusty_metal_sheet")
	for sx in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			_bx(frame, pos + Vector3(sx * (sz.x * 0.5 - 0.05), sz.y * 0.5, sz2 * (sz.z * 0.5 - 0.05)), Vector3(0.14, sz.y, 0.14))
	var long_x := sz.x >= sz.z
	for f in _sides(pos, sz):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var hw: float = f[2]
		var at: Vector3 = f[3] - n * 0.06
		for y in [0.07, sz.y - 0.06]:
			_strip(frame, at + l * -hw + Vector3.UP * y, at + l * hw + Vector3.UP * y, 0.13, n, 0.08)
		var door := (absf(n.x) > 0.5) == long_x
		if door:
			# Two leaves, lock bars, handles and a hazard strip.
			for sg in [-1.0, 1.0]:
				var a: Vector3 = at + l * hw * 0.48 * sg
				_paint(b, col)
				_strip(rib, a + Vector3.UP * 0.16, a + Vector3.UP * (sz.y - 0.15), hw * 0.82, n, 0.03)
				var bar := _paint(b, Color(0.62, 0.63, 0.62))
				_strip(bar, at + l * 0.16 * sg + Vector3.UP * 0.14, at + l * 0.16 * sg + Vector3.UP * (sz.y - 0.13), 0.045, n, 0.075)
				_strip(bar, at + l * 0.16 * sg + Vector3.UP * sz.y * 0.48, at + l * 0.34 * sg + Vector3.UP * sz.y * 0.48, 0.05, n, 0.085)
			var k := 0
			var x := -hw + 0.12
			while x < hw - 0.2:
				var hz := _paint(b, Color(0.9, 0.68, 0.12) if k % 2 == 0 else Color(0.09, 0.09, 0.1))
				var p := at + n * 0.036 + l * x + Vector3.UP * (sz.y - 0.3)
				FoundryDressing.quad(hz, [p, p + l * 0.12, p + l * 0.18 + Vector3.UP * 0.11, p + l * 0.06 + Vector3.UP * 0.11],
					[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n)
				x += 0.12
				k += 1
		else:
			_paint(b, col)
			var cnt := maxi(3, int(hw * 2.0 / 0.2))
			var step := (hw * 2.0 - 0.2) / cnt
			for k in cnt:
				var q := at + l * (-hw + 0.1 + step * (k + 0.5))
				_strip(rib, q + Vector3.UP * 0.13, q + Vector3.UP * (sz.y - 0.12), step * 0.55, n, 0.05)
	_paint(b, col.darkened(0.2))
	_bx(rib, pos + Vector3.UP * (sz.y - 0.01), Vector3(sz.x - 0.12, 0.03, sz.z - 0.12))


# ------------------------------------------------------------------ desk, stall, shrine

static func _desk(b: Dictionary, pos: Vector3, sz: Vector3) -> void:
	var wood := _tex(b, "dark_wood", Color(0.86, 0.8, 0.76))
	_bx(wood, pos + Vector3.UP * (sz.y - 0.04), Vector3(sz.x + 0.1, 0.08, sz.z + 0.1))
	_bx(wood, pos + Vector3.UP * 0.08, Vector3(sz.x + 0.06, 0.16, sz.z + 0.06))
	for f in _sides(pos, sz):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var hw: float = f[2]
		var at: Vector3 = f[3] - n * 0.03
		for k in [-1.0, 0.0, 1.0]:
			_strip(wood, at + l * (hw - 0.05) * k + Vector3.UP * 0.16, at + l * (hw - 0.05) * k + Vector3.UP * (sz.y - 0.08), 0.1, n, 0.045)
		for sg in [-1.0, 1.0]:
			for y in [0.26, 0.62]:      # drawer fronts with brass knobs
				var p: Vector3 = at + l * hw * 0.48 * sg + Vector3.UP * (sz.y * y + 0.1)
				_strip(wood, p - l * hw * 0.36, p + l * hw * 0.36, sz.y * 0.28, n, 0.025)
				_bx(_paint(b, Color(0.8, 0.6, 0.25)), p + n * 0.04, Vector3(0.05, 0.05, 0.05))


static func _stall(b: Dictionary, pos: Vector3, sz: Vector3, index: int) -> void:
	var wood := _tex(b, "dark_wood", Color(0.95, 0.88, 0.8))
	for sx in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			_bx(wood, pos + Vector3(sx * (sz.x * 0.5 - 0.04), sz.y * 0.5, sz2 * (sz.z * 0.5 - 0.04)), Vector3(0.1, sz.y, 0.1))
	_bx(wood, pos + Vector3.UP * (sz.y - 0.02), Vector3(sz.x + 0.1, 0.06, sz.z + 0.1))
	_bx(wood, pos + Vector3.UP * 0.1, Vector3(sz.x + 0.04, 0.1, sz.z + 0.04))
	# Striped cloth hanging from the counter, with a scalloped hem.
	var pair: Array = CLOTH[index % CLOTH.size()]
	var drop := minf(0.55, sz.y * 0.42)
	for f in _sides(pos, sz):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var hw: float = f[2] + 0.02
		var cnt := maxi(3, int(hw * 2.0 / 0.26))
		var step := hw * 2.0 / cnt
		for k in cnt:
			var cl := _paint(b, pair[k % 2])
			var a: Vector3 = f[3] + n * 0.056 + l * (-hw + step * k) + Vector3.UP * (sz.y - 0.04)
			var d := a + l * step
			var bulge := n * 0.025
			var a2 := a - Vector3.UP * drop + bulge
			var d2 := d - Vector3.UP * drop + bulge
			FoundryDressing.quad(cl, [a, d, d2, a2], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n)
			FoundryDetail._tri(cl, a2, d2, (a2 + d2) * 0.5 - Vector3.UP * 0.1, pair[k % 2])
	if sz.y >= 1.7:
		return
	# Shallow fruit trays on the counter.
	var along := Vector3.RIGHT if sz.x >= sz.z else Vector3.BACK
	var span := maxf(sz.x, sz.z)
	for sg in ([-1.0, 1.0] if span > 1.7 else [1.0]):
		var t: Vector3 = pos + along * span * 0.27 * sg + Vector3.UP * sz.y
		_bx(wood, t + Vector3.UP * 0.05, Vector3(0.56, 0.08, 0.42))
		var col: Color = FRUIT[(index + int(sg)) % FRUIT.size()]
		for k in 9:
			var at: Vector3 = t + Vector3((k % 3 - 1) * 0.16, 0.14, (k / 3 - 1) * 0.12)
			FoundryDressing._ico(FoundryDetail._b(b, "foliage|_foliage"), at, 0.075, col.lightened(0.05 * (k % 3)))


static func _shrine(b: Dictionary, pos: Vector3, sz: Vector3) -> void:
	var stone := _tex(b, "stone_blocks", Color(1.12, 1.08, 1.0))
	var wood := _tex(b, "dark_wood")
	var gold := _paint(b, Color(0.8, 0.58, 0.22))
	FoundryDetail._box_full(stone, pos + Vector3.UP * 0.2, Vector3(sz.x + 0.12, 0.4, sz.z + 0.12), 1.6)
	FoundryDetail._box_full(stone, pos + Vector3.UP * (sz.y - 0.12), Vector3(sz.x + 0.14, 0.24, sz.z + 0.14), 1.6)
	for sx in [-1.0, 1.0]:
		for sz2 in [-1.0, 1.0]:
			_bx(stone, pos + Vector3(sx * (sz.x * 0.5 - 0.2), sz.y * 0.5, sz2 * (sz.z * 0.5 - 0.2)), Vector3(0.46, sz.y, 0.46))
	for f in _sides(pos, sz):
		var n: Vector3 = f[0]
		var l: Vector3 = f[1]
		var at: Vector3 = f[3] - n * 0.12
		var up := Vector3.UP
		# Three tall panels; the middle one is an arched niche with a lamp and a gilded frame.
		for k in [-1.0, 1.0]:
			var p: Vector3 = at + l * 1.12 * k
			_strip(wood, p + up * 0.5, p + up * (sz.y - 0.4), 0.72, n, 0.04)
			gold = _paint(b, Color(0.8, 0.58, 0.22))
			_strip(gold, p + l * 0.28 + up * 0.62, p + l * 0.28 + up * (sz.y - 0.52), 0.03, n, 0.055)
			_strip(gold, p - l * 0.28 + up * 0.62, p - l * 0.28 + up * (sz.y - 0.52), 0.03, n, 0.055)
		var dark := _paint(b, Color(0.12, 0.2, 0.24))
		_strip(dark, at + up * 0.75, at + up * 2.2, 1.0, n, 0.012)
		var prev := at + l * 0.55 + up * 2.0
		for i in range(1, 9):
			var a := PI * i / 8.0
			var cur := at + l * 0.55 * cos(a) + up * (2.0 + 0.55 * sin(a))
			FoundryDetail._tri(dark, at + up * 2.0 + n * 0.013, prev + n * 0.013, cur + n * 0.013, Color(0.12, 0.2, 0.24))
			gold = _paint(b, Color(0.8, 0.58, 0.22))
			_strip(gold, prev, cur, 0.08, n, 0.08)
			prev = cur
		for k in [-1.0, 1.0]:
			_strip(gold, at + l * 0.55 * k + up * 0.72, at + l * 0.55 * k + up * 2.0, 0.08, n, 0.08)
		_bx(stone, at + n * 0.08 + up * 0.72, FoundryDressing._sz(n, 1.3, 0.1, 0.18))
		_bx(FoundryDetail._b(b, "lantern|_lantern"), at + n * 0.05 + up * 1.02, Vector3(0.16, 0.34, 0.16))
	# Low tiled roof.
	var roof := _tex(b, "roof_tiles")
	var y := sz.y
	var hx := sz.x * 0.5 + 0.1
	var hz := sz.z * 0.5 + 0.1
	var top := pos + Vector3.UP * (y + 1.35)
	for f in [[Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz)], [Vector3(hx, 0, -hz), Vector3(hx, 0, hz)],
			[Vector3(hx, 0, hz), Vector3(-hx, 0, hz)], [Vector3(-hx, 0, hz), Vector3(-hx, 0, -hz)]]:
		var a: Vector3 = pos + f[0] + Vector3.UP * y
		var c: Vector3 = pos + f[1] + Vector3.UP * y
		var m := (f[0] + f[1]) as Vector3
		var n := (m.normalized() * 1.35 + Vector3.UP * hx).normalized()
		var w := a.distance_to(c)
		FoundryDressing.quad(roof, [a, c, top, top], [Vector2(0, 1), Vector2(w / 2.4, 1), Vector2(w / 4.8, 0), Vector2(w / 4.8, 0)], n)
	_bx(_paint(b, Color(0.8, 0.58, 0.22)), top, Vector3(0.2, 0.5, 0.2))
