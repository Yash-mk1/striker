class_name FoundryKit
extends RefCounted
## Architecture kit (graphics loop 9): modelled windows, doors, balconies, roof tiles, lanterns, awnings, street
## props and the big stone arches over every doorway between areas. Each piece is built once from sweeps, lathes and
## bevelled blocks, then copied into merged batches, one set per 25 m cell of the map: "kitn..." is the full piece for
## cells near the camera, "kitl..." the light one (about a tenth of the triangles) for all others; they swap by distance.
## "kito..." only casts the shadow, with the light shape. "kits..." (the big arches) and "kitw..." (lamp glass) are always there.
## Without the light pieces this kit doubled the triangles of the whole map and cost phones a third of their frame rate.
## Visual only: no collision, like the flat pieces it replaces.
## Medium (lighter versions) and up; Low keeps the flat atlas windows and plain boxes.
##
## Piece space: origin on the wall surface, x = right along the wall, y = up, z = out of the wall.

const STONE := "stone_blocks"
const WOOD := "dark_wood"
const PAINT := "_paint"
const ROOF := "roof_tiles"
const GLASS := "_window"
const GLOW := "_lantern"
const CLAY := "terracotta_tiles"
const PLANK := "wood_planks"
const IRON := Color(0.035, 0.036, 0.042)
const FRAMES := [Color(0.82, 0.77, 0.66), Color(0.1, 0.22, 0.2), Color(0.3, 0.13, 0.07)]     # window timber
const SHUTTERS := [Color(0.035, 0.2, 0.21), Color(0.16, 0.22, 0.12), Color(0.36, 0.09, 0.05), Color(0.07, 0.13, 0.27),
	Color(0.42, 0.3, 0.14), Color(0.5, 0.45, 0.36)]
const LEAF := [Color(0.05, 0.16, 0.035), Color(0.08, 0.22, 0.05), Color(0.035, 0.12, 0.04)]
const BLOOM := [Color(0.75, 0.05, 0.1), Color(0.85, 0.3, 0.02), Color(0.7, 0.08, 0.4), Color(0.9, 0.75, 0.6)]
const FRUIT := [Color(0.8, 0.2, 0.02), Color(0.55, 0.03, 0.03), Color(0.75, 0.55, 0.04), Color(0.16, 0.35, 0.05)]

static var _pieces := {}     # name -> [[material id, ArrayMesh], ...]


static var _lamps: Array[Vector3] = []     # lanterns hung on the map being built
static var _batches := {}                  # everything placed on the map being built, merged by commit()


static func on() -> bool:
	return Settings.quality >= 1


# ------------------------------------------------------------------ placing

## Copies piece `name` into the batches at `at`, facing `n`.
static func put(name: String, at: Vector3, n: Vector3, shadow := false, size := Vector3.ONE) -> void:
	put_xf(name, Transform3D(Basis(Vector3.UP.cross(n) * size.x, Vector3.UP * size.y, n * size.z), at), shadow)


## Wall lantern, unless another one hangs within 1.7 m.
static func lantern(at: Vector3, n: Vector3) -> void:
	for q in _lamps:
		if q.distance_to(at) < 1.7:
			return
	_lamps.append(at)
	put("lantern", at, n)


const CELL := 25.0
## Metres from the camera to a cell's middle where the full pieces give way to the light ones, per quality.
const SWAP := [0.0, 25.0, 32.0, 48.0]


static func put_xf(name: String, xf: Transform3D, shadow := false) -> void:
	var c := FoundryMap.BOUNDS.get_center()
	var quarter := "%d%d" % [int(xf.origin.x > c.x), int(xf.origin.z > c.y)]
	if name.begins_with("arch"):
		_add("kits" + quarter, piece(name), xf)
		return
	if not name.begins_with("slab"):
		var cell := "%d%d" % [int((xf.origin.x - FoundryMap.BOUNDS.position.x) / CELL), int((xf.origin.z - FoundryMap.BOUNDS.position.y) / CELL)]
		for part in piece(name):
			# The burning glass of the lanterns shines from any distance.
			_add(("kitw" + quarter) if part[0] == GLOW else ("kitn" + cell), [part], xf)
		_add("kitl" + cell, piece(name + ":lite"), xf)
	if shadow:
		_add("kito" + quarter, piece(name if name.begins_with("slab") else name + ":lite"), xf, true)


## `one`: every material in the same batch (nobody sees the colours of a shadow).
static func _add(group: String, parts: Array, xf: Transform3D, one := false) -> void:
	for s in parts:
		var b := FoundryDressing._batch(_batches, "%s_%s|%s" % [group, PAINT if one else s[0], PAINT if one else s[0]])
		b.st.append_from(s[1], 0, xf)
		b.count += s[2]


static func begin() -> void:
	_lamps.clear()
	_batches.clear()


## Turns everything placed since begin() into meshes under `root`. Returns how many triangles the light set has.
static func commit(root: Node3D) -> int:
	var node := Node3D.new()
	node.name = "Kit"
	root.add_child(node)
	var n := 0
	var swap: float = SWAP[clampi(Settings.quality, 0, 3)]
	for key in _batches:
		var b: FoundryDressing.Batch = _batches[key]
		var id := str(key).get_slice("|", 1)
		var kind := str(key).left(4)
		if not id.begins_with("_"):
			b.st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = str(key).replace("|", "__")
		mi.mesh = b.st.commit()
		mi.material_override = FoundryDressing.material(id)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		match kind:
			"kitw": pass
			"kits": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			"kito": mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_:
				# Same box for both versions and all their materials, so the whole cell swaps in one go.
				var at := Vector3(int(str(key)[4]) * CELL + FoundryMap.BOUNDS.position.x, -0.5, int(str(key)[5]) * CELL + FoundryMap.BOUNDS.position.y)
				mi.custom_aabb = AABB(at, Vector3(CELL, 13.0, CELL)).grow(0.7)
				if kind == "kitn":
					mi.visibility_range_end = swap
					mi.visibility_range_end_margin = 1.0
				else:
					mi.visibility_range_begin = swap
					mi.visibility_range_begin_margin = 1.0
		node.add_child(mi)
		if kind != "kitn":
			n += b.count
	_batches.clear()
	return n


static func piece(name: String) -> Array:
	if not _pieces.has(name):
		var p := Piece.new()
		var a := name.trim_suffix(":lite").split(":")
		var lite := name.ends_with(":lite")
		match a[0] + (":lite" if lite else ""):
			"window:lite": _window_lite(p, float(a[1]), float(a[2]), a[3], int(a[4]), int(a[5]))
			"door:lite": _door_lite(p, int(a[1]))
			"balcony:lite": _balcony_lite(p, int(a[1]))
			"eave:lite": _eave_lite(p, float(a[1]))
			"ac:lite": _ac_lite(p)
			"lantern:lite": _lantern_lite(p)
			"awning:lite": _awning(p, int(a[1]), true)
			"pot:lite": _pot_lite(p, int(a[1]))
			"barrel:lite": _barrel_lite(p)
			"sack:lite": _sacks_lite(p)
			"basket:lite": _basket_lite(p, int(a[1]))
			"crate:lite": _crate_lite(p, int(a[1]))
			"flowers:lite": _box_lite(p, Vector3(0, 0.02, 0.1), float(a[1]), int(a[2]))
			"window": _window(p, float(a[1]), float(a[2]), a[3], int(a[4]), int(a[5]), a[6] == "far")
			"door": _door(p, int(a[1]))
			"balcony": _balcony(p, int(a[1]))
			"eave": _eave(p, float(a[1]), a.size() > 2)
			"slab": _slab(p, float(a[1]))
			"ac": _ac(p)
			"lantern": _lantern(p)
			"awning": _awning(p, int(a[1]))
			"arch": _arch(p, float(a[1]))
			"pot": _pot(p, int(a[1]))
			"barrel": _barrel(p)
			"sack": _sacks(p)
			"basket": _basket(p, int(a[1]))
			"crate": _crate(p, int(a[1]))
			"flowers": _flowers(p, float(a[1]), int(a[2]))
		_pieces[name] = p.finish()
	return _pieces[name]


# ------------------------------------------------------------------ what goes where

## Window with stone surround; replaces the flat atlas window. y0 = sill height above `mid`.
static func window(mid: Vector3, n: Vector3, w: float, y0: float, h: float, far: bool) -> void:
	var k := mid + Vector3(0, y0, 0)
	far = far or Settings.quality < 2           # Medium: the lighter version everywhere
	var r := func(salt: int) -> float: return FoundryDressing._hash01(k, n, salt + int(y0 * 10.0))
	var style := "arch" if r.call(80) < (0.35 if far else 0.62) else "flat"
	var sh := int(r.call(81) * SHUTTERS.size() * 1.9)      # about half have shutters
	put("window:%.2f:%.2f:%s:%d:%d:%s" % [w, h, style, sh if sh < SHUTTERS.size() else -1, int(r.call(82) * 8.0), "far" if far else "near"], k, n)
	if not far and w > 1.0 and r.call(83) < 0.4:
		put("flowers:%.2f:%d" % [w * 0.8, int(r.call(84) * BLOOM.size())], k + n * 0.2, n)


## Big stone arch over every opening between two areas, from 3.3 m up (nothing at player height but slim jambs).
static func arches() -> void:
	for e in FoundryMap.ENTRANCES:
		var n := Vector3(sin(float(e[2])), 0, cos(float(e[2])))
		put("arch:%.1f" % float(e[3]), Vector3(e[0], 0, e[1]), n, true)


# ------------------------------------------------------------------ mesh builder

class Piece:
	var st := {}        # material id -> SurfaceTool
	var tris := {}
	var col := Color.WHITE

	func tool(m: String) -> SurfaceTool:
		if not st.has(m):
			st[m] = SurfaceTool.new()
			st[m].begin(Mesh.PRIMITIVE_TRIANGLES)
			tris[m] = 0
		return st[m]

	func finish() -> Array:
		var out := []
		for m in st:
			out.append([m, (st[m] as SurfaceTool).commit(), int(tris[m])])
		return out

	## One triangle; pts / normals / uvs. Turned so it faces its normals.
	func tri(m: String, p: Array, n: Array, uv: Array, c: Array = []) -> void:
		var s := tool(m)
		var g: Vector3 = ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0])
		if g.length_squared() < 1e-12:
			return
		var ord := [0, 1, 2] if g.dot((n[0] as Vector3) + n[1] + n[2]) < 0.0 else [0, 2, 1]
		for i in ord:
			s.set_normal(n[i])
			s.set_uv(uv[i])
			s.set_color(c[i] if not c.is_empty() else col)
			s.add_vertex(p[i])
		tris[m] += 1

	func quad(m: String, p: Array, n: Array, uv: Array, c: Array = []) -> void:
		for t in [[0, 1, 2], [0, 2, 3]]:
			tri(m, [p[t[0]], p[t[1]], p[t[2]]], [n[t[0]], n[t[1]], n[t[2]]], [uv[t[0]], uv[t[1]], uv[t[2]]],
				[] if c.is_empty() else [c[t[0]], c[t[1]], c[t[2]]])

	## Flat quad with one normal; UVs in metres / tile.
	func flat(m: String, p: Array, n: Vector3, tile := 1.6, c: Array = []) -> void:
		var u: Vector3 = Vector3.UP.cross(n)
		u = Vector3.RIGHT if u.length() < 0.1 else u.normalized()
		var v := n.cross(u)
		var uv := []
		for q in p:
			uv.append(Vector2((q as Vector3).dot(u), -(q as Vector3).dot(v)) / tile)
		quad(m, p, [n, n, n, n], uv, c)

	## Block standing on the wall (no back), front edges chamfered by `bv`.
	func block(m: String, at: Vector3, s: Vector3, bv := 0.02, tile := 1.6, under := true) -> void:
		var h := s * 0.5
		var z0 := at.z - h.z
		var z1 := at.z + h.z
		var x := h.x
		var y := h.y
		var f := [Vector2(-x, -y), Vector2(x, -y), Vector2(x, y), Vector2(-x, y)]
		var c2 := Vector2(at.x, at.y)
		var i3 := []
		var o3 := []
		var b3 := []
		for q in f:
			var inn := c2 + Vector2(q.x - signf(q.x) * bv, q.y - signf(q.y) * bv)
			i3.append(Vector3(inn.x, inn.y, z1))
			o3.append(Vector3(c2.x + q.x, c2.y + q.y, z1 - bv))
			b3.append(Vector3(c2.x + q.x, c2.y + q.y, z0))
		flat(m, i3, Vector3.BACK, tile)
		var nn := [Vector3.DOWN, Vector3.RIGHT, Vector3.UP, Vector3.LEFT]
		for k in 4:
			var j := (k + 1) % 4
			if bv > 0.0:
				flat(m, [i3[k], i3[j], o3[j], o3[k]], (nn[k] + Vector3.BACK).normalized(), tile)
			if k != 0 or under:
				flat(m, [o3[k], o3[j], b3[j], b3[k]], nn[k], tile)

	## Moulding: `prof` (x = away from the opening, y = out of the wall) swept along `path` (piece x, y) with the
	## given outward directions.
	func sweep(m: String, path: Array, out: Array, prof: Array, tile := 1.6, closed := false) -> void:
		var pn := []
		for j in prof.size() - 1:
			var d: Vector2 = prof[j + 1] - prof[j]
			pn.append(Vector2(-d.y, d.x).normalized())
		var u := 0.0
		var cnt := path.size() if closed else path.size() - 1
		for i in cnt:
			var i1 := (i + 1) % path.size()
			var l: float = (path[i1] as Vector2).distance_to(path[i])
			var v := 0.0
			for j in prof.size() - 1:
				var w: float = (prof[j + 1] as Vector2).distance_to(prof[j])
				var p := []
				var n := []
				for q in [[i, j], [i1, j], [i1, j + 1], [i, j + 1]]:
					var o: Vector2 = out[q[0]]
					var e: Vector2 = path[q[0]] + o * prof[q[1]].x
					p.append(Vector3(e.x, e.y, prof[q[1]].y))
					n.append(Vector3(o.x * pn[j].x, o.y * pn[j].x, pn[j].y).normalized())
				quad(m, p, n, [Vector2(u, v) / tile, Vector2(u + l, v) / tile, Vector2(u + l, v + w) / tile, Vector2(u, v + w) / tile])
				v += w
			u += l

	## Turned shape round a vertical axis: prof = [radius, height], smooth.
	func lathe(m: String, prof: Array, at: Vector3, seg := 10, tile := 0.8, squash := Vector3.ONE) -> void:
		for j in prof.size() - 1:
			var a: Vector2 = prof[j]
			var b: Vector2 = prof[j + 1]
			var d := b - a
			var pn := Vector2(d.y, -d.x).normalized()
			for i in seg:
				var t0 := TAU * i / seg
				var t1 := TAU * (i + 1) / seg
				var c0 := Vector3(cos(t0), 0, sin(t0))
				var c1 := Vector3(cos(t1), 0, sin(t1))
				var ds := squash
				var p := [at + (c0 * a.x + Vector3(0, a.y, 0)) * ds, at + (c1 * a.x + Vector3(0, a.y, 0)) * ds,
					at + (c1 * b.x + Vector3(0, b.y, 0)) * ds, at + (c0 * b.x + Vector3(0, b.y, 0)) * ds]
				var n0 := (c0 * pn.x + Vector3(0, pn.y, 0)).normalized()
				var n1 := (c1 * pn.x + Vector3(0, pn.y, 0)).normalized()
				var r := maxf(a.x, b.x)
				quad(m, p, [n0, n1, n1, n0], [Vector2(t0 * r, -a.y) / tile, Vector2(t1 * r, -a.y) / tile, Vector2(t1 * r, -b.y) / tile, Vector2(t0 * r, -b.y) / tile])

	## Round bar through points.
	func tube(m: String, pts: Array, r: float, seg := 4) -> void:
		for i in pts.size() - 1:
			var d: Vector3 = ((pts[i + 1] as Vector3) - pts[i]).normalized()
			var s := d.cross(Vector3.BACK if absf(d.z) < 0.9 else Vector3.RIGHT).normalized()
			var t := d.cross(s)
			for k in seg:
				var a0 := TAU * (k + 0.5) / seg
				var a1 := TAU * (k + 1.5) / seg
				var n0 := s * cos(a0) + t * sin(a0)
				var n1 := s * cos(a1) + t * sin(a1)
				quad(m, [pts[i] + n0 * r, pts[i] + n1 * r, pts[i + 1] + n1 * r, pts[i + 1] + n0 * r], [n0, n1, n1, n0],
					[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


# ------------------------------------------------------------------ shapes

## Outline of an opening `hw` half wide and `h` tall, foot to foot, with the outward direction at each point.
static func _outline(hw: float, h: float, arch: bool, seg: int) -> Array:
	var p := [Vector2(-hw, 0)]
	var o := [Vector2(-1, 0)]
	if arch:
		for i in seg + 1:
			var a := PI - PI * i / seg
			p.append(Vector2(cos(a) * hw, h - hw + sin(a) * hw))
			o.append(Vector2(cos(a), sin(a)))
	else:
		p.append_array([Vector2(-hw, h), Vector2(hw, h)])
		o.append_array([Vector2(-1, 1), Vector2(1, 1)])
	p.append(Vector2(hw, 0))
	o.append(Vector2(1, 0))
	return [p, o]


## Fills an outline at depth z.
static func _fill(p: Piece, m: String, path: Array, z: float, tile: float, uvs: Array = []) -> void:
	for i in range(1, path.size() - 1):
		var pts := []
		var uv := []
		for k in [0, i, i + 1]:
			var q: Vector2 = path[k]
			pts.append(Vector3(q.x, q.y, z))
			uv.append(uvs[k] if not uvs.is_empty() else Vector2(q.x, -q.y) / tile)
		p.tri(m, pts, [Vector3.BACK, Vector3.BACK, Vector3.BACK], uv)


static func _window(p: Piece, w: float, h: float, style: String, shutter: int, rnd: int, far: bool) -> void:
	var hw := w * 0.36
	var arch := style == "arch"
	var ol := _outline(hw, h, arch, 6 if far else 10)
	# Glass: COLOR = random numbers for the room behind it, alpha 0 = "all pane" (shaders/window_glass.gdshader).
	var uv := []
	for q in ol[0]:
		uv.append(Vector2(0.125 + (q as Vector2).x / hw * 0.105, 0.9 - (q as Vector2).y / h * 0.84))
	p.col = Color(fposmod(rnd * 0.377 + 0.11, 1.0), fposmod(rnd * 0.618 + 0.3, 1.0), fposmod(rnd * 0.259 + 0.05, 1.0), 0.0)
	_fill(p, GLASS, ol[0], 0.02, 1.0, uv)
	# Stone surround: a stepped moulding.
	p.col = Color(1.12, 1.07, 0.98)
	var prof := [Vector2(0, 0.02), Vector2(0, 0.13), Vector2(0.05, 0.15), Vector2(0.17, 0.15), Vector2(0.19, 0.0)] if far \
		else [Vector2(0, 0.02), Vector2(0, 0.12), Vector2(0.025, 0.12), Vector2(0.04, 0.155), Vector2(0.12, 0.155), Vector2(0.135, 0.12), Vector2(0.175, 0.12), Vector2(0.19, 0.0)]
	p.sweep(STONE, ol[0], ol[1], prof)
	if arch:
		p.block(STONE, Vector3(0, h + 0.1, 0.1), Vector3(0.17, 0.3, 0.2), 0.025)
	else:      # flat head: a cornice on two brackets
		p.block(STONE, Vector3(0, h + 0.25, 0.13), Vector3(hw * 2.0 + 0.52, 0.09, 0.26), 0.02)
		p.block(STONE, Vector3(0, h + 0.18, 0.1), Vector3(hw * 2.0 + 0.42, 0.06, 0.19), 0.015)
	p.block(STONE, Vector3(0, -0.055, 0.13), Vector3(hw * 2.0 + 0.5, 0.11, 0.26), 0.025)
	if not far:
		for s in [-1.0, 1.0]:
			p.block(STONE, Vector3(s * hw, -0.2, 0.07), Vector3(0.13, 0.2, 0.14), 0.03)
	# Timber frame and glazing bars.
	p.col = FRAMES[rnd % FRAMES.size()]
	p.sweep(PAINT, ol[0], ol[1], [Vector2(-0.055, 0.03), Vector2(-0.055, 0.07), Vector2(0.0, 0.07)])
	p.block(PAINT, Vector3(0, h * 0.5, 0.045), Vector3(0.055, h - 0.04, 0.05), 0.0)
	var bars := [0.33, 0.66] if h > 1.6 else [0.5]
	for y in bars:
		p.block(PAINT, Vector3(0, h * float(y), 0.04), Vector3(hw * 2.0 - 0.06, 0.035, 0.04), 0.0)
	p.block(PAINT, Vector3(0, 0.05, 0.045), Vector3(hw * 2.0 - 0.02, 0.08, 0.05), 0.0)
	# Louvred shutters, folded back against the wall.
	if shutter >= 0:
		p.col = SHUTTERS[shutter]
		var sw := hw * 0.8
		var sh := h - (hw * 0.55 if arch else 0.02)
		for s in [-1.0, 1.0]:
			var cx: float = s * (hw + 0.2 + sw * 0.5)
			p.col = SHUTTERS[shutter]
			for e in [-1.0, 1.0]:
				p.block(PAINT, Vector3(cx + e * (sw * 0.5 - 0.025), sh * 0.5, 0.045), Vector3(0.05, sh, 0.07), 0.0)
			for y in [0.035, sh * 0.5, sh - 0.035]:
				p.block(PAINT, Vector3(cx, y, 0.045), Vector3(sw - 0.1, 0.07, 0.06), 0.0)
			var slats := 5 if far else 12
			var step := (sh - 0.07) / slats
			for k in slats:       # each slat leans out at the foot
				var y0 := 0.035 + step * k
				var x0 := cx - sw * 0.5 + 0.05
				var x1 := cx + sw * 0.5 - 0.05
				var c := SHUTTERS[shutter] as Color
				var sn := Vector3(0, 0.45, 0.9).normalized()
				p.quad(PAINT, [Vector3(x0, y0, 0.07), Vector3(x1, y0, 0.07), Vector3(x1, y0 + step, 0.025), Vector3(x0, y0 + step, 0.025)],
					[sn, sn, sn, sn], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [c, c, c * 0.35, c * 0.35])
			if not far:
				p.col = IRON
				for y in [sh * 0.18, sh * 0.82]:
					p.block(PAINT, Vector3(s * (hw + 0.24), y, 0.09), Vector3(0.16, 0.035, 0.02), 0.0)


## Arched double door, 2.63 m tall: separate voussoirs and jamb stones, planked leaves with iron straps.
static func _door(p: Piece, v: int) -> void:
	var r := 0.68
	var spring := 1.95
	var ol := _outline(r, spring + r, true, 14)
	var tones := [Color(1.12, 1.06, 0.96), Color(0.98, 0.93, 0.86), Color(1.06, 0.98, 0.88)]
	var seg := 11
	for k in seg:                               # voussoirs
		var a0 := PI * k / seg + 0.012
		var a1 := PI * (k + 1) / seg - 0.012
		var key := k == seg / 2
		var ro := r + (0.4 if key else (0.29 if k % 2 == 0 else 0.25))
		var z := 0.21 if key else 0.16
		p.col = tones[(k * 2 + v) % 3]
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var pt := func(d: Vector2, rad: float, zz: float) -> Vector3: return Vector3(d.x * rad, spring + d.y * rad, zz)
		var bv := 0.018
		var ea := (a1 - a0) * 0.5
		var am := (a0 + a1) * 0.5
		var i0 := Vector2(cos(am - ea * 0.86), sin(am - ea * 0.86))
		var i1 := Vector2(cos(am + ea * 0.86), sin(am + ea * 0.86))
		p.flat(STONE, [pt.call(i0, r + bv, z), pt.call(i0, ro - bv, z), pt.call(i1, ro - bv, z), pt.call(i1, r + bv, z)], Vector3.BACK)
		var mo := Vector3(cos(am), sin(am), 0)
		var sd := Vector3(sin(am), -cos(am), 0)
		p.flat(STONE, [pt.call(i0, r + bv, z), pt.call(i1, r + bv, z), pt.call(d1, r, z - bv), pt.call(d0, r, z - bv)], (Vector3.BACK - mo).normalized())
		p.flat(STONE, [pt.call(i0, ro - bv, z), pt.call(i1, ro - bv, z), pt.call(d1, ro, z - bv), pt.call(d0, ro, z - bv)], (Vector3.BACK + mo).normalized())
		p.flat(STONE, [pt.call(i0, r + bv, z), pt.call(i0, ro - bv, z), pt.call(d0, ro, z - bv), pt.call(d0, r, z - bv)], (Vector3.BACK + sd).normalized())
		p.flat(STONE, [pt.call(i1, r + bv, z), pt.call(i1, ro - bv, z), pt.call(d1, ro, z - bv), pt.call(d1, r, z - bv)], (Vector3.BACK - sd).normalized())
		p.flat(STONE, [pt.call(d0, r, z - bv), pt.call(d1, r, z - bv), pt.call(d1, r, 0.0), pt.call(d0, r, 0.0)], -mo)
		p.flat(STONE, [pt.call(d0, ro, z - bv), pt.call(d1, ro, z - bv), pt.call(d1, ro, 0.0), pt.call(d0, ro, 0.0)], mo)
	for s in [-1.0, 1.0]:                       # jamb stones, long and short
		for k in 5:
			var sw := 0.31 if k % 2 == 0 else 0.23
			p.col = tones[(k + v + int(s)) % 3]
			var hh := spring / 5.0
			p.block(STONE, Vector3(s * (r + sw * 0.5), hh * (k + 0.5), 0.08), Vector3(sw, hh - 0.018, 0.16), 0.018)
	# Impost blocks where the arch starts, and two steps.
	p.col = tones[0]
	for s in [-1.0, 1.0]:
		p.block(STONE, Vector3(s * (r + 0.16), spring, 0.1), Vector3(0.38, 0.1, 0.2), 0.02)
	p.block(STONE, Vector3(0, 0.05, 0.24), Vector3(1.9, 0.1, 0.48), 0.025)
	p.block(STONE, Vector3(0, 0.12, 0.12), Vector3(1.36, 0.08, 0.24), 0.02)
	# Leaves.
	var base: Color = [Color(0.86, 0.95, 0.9), Color(0.62, 0.68, 0.66), Color(0.95, 1.25, 1.3)][v % 3]
	p.col = base * 0.3
	_fill(p, WOOD, ol[0], 0.012, 1.0)
	var planks := 8
	for k in planks:
		var x0 := -r + 2.0 * r * k / planks + 0.008
		var x1 := -r + 2.0 * r * (k + 1) / planks - 0.008
		var top := func(x: float) -> float: return spring + sqrt(maxf(r * r - x * x, 0.0)) - 0.01
		var y0: float = top.call(x0)
		var y1: float = top.call(x1)
		p.col = base * (0.82 + 0.18 * float((k * 5 + v) % 4) / 3.0)
		p.quad(WOOD, [Vector3(x0, 0.12, 0.05), Vector3(x1, 0.12, 0.05), Vector3(x1, y1, 0.05), Vector3(x0, y0, 0.05)],
			[Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK],
			[Vector2(1.5, x0 * 1.1), Vector2(1.5, x1 * 1.1), Vector2(1.5 - y1 / 1.6, x1 * 1.1), Vector2(1.5 - y0 / 1.6, x0 * 1.1)])
		p.flat(WOOD, [Vector3(x0, 0.12, 0.05), Vector3(x0, y0, 0.05), Vector3(x0, y0, 0.012), Vector3(x0, 0.12, 0.012)], Vector3.LEFT)
		p.flat(WOOD, [Vector3(x1, 0.12, 0.05), Vector3(x1, y1, 0.05), Vector3(x1, y1, 0.012), Vector3(x1, 0.12, 0.012)], Vector3.RIGHT)
	p.col = base * 0.8
	p.block(WOOD, Vector3(0, 1.33, 0.06), Vector3(0.075, 2.42, 0.06), 0.01)
	for y in [0.32, 1.86]:
		p.block(WOOD, Vector3(0, y, 0.058), Vector3(r * 2.0 - 0.03, 0.13, 0.05), 0.01)
	p.col = IRON
	for s in [-1.0, 1.0]:
		for y in [0.62, 1.58]:                  # strap hinges with a pointed end, and studs
			p.block(PAINT, Vector3(s * (r - 0.24), y, 0.058), Vector3(0.46, 0.055, 0.025), 0.006)
			for k in 3:
				p.block(PAINT, Vector3(s * (r - 0.08 - k * 0.16), y, 0.078), Vector3(0.03, 0.03, 0.02), 0.008)
		p.block(PAINT, Vector3(s * 0.1, 1.12, 0.06), Vector3(0.07, 0.2, 0.03), 0.008)
		var ring := []
		for k in 9:
			ring.append(Vector3(s * 0.1 + sin(TAU * k / 8.0) * 0.055, 1.07 + cos(TAU * k / 8.0) * 0.055, 0.092))
		p.tube(PAINT, ring, 0.009, 4)


## Stone balcony on scrolled brackets with a bellied wrought-iron rail and flower boxes; floor at y = 0.
static func _balcony(p: Piece, v: int) -> void:
	var w := 1.8
	var d := 0.72
	p.col = Color(1.1, 1.05, 0.96)
	p.block(STONE, Vector3(0, -0.05, d * 0.5), Vector3(w, 0.1, d), 0.025)
	p.block(STONE, Vector3(0, -0.13, d * 0.46), Vector3(w - 0.1, 0.07, d * 0.92), 0.02)
	for s in [-1.0, 1.0]:                       # scrolled bracket: an S profile extruded across x
		var pr := [Vector2(0, -0.16), Vector2(0.52, -0.16), Vector2(0.56, -0.24), Vector2(0.5, -0.33), Vector2(0.36, -0.34),
			Vector2(0.22, -0.42), Vector2(0.17, -0.55), Vector2(0.1, -0.64), Vector2(0, -0.66)]
		var cx: float = s * 0.58
		for i in pr.size() - 1:
			var a: Vector2 = pr[i]
			var b: Vector2 = pr[i + 1]
			var e := (b - a).normalized()
			var nn := Vector3(0, -e.x, e.y) if i > 0 else Vector3.UP
			nn = Vector3(0, minf(nn.y, 0.4), absf(nn.z)).normalized() if i > 0 else nn
			p.flat(STONE, [Vector3(cx - 0.075, a.y, a.x), Vector3(cx + 0.075, a.y, a.x), Vector3(cx + 0.075, b.y, b.x), Vector3(cx - 0.075, b.y, b.x)], nn)
			for sx in [-1.0, 1.0]:
				var o := Vector3(cx + sx * 0.075, -0.16, 0)
				p.tri(STONE, [o, Vector3(o.x, a.y, a.x), Vector3(o.x, b.y, b.x)], [Vector3(sx, 0, 0), Vector3(sx, 0, 0), Vector3(sx, 0, 0)],
					[Vector2.ZERO, a / 1.6, b / 1.6])
	p.col = IRON
	var x1 := w * 0.5 - 0.05
	var z1 := d - 0.06
	for y in [0.06, 0.92]:
		var t := 0.022 if y > 0.5 else 0.014
		p.tube(PAINT, [Vector3(-x1, y, 0.0), Vector3(-x1, y, z1), Vector3(x1, y, z1), Vector3(x1, y, 0.0)], t, 4)
	var bar := func(x: float, z: float, out: Vector3) -> void:
		p.tube(PAINT, [Vector3(x, 0.06, z), Vector3(x, 0.2, z) + out * 0.085, Vector3(x, 0.42, z) + out * 0.075, Vector3(x, 0.66, z), Vector3(x, 0.92, z)], 0.0085, 3)
	for k in 13:
		bar.call(-x1 + 2.0 * x1 * k / 12.0, z1, Vector3.BACK)
	for s in [-1.0, 1.0]:
		for k in 4:
			bar.call(s * x1, z1 * (k + 0.5) / 4.0, Vector3(s, 0, 0))
	_flower_box(p, Vector3(0, 0.74, z1 + 0.13), 1.3, v)


static func _flowers(p: Piece, w: float, v: int) -> void:
	_flower_box(p, Vector3(0, 0.02, 0.1), w, v)
	p.col = IRON
	for s in [-1.0, 1.0]:
		p.tube(PAINT, [Vector3(s * w * 0.35, -0.02, -0.2), Vector3(s * w * 0.35, 0.0, 0.2)], 0.01, 4)


## Clay trough full of leaves and blossom.
static func _flower_box(p: Piece, at: Vector3, w: float, v: int) -> void:
	p.col = Color(0.95, 0.82, 0.74)
	p.block(CLAY, at + Vector3(0, 0.09, 0), Vector3(w, 0.16, 0.18), 0.015, 0.6)
	p.block(CLAY, at + Vector3(0, 0.17, 0.0), Vector3(w + 0.04, 0.035, 0.22), 0.01, 0.6)
	var cnt := int(w / 0.036)
	for k in cnt:
		var h0 := fposmod(k * 0.618 + v * 0.21, 1.0)
		var h1 := fposmod(k * 0.377 + 0.13, 1.0)
		var h2 := fposmod(k * 0.759 + 0.4, 1.0)
		var c := at + Vector3((float(k) / (cnt - 1) - 0.5) * (w - 0.06), 0.24 + 0.1 * h0, (h1 - 0.35) * 0.2)
		if k % 3 == 2:                          # trailing over the front
			c += Vector3(0, -0.2 - 0.12 * h2, 0.08)
		_tuft(p, c, 0.05 + 0.03 * h2, LEAF[k % 3], k)
		if h1 > 0.5:
			_tuft(p, c + Vector3(0.02, 0.045, 0.04), 0.026 + 0.012 * h0, BLOOM[v % BLOOM.size()] * (0.75 + 0.4 * h2), k + 3)


## A small faceted ball (octahedron): a clump of leaves or a flower head.
static func _tuft(p: Piece, c: Vector3, r: float, col: Color, seed: int) -> void:
	var b := Basis(Vector3(0.3, 1, 0.2).normalized(), seed * 1.7)
	var ax := [b.x, b.y, b.z]
	for i in 8:
		var a: Vector3 = ax[0] * (r if i & 1 else -r)
		var q: Vector3 = ax[1] * (r * 0.85 if i & 2 else -r * 0.85)
		var d: Vector3 = ax[2] * (r if i & 4 else -r)
		var na := a.normalized()
		var nq := q.normalized()
		var nd := d.normalized()
		p.tri(PAINT, [c + a, c + q, c + d], [na, nq, nd], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO],
			[col * (0.75 + 0.45 * na.y), col * (0.75 + 0.45 * nq.y), col * (0.75 + 0.45 * nd.y)])


## Row of round clay roof tiles along 2 m of wall top, on shaped rafter ends. Origin at the wall top.
static func _eave(p: Piece, depth: float, far := false) -> void:
	var cnt := 9
	var step := 2.0 / cnt
	var rise := 0.24
	for k in cnt:
		var x := -1.0 + step * (k + 0.5)
		p.col = Color.WHITE * (0.8 + 0.3 * fposmod(k * 0.618, 1.0))
		p.col.a = 1.0
		var r := step * 0.56
		var last := []
		var arc := 3 if far else 4
		for i in arc + 1:
			var a := PI * i / arc
			last.append(Vector2(cos(a) * r, sin(a) * r * 0.85))
		var z0 := -0.12
		var z1 := depth + 0.07 + 0.02 * (k % 2)
		for i in arc:
			var a: Vector2 = last[i]
			var b: Vector2 = last[i + 1]
			var na := Vector3(a.x, a.y / 0.72, 0).normalized()
			var nb := Vector3(b.x, b.y / 0.72, 0).normalized()
			p.quad(ROOF, [Vector3(x + a.x, a.y + 0.06, z1), Vector3(x + b.x, b.y + 0.06, z1), Vector3(x + b.x, b.y + 0.06 + rise, z0), Vector3(x + a.x, a.y + 0.06 + rise, z0)],
				[na, nb, nb, na], [Vector2(k * 0.21 + i * 0.04, 0.3), Vector2(k * 0.21 + i * 0.04 + 0.04, 0.3), Vector2(k * 0.21 + i * 0.04 + 0.04, 0.0), Vector2(k * 0.21 + i * 0.04, 0.0)])
		# The open end: a dark mouth with a clay rim.
		var cc := p.col
		for i in arc:
			var a2: Vector2 = last[i]
			var b2: Vector2 = last[i + 1]
			if far:
				p.tri(ROOF, [Vector3(x, 0.06, z1), Vector3(x + a2.x, a2.y + 0.06, z1), Vector3(x + b2.x, b2.y + 0.06, z1)],
					[Vector3.BACK, Vector3.BACK, Vector3.BACK], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [cc * 0.3, cc * 0.6, cc * 0.6])
				continue
			p.quad(ROOF, [Vector3(x + a2.x, a2.y + 0.06, z1), Vector3(x + b2.x, b2.y + 0.06, z1), Vector3(x + b2.x * 0.78, b2.y * 0.78 + 0.06, z1), Vector3(x + a2.x * 0.78, a2.y * 0.78 + 0.06, z1)],
				[Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK], [Vector2.ZERO, Vector2(0.05, 0), Vector2(0.05, 0.03), Vector2(0, 0.03)])
			p.tri(ROOF, [Vector3(x, 0.06, z1 - 0.03), Vector3(x + a2.x * 0.78, a2.y * 0.78 + 0.06, z1 - 0.03), Vector3(x + b2.x * 0.78, b2.y * 0.78 + 0.06, z1 - 0.03)],
				[Vector3.BACK, Vector3.BACK, Vector3.BACK], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [cc * 0.12, cc * 0.2, cc * 0.2])
	p.col = Color(0.9, 0.8, 0.72)               # boards under the tiles and rafter ends
	p.flat(WOOD, [Vector3(-1, 0.04, depth), Vector3(1, 0.04, depth), Vector3(1, 0.04, 0), Vector3(-1, 0.04, 0)], Vector3.DOWN)
	p.flat(WOOD, [Vector3(-1, 0.04, depth), Vector3(1, 0.04, depth), Vector3(1, 0.09, depth), Vector3(-1, 0.09, depth)], Vector3.BACK)
	if far:
		return
	for k in 4:
		var x2 := -0.75 + k * 0.5
		var pr := [Vector2(0.0, 0.04), Vector2(depth * 0.95, 0.04), Vector2(depth * 0.95, -0.02), Vector2(depth * 0.82, -0.05), Vector2(depth * 0.7, -0.11), Vector2(0.0, -0.13)]
		for i in range(1, pr.size() - 1):
			var a3: Vector2 = pr[i]
			var b3: Vector2 = pr[i + 1]
			var e2 := (b3 - a3).normalized()
			p.flat(WOOD, [Vector3(x2 - 0.05, a3.y, a3.x), Vector3(x2 + 0.05, a3.y, a3.x), Vector3(x2 + 0.05, b3.y, b3.x), Vector3(x2 - 0.05, b3.y, b3.x)], Vector3(0, e2.x, -e2.y).normalized())
			for sx in [-0.05, 0.05]:
				p.tri(WOOD, [Vector3(x2 + sx, 0.04, 0), Vector3(x2 + sx, a3.y, a3.x), Vector3(x2 + sx, b3.y, b3.x)],
					[Vector3(signf(sx), 0, 0), Vector3(signf(sx), 0, 0), Vector3(signf(sx), 0, 0)], [Vector2.ZERO, a3 / 1.6, b3 / 1.6])


## Plain slab, only ever drawn into the shadow map, under the detailed tiles.
static func _slab(p: Piece, depth: float) -> void:
	p.flat(ROOF, [Vector3(-1, 0.1, depth), Vector3(1, 0.1, depth), Vector3(1, 0.3, 0), Vector3(-1, 0.3, 0)], Vector3.UP)
	p.flat(ROOF, [Vector3(-1, 0.04, depth), Vector3(1, 0.04, depth), Vector3(1, 0.04, 0), Vector3(-1, 0.04, 0)], Vector3.DOWN)


## Air-conditioner on brackets with a round fan grille.
static func _ac(p: Piece) -> void:
	p.col = Color(0.55, 0.55, 0.52)
	p.block(PAINT, Vector3(0, 0, 0.24), Vector3(0.86, 0.56, 0.34), 0.025)
	p.col = Color(0.05, 0.05, 0.055)
	var ring := []
	for k in 17:
		ring.append(Vector3(-0.13 + cos(TAU * k / 16.0) * 0.2, sin(TAU * k / 16.0) * 0.2, 0.414))
	for k in 16:
		p.tri(PAINT, [Vector3(-0.13, 0, 0.413), ring[k], ring[k + 1]], [Vector3.BACK, Vector3.BACK, Vector3.BACK], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	p.col = Color(0.4, 0.4, 0.38)
	p.tube(PAINT, ring, 0.012, 4)
	for k in 7:
		var y := -0.17 + k * 0.057
		var hx := sqrt(maxf(0.04 - y * y, 0.0))
		p.block(PAINT, Vector3(-0.13, y, 0.418), Vector3(hx * 2.0, 0.008, 0.01), 0.0)
		p.block(PAINT, Vector3(0.27, y, 0.414), Vector3(0.18, 0.022, 0.014), 0.0)
	p.col = IRON
	for s in [-0.3, 0.3]:
		p.tube(PAINT, [Vector3(s, -0.55, 0.01), Vector3(s, -0.3, 0.4), Vector3(s, -0.3, 0.0)], 0.014, 4)


## Wrought-iron wall lantern; origin at the wall behind the lamp's middle.
static func _lantern(p: Piece) -> void:
	p.col = IRON
	p.block(PAINT, Vector3(0, 0.28, 0.012), Vector3(0.1, 0.34, 0.025), 0.008)
	p.tube(PAINT, [Vector3(0, 0.18, 0.02), Vector3(0, 0.3, 0.1), Vector3(0, 0.42, 0.2), Vector3(0, 0.42, 0.29), Vector3(0, 0.34, 0.3), Vector3(0, 0.27, 0.27)], 0.012, 5)
	p.tube(PAINT, [Vector3(0, 0.4, 0.02), Vector3(0, 0.36, 0.13), Vector3(0, 0.42, 0.2)], 0.009, 4)
	var z := 0.27
	p.lathe(PAINT, [Vector2(0.02, 0.29), Vector2(0.035, 0.26), Vector2(0.15, 0.15), Vector2(0.15, 0.13)], Vector3(0, 0, z), 6)
	p.lathe(PAINT, [Vector2(0.095, -0.17), Vector2(0.095, -0.19), Vector2(0.04, -0.23), Vector2(0.0, -0.27)], Vector3(0, 0, z), 6)
	for k in 6:
		var a := TAU * k / 6.0
		var d := Vector3(cos(a), 0, sin(a))
		p.tube(PAINT, [d * 0.13 + Vector3(0, 0.14, z), d * 0.09 + Vector3(0, -0.18, z)], 0.008, 3)
	p.col = Color.WHITE
	p.lathe(GLOW, [Vector2(0.0, -0.17), Vector2(0.078, -0.17), Vector2(0.115, 0.13), Vector2(0.0, 0.13)], Vector3(0, 0, z), 6)


## Striped cloth awning, 2 m wide, sagging between iron arms, with a scalloped hem. Origin at its top edge.
static func _awning(p: Piece, v: int, lite := false) -> void:
	var pair: Array = [[Color(0.82, 0.74, 0.6), Color(0.45, 0.07, 0.04)], [Color(0.84, 0.78, 0.66), Color(0.04, 0.22, 0.24)],
		[Color(0.86, 0.78, 0.6), Color(0.62, 0.36, 0.05)], [Color(0.8, 0.76, 0.68), Color(0.07, 0.16, 0.33)]][v % 4]
	var stripes := 8
	var rows := 1 if lite else 4
	var pt := func(x: float, t: float) -> Vector3:
		var sag := 0.05 * sin(PI * t) + 0.025 * sin(PI * t) * (1.0 - x * x)
		return Vector3(x, -0.46 * t - sag, 0.04 + 1.1 * t)
	for k in stripes:
		var x0 := -1.0 + 2.0 * k / stripes
		var x1 := -1.0 + 2.0 * (k + 1) / stripes
		var c: Color = pair[k % 2]
		for r in rows:
			var t0 := float(r) / rows
			var t1 := float(r + 1) / rows
			var a: Vector3 = pt.call(x0, t0)
			var b: Vector3 = pt.call(x1, t0)
			var d: Vector3 = pt.call(x1, t1)
			var e: Vector3 = pt.call(x0, t1)
			var n := (b - a).cross(e - a).normalized()
			n = n if n.y > 0.0 else -n
			p.quad(PAINT, [a, b, d, e], [n, n, n, n], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [c * 0.8, c * 0.8, c, c])
		var f0: Vector3 = pt.call(x0, 1.0)
		var f1: Vector3 = pt.call(x1, 1.0)
		if lite:
			p.quad(PAINT, [f0, f1, f1 + Vector3(0, -0.16, 0.012), f0 + Vector3(0, -0.16, 0.012)], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [c, c, c * 0.85, c * 0.85])
			continue
		var drop := []
		for i in 5:                             # one round scallop per stripe
			var u := i / 4.0
			drop.append(f0.lerp(f1, u) + Vector3(0, -0.11 - 0.075 * sin(PI * u), 0.012))
		for i in 4:
			var g0 := f0.lerp(f1, i / 4.0)
			var g1 := f0.lerp(f1, (i + 1) / 4.0)
			p.quad(PAINT, [g0, g1, drop[i + 1], drop[i]], [Vector3.BACK, Vector3.BACK, Vector3.BACK, Vector3.BACK],
				[Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [c, c, c * 0.85, c * 0.85])
	if lite:
		return
	p.col = IRON
	p.tube(PAINT, [Vector3(-1.02, -0.48, 1.13), Vector3(1.02, -0.48, 1.13)], 0.016, 5)
	for s in [-1.0, 1.0]:
		p.tube(PAINT, [Vector3(s, -0.02, 0.02), pt.call(s, 0.5) + Vector3(0, 0.0, 0), Vector3(s, -0.48, 1.13)], 0.012, 4)
		p.tube(PAINT, [Vector3(s, -0.85, 0.02), Vector3(s, -0.66, 0.4), Vector3(s, -0.48, 1.13)], 0.012, 4)


## Stone arch filling the top of an opening `w` wide: ring stones, keystone, plain wall above, slim jambs.
static func _arch(p: Piece, w: float) -> void:
	var hw := w * 0.5
	var y0 := 3.35
	var rise := 1.12
	var top := 5.0
	var t := 0.3                                # half thickness
	var seg := 17 if w > 7.0 else 13
	var tones := [Color(1.1, 1.05, 0.95), Color(0.97, 0.92, 0.85), Color(1.04, 0.97, 0.88), Color(0.92, 0.88, 0.82)]
	var e := func(a: float, grow: float) -> Vector2: return Vector2(cos(a) * (hw - 0.02 + grow * 0.5), y0 + sin(a) * rise + grow * (0.35 + 0.65 * sin(a)))
	for k in seg:
		var a0 := PI * k / seg
		var a1 := PI * (k + 1) / seg
		var key := k == seg / 2
		var ring := 0.42 if key else 0.36
		var z := t + (0.12 if key else 0.06)
		p.col = tones[(k * 3) % 4]
		var gap := 0.006
		var i0: Vector2 = e.call(a0 + gap, 0.0)
		var i1: Vector2 = e.call(a1 - gap, 0.0)
		var o0: Vector2 = e.call(a0 + gap, ring)
		var o1: Vector2 = e.call(a1 - gap, ring)
		o0.x = clampf(o0.x, -hw, hw)
		o1.x = clampf(o1.x, -hw, hw)
		o0.y = minf(o0.y, top - 0.04)
		o1.y = minf(o1.y, top - 0.04)
		var cen := (i0 + i1 + o0 + o1) * 0.25
		var bv := 0.03
		for s in [-1.0, 1.0]:
			var fr := []
			var ed := []
			for q in [i0, i1, o1, o0]:
				var inn: Vector2 = (q as Vector2) + (cen - q).normalized() * bv
				fr.append(Vector3(inn.x, inn.y, s * z))
				ed.append(Vector3(q.x, q.y, s * (z - bv)))
			p.flat(STONE, fr, Vector3(0, 0, s))
			for j in 4:
				var j1 := (j + 1) % 4
				var m2: Vector3 = (ed[j] + ed[j1]) * 0.5 - Vector3(cen.x, cen.y, s * (z - bv))
				p.flat(STONE, [fr[j], fr[j1], ed[j1], ed[j]], (m2.normalized() + Vector3(0, 0, s)).normalized())
			p.flat(STONE, [ed[3], ed[2], Vector3(o1.x, o1.y, s * t), Vector3(o0.x, o0.y, s * t)], Vector3(cos((a0 + a1) * 0.5), sin((a0 + a1) * 0.5), 0))
		var sn := -Vector3(cos((a0 + a1) * 0.5) * rise / hw, sin((a0 + a1) * 0.5), 0).normalized()
		p.flat(STONE, [Vector3(i0.x, i0.y, z - bv), Vector3(i1.x, i1.y, z - bv), Vector3(i1.x, i1.y, -z + bv), Vector3(i0.x, i0.y, -z + bv)], sn)
		# Plastered wall above the ring.
		p.col = Color(1.0, 0.97, 0.92)
		for s in [-1.0, 1.0]:
			p.flat("stucco_cream", [Vector3(o0.x, o0.y - 0.05, s * t), Vector3(o1.x, o1.y - 0.05, s * t), Vector3(o1.x, top, s * t), Vector3(o0.x, top, s * t)], Vector3(0, 0, s), 3.0)
	p.col = tones[0]
	for s in [-1.0, 1.0]:                       # coping, jambs and imposts, both faces
		p.flat(STONE, [Vector3(-hw, top, s * (t + 0.1)), Vector3(hw, top, s * (t + 0.1)), Vector3(hw, top - 0.13, s * (t + 0.1)), Vector3(-hw, top - 0.13, s * (t + 0.1))], Vector3(0, 0, s))
		p.flat(STONE, [Vector3(-hw, top - 0.13, s * t), Vector3(hw, top - 0.13, s * t), Vector3(hw, top - 0.13, s * (t + 0.1)), Vector3(-hw, top - 0.13, s * (t + 0.1))], Vector3.DOWN)
		var x: float = s * (hw - 0.06)
		var inw := Vector3(-s, 0, 0)
		for k in 7:
			p.col = tones[(k + int(s) + 1) % 4]
			var yy := y0 / 7.0 * k
			var zz := t + (0.04 if k % 2 == 0 else -0.06)
			var y1 := yy + y0 / 7.0 - 0.02
			p.flat(STONE, [Vector3(x, yy, -zz), Vector3(x, yy, zz), Vector3(x, y1, zz), Vector3(x, y1, -zz)], inw)
			for f in [-1.0, 1.0]:
				p.flat(STONE, [Vector3(x, yy, f * zz), Vector3(x + s * 0.12, yy, f * zz), Vector3(x + s * 0.12, y1, f * zz), Vector3(x, y1, f * zz)], Vector3(0, 0, f))
		p.col = tones[0]
		var ix: float = s * (hw - 0.11)
		p.flat(STONE, [Vector3(ix, y0 - 0.09, -t - 0.12), Vector3(ix, y0 - 0.09, t + 0.12), Vector3(ix, y0 + 0.07, t + 0.12), Vector3(ix, y0 + 0.07, -t - 0.12)], inw)
		p.flat(STONE, [Vector3(ix, y0 - 0.09, -t - 0.12), Vector3(ix, y0 - 0.09, t + 0.12), Vector3(ix + s * 0.2, y0 - 0.09, t + 0.12), Vector3(ix + s * 0.2, y0 - 0.09, -t - 0.12)], Vector3.DOWN)
		for f in [-1.0, 1.0]:
			p.flat(STONE, [Vector3(ix, y0 - 0.09, f * (t + 0.12)), Vector3(ix + s * 0.2, y0 - 0.09, f * (t + 0.12)), Vector3(ix + s * 0.2, y0 + 0.07, f * (t + 0.12)), Vector3(ix, y0 + 0.07, f * (t + 0.12))], Vector3(0, 0, f))


# ------------------------------------------------------------------ street props (origin on the floor)

static func _pot(p: Piece, v: int) -> void:
	p.col = [Color(1.0, 0.86, 0.76), Color(0.86, 0.72, 0.62), Color(1.1, 1.0, 0.92)][v % 3]
	if v % 3 == 1:                              # tall oil jar with two handles
		p.lathe(CLAY, [Vector2(0.1, 0), Vector2(0.14, 0.05), Vector2(0.24, 0.3), Vector2(0.25, 0.45), Vector2(0.18, 0.64), Vector2(0.1, 0.72), Vector2(0.1, 0.8), Vector2(0.14, 0.84), Vector2(0.1, 0.84), Vector2(0.08, 0.76)], Vector3.ZERO, 12, 0.7)
		for s in [-1.0, 1.0]:
			p.tube(CLAY, [Vector3(s * 0.1, 0.78, 0), Vector3(s * 0.2, 0.77, 0), Vector3(s * 0.23, 0.66, 0), Vector3(s * 0.19, 0.58, 0)], 0.02, 5)
		return
	p.lathe(CLAY, [Vector2(0.15, 0), Vector2(0.17, 0.02), Vector2(0.23, 0.34), Vector2(0.265, 0.35), Vector2(0.27, 0.43), Vector2(0.235, 0.43), Vector2(0.22, 0.38)], Vector3.ZERO, 12, 0.7)
	p.col = Color(0.05, 0.035, 0.025)
	p.lathe(PAINT, [Vector2(0.225, 0.385), Vector2(0.0, 0.4)], Vector3.ZERO, 10)
	for k in 46:                                # a round shrub
		var y := 1.0 - 1.7 * (k + 0.5) / 46.0
		var a := k * 2.39996
		var r := sqrt(maxf(1.0 - y * y, 0.0))
		_tuft(p, Vector3(cos(a) * r * 0.27, 0.72 + y * 0.27, sin(a) * r * 0.27), 0.085, LEAF[k % 3] * (0.7 + 0.35 * (y + 1.0)), k)
	if v % 3 == 2:
		for k in 14:
			var a2 := k * 2.39996 + 0.5
			var y2 := 1.0 - 1.2 * (k + 0.5) / 14.0
			var r2 := sqrt(maxf(1.0 - y2 * y2, 0.0))
			_tuft(p, Vector3(cos(a2) * r2 * 0.36, 0.72 + y2 * 0.36, sin(a2) * r2 * 0.36), 0.045, BLOOM[v / 3 % 4], k)


static func _barrel(p: Piece) -> void:
	p.col = Color(1.0, 0.88, 0.76)
	p.lathe(WOOD, [Vector2(0.23, 0), Vector2(0.27, 0.2), Vector2(0.285, 0.42), Vector2(0.27, 0.64), Vector2(0.23, 0.84), Vector2(0.21, 0.84), Vector2(0.21, 0.8), Vector2(0.0, 0.8)], Vector3.ZERO, 14, 0.8)
	p.col = IRON * 2.2
	for h in [[0.06, 0.247], [0.22, 0.278], [0.6, 0.279], [0.77, 0.25]]:
		p.lathe(PAINT, [Vector2(h[1] - 0.012, h[0] - 0.026), Vector2(h[1] + 0.006, h[0] - 0.024), Vector2(h[1] + 0.006, h[0] + 0.024), Vector2(h[1] - 0.012, h[0] + 0.026)], Vector3.ZERO, 14)


static func _sacks(p: Piece) -> void:
	var prof := [Vector2(0.0, 0.0), Vector2(0.2, 0.0), Vector2(0.26, 0.09), Vector2(0.25, 0.22), Vector2(0.2, 0.34), Vector2(0.1, 0.42), Vector2(0.055, 0.45), Vector2(0.1, 0.52), Vector2(0.0, 0.5)]
	for s in [[Vector3(-0.2, 0, 0.02), Color(0.42, 0.31, 0.17), 1.0], [Vector3(0.24, 0, 0.0), Color(0.36, 0.26, 0.14), 0.9], [Vector3(0.03, 0.0, 0.26), Color(0.46, 0.35, 0.2), 0.78]]:
		p.col = s[1]
		p.lathe(PAINT, prof, s[0], 9, 1.0, Vector3(1.05, 1.0, 0.85) * float(s[2]))
		p.col = Color(0.14, 0.09, 0.04)
		p.lathe(PAINT, [Vector2(0.05, 0.43), Vector2(0.072, 0.45), Vector2(0.05, 0.47)], s[0], 7, 1.0, Vector3(1.05, 1.0, 0.85) * float(s[2]))


## Woven basket heaped with fruit.
static func _basket(p: Piece, v: int) -> void:
	for k in 5:                                 # weave: stacked rings, alternately light and dark
		var r := 0.17 + 0.017 * k
		p.col = Color(0.4, 0.25, 0.1) * (1.0 if k % 2 == 0 else 0.68)
		p.lathe(PAINT, [Vector2(r - 0.012, k * 0.045), Vector2(r + 0.012, k * 0.045 + 0.022), Vector2(r, k * 0.045 + 0.045)], Vector3.ZERO, 12)
	p.col = Color(0.45, 0.29, 0.12)
	p.lathe(PAINT, [Vector2(0.235, 0.215), Vector2(0.262, 0.235), Vector2(0.235, 0.255), Vector2(0.2, 0.2)], Vector3.ZERO, 12)
	_heap(p, Vector3(0, 0.22, 0), 0.17, v)


static func _heap(p: Piece, at: Vector3, r: float, v: int) -> void:
	for k in 16:
		var a := k * 2.39996
		var d := sqrt(k / 16.0) * r
		var b := 0.055 + 0.006 * (k % 3)
		p.col = (FRUIT[v % FRUIT.size()] as Color) * (0.85 + 0.13 * (k % 4))
		p.lathe(PAINT, [Vector2(b, -0.1 * b), Vector2(0.78 * b, 0.62 * b), Vector2(0, b)], at + Vector3(cos(a) * d, 0.03 + (r - d) * 0.45, sin(a) * d), 6)


## Slatted market crate, open on top, with fruit.
static func _crate(p: Piece, v: int) -> void:
	var s := Vector3(0.56, 0.27, 0.4)
	for f in [[Vector3.BACK, s.x, s.z], [Vector3.FORWARD, s.x, s.z], [Vector3.RIGHT, s.z, s.x], [Vector3.LEFT, s.z, s.x]]:
		var n: Vector3 = f[0]
		var u := Vector3.UP.cross(n)
		var at: Vector3 = n * (float(f[2]) * 0.5)
		for k in 3:
			p.col = Color(1.15, 1.0, 0.82) * (0.85 + 0.1 * ((k + v) % 3))
			var y := 0.045 + k * 0.09
			var c := at + Vector3(0, y, 0)
			var h: float = float(f[1]) * 0.5
			p.flat(PLANK, [c - u * h - Vector3(0, 0.037, 0), c + u * h - Vector3(0, 0.037, 0), c + u * h + Vector3(0, 0.037, 0), c - u * h + Vector3(0, 0.037, 0)], n, 0.9)
			p.flat(PLANK, [c - u * h + Vector3(0, 0.037, 0), c + u * h + Vector3(0, 0.037, 0), c + u * h + Vector3(0, 0.037, 0) - n * 0.02, c - u * h + Vector3(0, 0.037, 0) - n * 0.02], Vector3.UP, 0.9)
		p.col = Color(0.8, 0.66, 0.5)
		for e in [-1.0, 1.0]:
			var q: Vector3 = at + u * (e * (float(f[1]) * 0.5 - 0.025)) + n * 0.008
			p.flat(PLANK, [q - u * 0.025, q + u * 0.025, q + u * 0.025 + Vector3(0, s.y, 0), q - u * 0.025 + Vector3(0, s.y, 0)], n, 0.9)
	p.col = Color(0.12, 0.08, 0.04)
	p.flat(PAINT, [Vector3(-s.x, 0.4, -s.z) * 0.49 + Vector3(0, 0.0, 0), Vector3(s.x, 0.4, -s.z) * 0.49, Vector3(s.x, 0.4, s.z) * 0.49, Vector3(-s.x, 0.4, s.z) * 0.49], Vector3.UP)
	_heap(p, Vector3(-0.13, 0.2, 0), 0.15, v)
	_heap(p, Vector3(0.13, 0.2, 0), 0.15, v)


# ------------------------------------------------------------------ light versions (seen from 15 m and further, and in shadows).
# Wood, clay and planks are plain paint in the colour their textures average to: four materials per cell, not eight.
const AS_WOOD := Color(0.114, 0.03, 0.014)
const AS_CLAY := Color(0.41, 0.114, 0.05)
const AS_PLANK := Color(0.258, 0.107, 0.031)

static func _window_lite(p: Piece, w: float, h: float, style: String, shutter: int, rnd: int) -> void:
	var hw := w * 0.36
	var arch := style == "arch"
	var ol := _outline(hw, h, arch, 4)
	var uv := []
	for q in ol[0]:
		uv.append(Vector2(0.125 + (q as Vector2).x / hw * 0.105, 0.9 - (q as Vector2).y / h * 0.84))
	p.col = Color(fposmod(rnd * 0.377 + 0.11, 1.0), fposmod(rnd * 0.618 + 0.3, 1.0), fposmod(rnd * 0.259 + 0.05, 1.0), 0.0)
	_fill(p, GLASS, ol[0], 0.02, 1.0, uv)
	p.col = Color(1.12, 1.07, 0.98)
	p.sweep(STONE, ol[0], ol[1], [Vector2(0, 0.02), Vector2(0.03, 0.15), Vector2(0.18, 0.13)])
	p.block(STONE, Vector3(0, -0.055, 0.13), Vector3(hw * 2.0 + 0.5, 0.11, 0.26), 0.0)
	if not arch:
		p.block(STONE, Vector3(0, h + 0.23, 0.13), Vector3(hw * 2.0 + 0.5, 0.13, 0.25), 0.0)
	p.col = FRAMES[rnd % FRAMES.size()]
	p.flat(PAINT, [Vector3(-0.03, 0.0, 0.05), Vector3(0.03, 0.0, 0.05), Vector3(0.03, h, 0.05), Vector3(-0.03, h, 0.05)], Vector3.BACK)
	p.flat(PAINT, [Vector3(-hw, h * 0.5 - 0.02, 0.05), Vector3(hw, h * 0.5 - 0.02, 0.05), Vector3(hw, h * 0.5 + 0.02, 0.05), Vector3(-hw, h * 0.5 + 0.02, 0.05)], Vector3.BACK)
	if shutter >= 0:
		var sw := hw * 0.8
		var sh := h - (hw * 0.55 if arch else 0.02)
		var c := (SHUTTERS[shutter] as Color) * 0.78
		for s in [-1.0, 1.0]:
			var x: float = s * (hw + 0.2 + sw * 0.5)
			var up := Vector3(0, 0.3, 0.95).normalized()
			p.quad(PAINT, [Vector3(x - sw * 0.5, 0, 0.07), Vector3(x + sw * 0.5, 0, 0.07), Vector3(x + sw * 0.5, sh, 0.07), Vector3(x - sw * 0.5, sh, 0.07)],
				[up, up, up, up], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], [c, c, c, c])


static func _door_lite(p: Piece, v: int) -> void:
	var r := 0.68
	var ol := _outline(r, 1.95 + r, true, 6)
	var base: Color = [Color(0.86, 0.95, 0.9), Color(0.62, 0.68, 0.66), Color(0.95, 1.25, 1.3)][v % 3]
	p.col = base * 0.86 * AS_WOOD
	_fill(p, PAINT, ol[0], 0.05, 1.0)
	p.col = Color(1.05, 0.99, 0.9)
	p.sweep(STONE, ol[0], ol[1], [Vector2(0, 0.02), Vector2(0, 0.16), Vector2(0.27, 0.16), Vector2(0.27, 0.0)])
	p.block(STONE, Vector3(0, 0.05, 0.24), Vector3(1.9, 0.1, 0.48), 0.0)
	p.col = IRON
	p.flat(PAINT, [Vector3(-0.025, 0.1, 0.06), Vector3(0.025, 0.1, 0.06), Vector3(0.025, 2.55, 0.06), Vector3(-0.025, 2.55, 0.06)], Vector3.BACK)


## Roof tiles as five folds.
static func _eave_lite(p: Piece, depth: float) -> void:
	var folds := 5
	var rise := 0.24
	var z0 := -0.12
	var z1 := depth + 0.08
	p.col = Color(0.95, 0.95, 0.95)
	for k in folds:
		var x := -1.0 + 2.0 * k / folds
		var w := 2.0 / folds
		for i in 2:
			var a := x + w * 0.5 * i
			var b := a + w * 0.5
			var ya := 0.06 if i == 0 else 0.15
			var yb := 0.15 if i == 0 else 0.06
			var n := Vector3(-0.42 if i == 0 else 0.42, 0.8, 0.35).normalized()
			p.quad(ROOF, [Vector3(a, ya, z1), Vector3(b, yb, z1), Vector3(b, yb + rise, z0), Vector3(a, ya + rise, z0)], [n, n, n, n],
				[Vector2(k * 0.38 + i * 0.19, 0.3), Vector2(k * 0.38 + i * 0.19 + 0.19, 0.3), Vector2(k * 0.38 + i * 0.19 + 0.19, 0.0), Vector2(k * 0.38 + i * 0.19, 0.0)])
	p.col = Color(0.5, 0.42, 0.36) * AS_WOOD
	p.flat(PAINT, [Vector3(-1, 0.04, depth), Vector3(1, 0.04, depth), Vector3(1, 0.04, 0), Vector3(-1, 0.04, 0)], Vector3.DOWN)
	p.flat(PAINT, [Vector3(-1, 0.03, depth), Vector3(1, 0.03, depth), Vector3(1, 0.12, z1), Vector3(-1, 0.12, z1)], Vector3.BACK)


static func _balcony_lite(p: Piece, v: int) -> void:
	var w := 1.8
	var d := 0.72
	p.col = Color(1.1, 1.05, 0.96)
	p.block(STONE, Vector3(0, -0.08, d * 0.5), Vector3(w, 0.16, d), 0.0)
	for s in [-1.0, 1.0]:
		p.block(STONE, Vector3(s * 0.58, -0.33, 0.2), Vector3(0.15, 0.34, 0.4), 0.0)
	p.col = IRON
	var x1 := w * 0.5 - 0.05
	var z1 := d - 0.06
	for y in [0.06, 0.92]:
		p.tube(PAINT, [Vector3(-x1, y, 0.0), Vector3(-x1, y, z1), Vector3(x1, y, z1), Vector3(x1, y, 0.0)], 0.02, 3)
	for k in 13:                                # bars: one flat strip each
		var x := -x1 + 2.0 * x1 * k / 12.0
		p.flat(PAINT, [Vector3(x - 0.009, 0.06, z1 + 0.03), Vector3(x + 0.009, 0.06, z1 + 0.03), Vector3(x + 0.009, 0.92, z1), Vector3(x - 0.009, 0.92, z1)], Vector3.BACK)
	_box_lite(p, Vector3(0, 0.74, z1 + 0.13), 1.3, v)


## Flower box: the trough and a bank of leaves with patches of blossom.
static func _box_lite(p: Piece, at: Vector3, w: float, v: int) -> void:
	p.col = Color(0.95, 0.82, 0.74) * AS_CLAY
	p.block(PAINT, at + Vector3(0, 0.09, 0), Vector3(w, 0.18, 0.2), 0.0)
	var n := maxi(int(w / 0.2), 3)
	for k in n:
		var x := (float(k) + 0.5) / n * w - w * 0.5
		_tuft(p, at + Vector3(x, 0.24, 0.02), 0.15, (BLOOM[v % BLOOM.size()] as Color).lerp(LEAF[k % 3], 0.35 if k % 2 == 0 else 0.95), k)


static func _ac_lite(p: Piece) -> void:
	p.col = Color(0.55, 0.55, 0.52)
	p.block(PAINT, Vector3(0, 0, 0.24), Vector3(0.86, 0.56, 0.34), 0.0)
	p.col = Color(0.09, 0.09, 0.095)
	for k in 8:
		p.tri(PAINT, [Vector3(-0.13, 0, 0.415), Vector3(-0.13 + cos(TAU * k / 8.0) * 0.2, sin(TAU * k / 8.0) * 0.2, 0.415), Vector3(-0.13 + cos(TAU * (k + 1) / 8.0) * 0.2, sin(TAU * (k + 1) / 8.0) * 0.2, 0.415)],
			[Vector3.BACK, Vector3.BACK, Vector3.BACK], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])


static func _lantern_lite(p: Piece) -> void:
	p.col = IRON
	p.tube(PAINT, [Vector3(0, 0.18, 0.02), Vector3(0, 0.42, 0.2), Vector3(0, 0.27, 0.27)], 0.015, 3)
	p.lathe(PAINT, [Vector2(0.02, 0.29), Vector2(0.15, 0.13)], Vector3(0, 0, 0.27), 5)


static func _pot_lite(p: Piece, v: int) -> void:
	p.col = [Color(1.0, 0.86, 0.76), Color(0.86, 0.72, 0.62), Color(1.1, 1.0, 0.92)][v % 3] * AS_CLAY
	if v % 3 == 1:
		p.lathe(PAINT, [Vector2(0.11, 0), Vector2(0.25, 0.38), Vector2(0.18, 0.64), Vector2(0.1, 0.74), Vector2(0.13, 0.84)], Vector3.ZERO, 7, 0.7)
		return
	p.lathe(PAINT, [Vector2(0.15, 0), Vector2(0.24, 0.34), Vector2(0.27, 0.43), Vector2(0.0, 0.41)], Vector3.ZERO, 7, 0.7)
	for k in 7:
		var a := k * 2.39996
		var y := 0.8 - 1.4 * k / 6.0
		var r := sqrt(maxf(1.0 - y * y, 0.0)) * 0.17
		var c: Color = LEAF[k % 3] * (0.8 + 0.25 * (y + 1.0))
		_tuft(p, Vector3(cos(a) * r, 0.72 + y * 0.17, sin(a) * r), 0.2, c.lerp(BLOOM[v / 3 % 4], 0.3) if v % 3 == 2 else c, k)


static func _barrel_lite(p: Piece) -> void:
	p.col = Color(0.85, 0.74, 0.63) * AS_WOOD
	p.lathe(PAINT, [Vector2(0.23, 0), Vector2(0.285, 0.42), Vector2(0.23, 0.84), Vector2(0.0, 0.82)], Vector3.ZERO, 8, 0.8)


static func _sacks_lite(p: Piece) -> void:
	for s in [[Vector3(-0.2, 0, 0.02), Color(0.42, 0.31, 0.17), 1.0], [Vector3(0.24, 0, 0.0), Color(0.36, 0.26, 0.14), 0.9], [Vector3(0.03, 0.0, 0.26), Color(0.46, 0.35, 0.2), 0.78]]:
		p.col = s[1]
		p.lathe(PAINT, [Vector2(0.21, 0.0), Vector2(0.26, 0.15), Vector2(0.06, 0.45), Vector2(0.09, 0.52)], s[0], 6, 1.0, Vector3(1.05, 1.0, 0.85) * float(s[2]))


static func _basket_lite(p: Piece, v: int) -> void:
	p.col = Color(0.34, 0.21, 0.085)
	p.lathe(PAINT, [Vector2(0.17, 0), Vector2(0.255, 0.24)], Vector3.ZERO, 8)
	p.col = (FRUIT[v % FRUIT.size()] as Color) * 0.95
	p.lathe(PAINT, [Vector2(0.23, 0.22), Vector2(0.0, 0.33)], Vector3.ZERO, 8)


static func _crate_lite(p: Piece, v: int) -> void:
	p.col = Color(1.05, 0.92, 0.75) * AS_PLANK
	for n in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
		var u := Vector3.UP.cross(n)
		var h := 0.28 if absf(n.z) > 0.5 else 0.2
		var at: Vector3 = n * (0.2 if absf(n.z) > 0.5 else 0.28)
		p.flat(PAINT, [at - u * h, at + u * h, at + u * h + Vector3(0, 0.27, 0), at - u * h + Vector3(0, 0.27, 0)], n)
	p.col = (FRUIT[v % FRUIT.size()] as Color) * 0.95
	p.lathe(PAINT, [Vector2(0.27, 0.2), Vector2(0.13, 0.31), Vector2(0.0, 0.33)], Vector3.ZERO, 7, 1.0, Vector3(0.98, 1.0, 0.68))
