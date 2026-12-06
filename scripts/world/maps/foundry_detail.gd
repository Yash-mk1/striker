class_name FoundryDetail
extends RefCounted
## Detail pass for Foundry (visual only: no collision, nothing here changes gameplay).
## Everything is merged per material, so the whole pass is ~20 draw calls:
##  - soft contact shadows along every wall base and around every crate (fake ambient occlusion)
##  - wall grime, rain streaks, cracks, plaster loss, posters; floor dirt, cracks, leaves, worn lanes, manholes,
##    mosaic medallions on both sites
##  - pilasters with bases and capitals, drain pipes, wall units, hanging signs, striped awnings
##  - upper storeys, cornices, eaves, chimneys and antennas above the 5 m walls (no shadows: lighting stays as is)
##  - bunting across the open streets, detailed crates / stone blocks, small clutter on low cover
##  - a few drifting dust motes in the sunlit sites
## Textures come from tools/art/make_map_decals.py.

const DIR := "res://assets/textures/decals/"
const PAINT := [Color(0.16, 0.52, 0.56), Color(0.8, 0.27, 0.22), Color(0.92, 0.74, 0.3), Color(0.24, 0.38, 0.66),
	Color(0.3, 0.55, 0.32), Color(0.9, 0.86, 0.76), Color(0.85, 0.5, 0.2)]
const DARK := Color(0.2, 0.21, 0.24)
const WALL_TOP := 4.55            # where the plaster ends and the cornice starts (see FoundryDressing)
const STOREY_H := [0.0, 8.4, 11.4]

static var _mats: Dictionary = {}


static func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var m: BaseMaterial3D
	match key:
		"ao":
			m = StandardMaterial3D.new()
			m.albedo_texture = load(DIR + "ao_edge.png")
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.texture_repeat = false
		"wdec", "fdec", "mosaic_a", "mosaic_b":
			m = StandardMaterial3D.new()
			var f: String = {"wdec": "wall_decals.png", "fdec": "floor_decals.png", "mosaic_a": "mosaic_a.png", "mosaic_b": "mosaic_b.png"}[key]
			m.albedo_texture = load(DIR + f)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.95
			m.texture_repeat = false
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		"_paint":
			m = StandardMaterial3D.new()
			m.vertex_color_use_as_albedo = true
			m.roughness = 0.78
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_:
			return null
	_mats[key] = m
	return m


# ------------------------------------------------------------------ helpers

static func _b(b: Dictionary, key: String) -> FoundryDressing.Batch:
	return FoundryDressing._batch(b, key)


static func _hash(a: Vector3, n: Vector3, salt: int) -> float:
	return FoundryDressing._hash01(a, n, salt)


static func _cell_hash(x: float, z: float, salt: int) -> float:
	return FoundryDressing._hash01(Vector3(x, 0, z), Vector3.UP, salt)


static func _color(batch: FoundryDressing.Batch, c: Color) -> void:
	batch.st.set_color(c)


## Box with a bottom face too (eaves, cornices: seen from below).
static func _box_full(batch: FoundryDressing.Batch, center: Vector3, size: Vector3, tile: float) -> void:
	FoundryDressing.uv_box(batch, center, size, tile)
	var h := size * 0.5
	var y := center.y - h.y
	var p := [Vector3(center.x - h.x, y, center.z - h.z), Vector3(center.x + h.x, y, center.z - h.z),
		Vector3(center.x + h.x, y, center.z + h.z), Vector3(center.x - h.x, y, center.z + h.z)]
	var uv := []
	for q in p:
		uv.append(Vector2((q as Vector3).x / tile, (q as Vector3).z / tile))
	FoundryDressing.quad(batch, p, uv, Vector3.DOWN)


## Textured quad from an atlas (2 rows, `cols` columns). `ax` and `ay` are half-extent vectors.
static func _decal(batch: FoundryDressing.Batch, centre: Vector3, ax: Vector3, ay: Vector3, cell: int, cols: int, n: Vector3) -> void:
	var cx := cell % cols
	var cy := cell / cols
	var e := 0.004
	var u0 := float(cx) / cols + e
	var u1 := float(cx + 1) / cols - e
	var v0 := float(cy) / 2.0 + e
	var v1 := float(cy + 1) / 2.0 - e
	FoundryDressing.quad(batch, [centre - ax - ay, centre + ax - ay, centre + ax + ay, centre - ax + ay],
		[Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)], n)


static func _tri(batch: FoundryDressing.Batch, p0: Vector3, p1: Vector3, p2: Vector3, col: Color) -> void:
	var n := (p1 - p0).cross(p2 - p0).normalized()
	batch.st.set_color(col)
	for p in [p0, p1, p2]:
		batch.st.set_normal(n)
		batch.st.set_uv(Vector2.ZERO)
		batch.st.add_vertex(p)
	batch.count += 1


## Wall-face and floor-cell scan, same grid as FoundryDressing.
static func _scan() -> Dictionary:
	var cell := FoundryMap.CELL
	var b0 := FoundryMap.BOUNDS
	var nx := int(b0.size.x / cell)
	var nz := int(b0.size.y / cell)
	var walk := func(i: int, j: int) -> bool:
		if i < 0 or j < 0 or i >= nx or j >= nz:
			return false
		return FoundryMap.is_walkable_point(b0.position.x + (i + 0.5) * cell, b0.position.y + (j + 0.5) * cell)
	var faces := []
	var cells := []
	for j in nz:
		for i in nx:
			if not walk.call(i, j):
				continue
			var x0 := b0.position.x + i * cell
			var z0 := b0.position.y + j * cell
			var x1 := x0 + cell
			var z1 := z0 + cell
			var area := FoundryDressing.area_of(x0 + cell * 0.5, z0 + cell * 0.5)
			if area == "":
				continue
			cells.append([Vector3(x0 + cell * 0.5, 0, z0 + cell * 0.5), area])
			if not walk.call(i - 1, j):
				faces.append([area, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(1, 0, 0)])
			if not walk.call(i + 1, j):
				faces.append([area, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(-1, 0, 0)])
			if not walk.call(i, j - 1):
				faces.append([area, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(0, 0, 1)])
			if not walk.call(i, j + 1):
				faces.append([area, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(0, 0, -1)])
	return {"faces": faces, "cells": cells}


# ------------------------------------------------------------------ build

static func build(map: FoundryMap, root: Node3D) -> Dictionary:
	var q := Settings.quality
	var b := {}
	var detail := Node3D.new()
	detail.name = "Detail"
	root.add_child(detail)
	var scan := _scan()
	for f in scan.faces:
		_face(b, f[0], f[1], f[2], f[3], q)
	_floor(b, scan.cells, q)
	_covers(b, q)
	if q >= 1:
		_bunting(b)
	_commit(b, detail)
	if q >= 1:
		_motes(detail)
	return {"quads": _count(b)}


static func _count(b: Dictionary) -> int:
	var n := 0
	for k in b:
		n += (b[k] as FoundryDressing.Batch).count
	return n


static func _commit(b: Dictionary, parent: Node3D) -> void:
	for key in b:
		var batch: FoundryDressing.Batch = b[key]
		if batch.count == 0:
			continue
		var k := str(key)
		var id := k.split("|")[1]
		if not (id.begins_with("_") or id in ["ao", "wdec", "fdec", "mosaic_a", "mosaic_b"]):
			batch.st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = "detail__" + k.replace("|", "__")
		mi.mesh = batch.st.commit()
		var custom := _mat(id)
		mi.material_override = custom if custom != null else FoundryDressing.material(id)
		var decal := id in ["ao", "wdec", "fdec", "mosaic_a", "mosaic_b"]
		if decal or k.begins_with("upper") or k.begins_with("bunting") or k.begins_with("awning") or k.begins_with("sign"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)


# ------------------------------------------------------------------ wall faces

static func _face(b: Dictionary, area: String, a: Vector3, c: Vector3, n: Vector3, q: int) -> void:
	var along := (c - a).normalized()
	var left := n.cross(Vector3.UP)
	var mid := (a + c) * 0.5
	var up := Vector3.UP
	var ca := a.x if absf(along.x) > 0.5 else a.z
	var cc := c.x if absf(along.x) > 0.5 else c.z
	var lo := a if ca <= cc else c
	var coord := minf(ca, cc)
	var ci := int(floor(coord / 2.0 + 0.001))
	var faced := FoundryMap.ROOFED.has(area)

	# --- contact shadow: floor strip + the first metre of wall
	var ao := _b(b, "ao|ao")
	FoundryDressing.quad(ao, [a + up * 0.012, c + up * 0.012, c + n * 1.1 + up * 0.012, a + n * 1.1 + up * 0.012],
		[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
	FoundryDressing.quad(ao, [a + n * 0.006, c + n * 0.006, c + n * 0.006 + up * 1.5, a + n * 0.006 + up * 1.5],
		[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], n)
	if area == "courtyard":      # the library keeps its bookshelf walls: no decoration on top of them, just the storeys above
		_storey(b, area, a, c, n, mid, left, lo, ci)
		return
	if q < 1:
		return

	var has_window := _hash(a, n, 1) < 0.39
	var has_lantern := _hash(a, n, 7) < (0.24 if faced else 0.1)

	# --- pilasters every 8 m, with base and capital
	var pilaster := ci % 4 == 0
	if pilaster:
		var pb := _b(b, "pil|stone_blocks")
		var pc := lo + n * 0.14
		FoundryDressing.uv_box(pb, pc + up * 2.15, FoundryDressing._sz(n, 0.5, 4.3, 0.28), 1.4)
		_box_full(pb, lo + n * 0.2 + up * 4.4, FoundryDressing._sz(n, 0.74, 0.22, 0.4), 1.4)
		_box_full(pb, lo + n * 0.19 + up * 0.15, FoundryDressing._sz(n, 0.7, 0.3, 0.38), 1.4)

	# --- wall decals
	var wd := _b(b, "wdec|wdec")
	var jit := (_hash(a, n, 30) - 0.5) * 0.2
	var m2 := mid + left * jit
	var rd := _hash(a, n, 21)
	if rd < 0.2:
		_decal(wd, m2 + n * 0.012 + up * (WALL_TOP - 1.7), left * 0.75, up * 1.7, 0, 4, n)
	elif rd < 0.32:
		_decal(wd, m2 + n * 0.014 + up * 0.8, left * 1.0, up * 0.8, 1, 4, n)
	if _hash(a, n, 22) < 0.16:
		_decal(wd, m2 + n * 0.016 + up * (WALL_TOP - 0.8), left * 1.0, up * 0.8, 4, 4, n)
	if _hash(a, n, 24) < 0.12:
		_decal(wd, m2 + n * 0.018 + up * 2.6, left * 1.0, up * 0.9, 5, 4, n)
	if not has_window:
		var rf := _hash(a, n, 23)
		if rf < 0.12:
			_decal(wd, m2 + n * 0.02 + up * 2.2, left * 0.65, up * 0.65, 2, 4, n)
		elif rf < 0.2:
			_decal(wd, m2 + n * 0.02 + up * 1.95, left * 0.42, up * 0.58, 6, 4, n)
		elif rf < 0.3:
			_decal(wd, m2 + n * 0.02 + up * 2.4, left * 0.8, up * 0.8, 3, 4, n)

	# --- drain pipe, wall unit, hanging sign, awning (never on top of a window or a lantern)
	if not pilaster and _hash(a, n, 26) < 0.09:
		var dp := _b(b, "pipe|_paint")
		_color(dp, DARK)
		var pp := a + along * 0.14 + n * 0.07
		FoundryDressing.uv_box(dp, pp + up * 2.3, Vector3(0.1, 4.6, 0.1) if absf(n.x) > 0.5 else Vector3(0.1, 4.6, 0.1), 1.0)
		for y in [0.6, 2.4, 4.2]:
			FoundryDressing.uv_box(dp, pp + up * y, FoundryDressing._sz(n, 0.18, 0.08, 0.14), 1.0)
	if not has_window:
		if _hash(a, n, 27) < 0.07:
			var ac := _b(b, "unit|_paint")
			_color(ac, Color(0.78, 0.78, 0.8))
			FoundryDressing.uv_box(ac, mid + n * 0.25 + up * 3.7, FoundryDressing._sz(n, 0.9, 0.55, 0.46), 1.0)
			_color(ac, DARK)
			FoundryDressing.uv_box(ac, mid + n * 0.49 + up * 3.7, FoundryDressing._sz(n, 0.7, 0.36, 0.03), 1.0)
			FoundryDressing.uv_box(ac, mid + n * 0.12 + up * 3.35, FoundryDressing._sz(n, 0.08, 0.3, 0.1), 1.0)
		elif _hash(a, n, 28) < 0.06 and not has_lantern:
			var sg := _b(b, "sign|_paint")
			_color(sg, DARK)
			FoundryDressing.uv_box(sg, mid + n * 0.45 + up * 3.55, FoundryDressing._sz(n, 0.05, 0.05, 0.9), 1.0)
			_color(sg, PAINT[int(_hash(a, n, 29) * PAINT.size()) % PAINT.size()])
			FoundryDressing.uv_box(sg, mid + n * 0.7 + up * 3.15, FoundryDressing._sz(n, 0.06, 0.5, 0.5), 1.0)
		elif _hash(a, n, 25) < 0.11 and not faced and not has_lantern:
			_awning(b, mid, n, left, int(_hash(a, n, 31) * PAINT.size()) % PAINT.size())

	# --- upper storey (visual only, no shadows)
	_storey(b, area, a, c, n, mid, left, lo, ci)


static func _awning(b: Dictionary, mid: Vector3, n: Vector3, left: Vector3, col_i: int) -> void:
	var aw := _b(b, "awning|_paint")
	var c1: Color = PAINT[col_i]
	var c2 := Color(0.93, 0.9, 0.82)
	var hw := 0.9
	var stripes := 4
	var sw := hw * 2.0 / stripes
	for k in stripes:
		var x0 := -hw + k * sw
		var x1 := x0 + sw
		var col := c1 if k % 2 == 0 else c2
		var p := [mid + left * x0 + n * 0.04 + Vector3(0, 3.45, 0), mid + left * x1 + n * 0.04 + Vector3(0, 3.45, 0),
			mid + left * x1 + n * 1.45 + Vector3(0, 2.85, 0), mid + left * x0 + n * 1.45 + Vector3(0, 2.85, 0)]
		var nn: Vector3 = ((p[1] as Vector3) - (p[0] as Vector3)).cross((p[3] as Vector3) - (p[0] as Vector3)).normalized()
		if nn.y < 0.0:
			nn = -nn
		aw.st.set_color(col)
		FoundryDressing.quad(aw, p, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], nn)
		# valance hanging off the front edge
		var v := [mid + left * x0 + n * 1.45 + Vector3(0, 2.85, 0), mid + left * x1 + n * 1.45 + Vector3(0, 2.85, 0),
			mid + left * x1 + n * 1.45 + Vector3(0, 2.62, 0), mid + left * x0 + n * 1.45 + Vector3(0, 2.62, 0)]
		aw.st.set_color(col)
		FoundryDressing.quad(aw, v, [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], n)
	_color(aw, DARK)
	FoundryDressing.uv_box(aw, mid + n * 1.45 + Vector3(0, 2.86, 0), FoundryDressing._sz(n, hw * 2.0 + 0.06, 0.05, 0.05), 1.0)
	for s in [-1.0, 1.0]:
		FoundryDressing.uv_box(aw, mid + left * (hw * s) + n * 0.75 + Vector3(0, 3.15, 0), FoundryDressing._sz(n, 0.04, 0.04, 1.5), 1.0)


## Region-coherent upper storeys: faces in the same 10 m block get the same height, so the walls read as
## buildings of different heights instead of one constant parapet.
static func _storey(b: Dictionary, area: String, a: Vector3, c: Vector3, n: Vector3, mid: Vector3, left: Vector3, lo: Vector3, ci: int) -> void:
	var r := _cell_hash(floorf(mid.x / 10.0), floorf(mid.z / 10.0), 77)
	var lvl := 0 if r < 0.3 else (1 if r < 0.75 else 2)
	if lvl == 0:
		return
	var top: float = STOREY_H[lvl]
	var tex: String = FoundryDressing.WALL[area]
	var tile: float = FoundryDressing.TILE[tex]
	var ub := _b(b, "upper|" + tex)
	var hgt := top - 5.0
	FoundryDressing.uv_box(ub, mid - n * 0.45 + Vector3(0, 5.0 + hgt * 0.5, 0), FoundryDressing._sz(n, 2.004, hgt, 0.9), tile)
	# windows: one row on every storey, shuttered and with sills
	var rows := [5.95] if lvl == 1 else [5.95, 8.75]
	for y0 in rows:
		var rw := _hash(a, n, 40 + int(y0))
		if rw < 0.72:
			FoundryDressing._window_quad(b, Vector3(mid.x, 0, mid.z), left, n, int(_hash(a, n, 41) * 3.0), 1.1, y0, 1.7)
	# string course under the roof, then the eave with a visible underside
	var tb := _b(b, "uroof|stucco_cream")
	_box_full(tb, mid + n * 0.1 + Vector3(0, top - 0.25, 0), FoundryDressing._sz(n, 2.004, 0.5, 0.22), 3.0)
	var rb := _b(b, "uroof|roof_tiles")
	_box_full(rb, mid - n * 0.25 + Vector3(0, top + 0.16, 0), FoundryDressing._sz(n, 2.004, 0.32, 1.35), 2.4)
	# rooftop clutter
	if ci % 4 == 2 and _hash(a, n, 50) < 0.6:
		var kind := int(_hash(a, n, 51) * 3.0)
		var cb := _b(b, "uroof|stucco_terracotta")
		var base := mid - n * 0.5 + Vector3(0, top + 0.32, 0)
		if kind == 0:     # chimney with a clay pot
			FoundryDressing.uv_box(cb, base + Vector3(0, 0.8, 0), Vector3(0.8, 1.6, 0.8), 3.0)
			_box_full(_b(b, "uroof|roof_tiles"), base + Vector3(0, 1.7, 0), Vector3(1.0, 0.16, 1.0), 2.4)
		elif kind == 1:   # antenna
			var an := _b(b, "sign|_paint")
			_color(an, DARK)
			FoundryDressing.uv_box(an, base + Vector3(0, 1.3, 0), Vector3(0.05, 2.6, 0.05), 1.0)
			FoundryDressing.uv_box(an, base + Vector3(0, 2.1, 0), FoundryDressing._sz(n, 0.9, 0.04, 0.04), 1.0)
			FoundryDressing.uv_box(an, base + Vector3(0, 1.7, 0), FoundryDressing._sz(n, 0.6, 0.04, 0.04), 1.0)
		else:             # roof hatch / skylight
			FoundryDressing.uv_box(cb, base + Vector3(0, 0.35, 0), Vector3(1.4, 0.7, 1.2), 3.0)
			_box_full(_b(b, "uroof|roof_tiles"), base + Vector3(0, 0.76, 0), Vector3(1.6, 0.14, 1.4), 2.4)


# ------------------------------------------------------------------ floors

static func _floor(b: Dictionary, cells: Array, q: int) -> void:
	if q < 1:
		return
	var fd := _b(b, "fdec|fdec")
	for entry in cells:
		var p: Vector3 = entry[0]
		var area: String = entry[1]
		var h1 := _cell_hash(p.x, p.z, 61)
		var rot := _cell_hash(p.x, p.z, 62) * TAU
		var ax := Vector3(cos(rot), 0, sin(rot))
		var az := Vector3(-sin(rot), 0, cos(rot))
		var big := 0.9 + _cell_hash(p.x, p.z, 63) * 0.8
		if h1 < 0.07:
			_decal(fd, p + Vector3(0, 0.014, 0), ax * big, az * big, 0, 4, Vector3.UP)
		elif h1 < 0.12:
			_decal(fd, p + Vector3(0, 0.016, 0), ax * 1.2, az * 1.2, 1, 4, Vector3.UP)
		elif h1 < 0.15:
			_decal(fd, p + Vector3(0, 0.012, 0), ax * 1.0, az * 1.0, 2, 4, Vector3.UP)
		elif h1 < 0.2 and area not in ["courtyard", "atk_spawn", "def_spawn"]:
			_decal(fd, p + Vector3(0, 0.018, 0), ax * 1.1, az * 1.1, 4, 4, Vector3.UP)
		# worn foot lane down the middle of the long streets
		if area in ["a_main", "b_main", "mid_s", "mid_n"]:
			var r: Array = FoundryMap.AREAS[area]
			var cx := (float(r[0]) + float(r[1])) * 0.5
			if absf(p.x - cx) < 1.0:
				_decal(fd, Vector3(cx, 0.011, p.z), Vector3(1.9, 0, 0), Vector3(0, 0, 1.0), 5, 4, Vector3.UP)
	# manhole covers
	for m in [Vector2(0, 28), Vector2(0, -28), Vector2(-31, 14), Vector2(31, 14), Vector2(-8, 40), Vector2(8, 40), Vector2(-14, -33), Vector2(14, -33)]:
		_decal(fd, Vector3(m.x, 0.02, m.y), Vector3(0.6, 0, 0), Vector3(0, 0, 0.6), 3, 4, Vector3.UP)
	# mosaic medallions on the sites
	for site in [["mosaic_a", Vector3(-32.5, 0.022, -17.0)], ["mosaic_b", Vector3(32.5, 0.022, -17.0)]]:
		var mb := _b(b, "mos_%s|%s" % [site[0], site[0]])
		var c: Vector3 = site[1]
		FoundryDressing.quad(mb, [c + Vector3(-4, 0, -4), c + Vector3(4, 0, -4), c + Vector3(4, 0, 4), c + Vector3(-4, 0, 4)],
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)], Vector3.UP)


# ------------------------------------------------------------------ cover

static func _covers(b: Dictionary, q: int) -> void:
	var i := 0
	for c in FoundryMap.COVER:
		i += 1
		if FoundryMap.is_statue_cover(c):
			continue
		var pos := Vector3(c[0], 0, c[1])
		var sz := Vector3(c[2], c[3], c[4])
		# contact shadow on the floor around the box
		var ao := _b(b, "ao|ao")
		var s := 0.75
		var hx := sz.x * 0.5
		var hz := sz.z * 0.5
		var y := 0.013
		FoundryDressing.quad(ao, [pos + Vector3(-hx, y, -hz), pos + Vector3(hx, y, -hz), pos + Vector3(hx, y, -hz - s), pos + Vector3(-hx, y, -hz - s)],
			[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
		FoundryDressing.quad(ao, [pos + Vector3(-hx, y, hz), pos + Vector3(hx, y, hz), pos + Vector3(hx, y, hz + s), pos + Vector3(-hx, y, hz + s)],
			[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
		FoundryDressing.quad(ao, [pos + Vector3(-hx, y, -hz), pos + Vector3(-hx, y, hz), pos + Vector3(-hx - s, y, hz), pos + Vector3(-hx - s, y, -hz)],
			[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
		FoundryDressing.quad(ao, [pos + Vector3(hx, y, -hz), pos + Vector3(hx, y, hz), pos + Vector3(hx + s, y, hz), pos + Vector3(hx + s, y, -hz)],
			[Vector2(0, 0), Vector2(0, 1), Vector2(1, 1), Vector2(1, 0)], Vector3.UP)
		if q < 1:
			continue
		var tex := FoundryDressing.cover_texture(c)
		var area := FoundryDressing.area_of(float(c[0]), float(c[1]))
		var tall := sz.y >= 2.5
		var dd := _b(b, "cvr|_paint")
		match tex:
			"wood_planks":       # crate: corner posts, top and bottom rails, a cross brace on the big ones
				_color(dd, Color(0.36, 0.25, 0.15))
				for sx in [-1.0, 1.0]:
					for sz2 in [-1.0, 1.0]:
						FoundryDressing.uv_box(dd, pos + Vector3(sx * (hx - 0.03), sz.y * 0.5, sz2 * (hz - 0.03)), Vector3(0.14, sz.y + 0.04, 0.14), 1.0)
				for yy in [0.07, sz.y - 0.05]:
					FoundryDressing.uv_box(dd, pos + Vector3(0, yy, 0), Vector3(sz.x + 0.04, 0.1, sz.z + 0.04), 1.0)
				if sz.y > 1.3:
					FoundryDressing.uv_box(dd, pos + Vector3(0, sz.y * 0.5, 0), Vector3(sz.x + 0.04, 0.09, sz.z + 0.04), 1.0)
				_color(dd, Color(0.5, 0.52, 0.55))     # steel corner caps
				for sx in [-1.0, 1.0]:
					for sz2 in [-1.0, 1.0]:
						FoundryDressing.uv_box(dd, pos + Vector3(sx * (hx - 0.03), sz.y + 0.01, sz2 * (hz - 0.03)), Vector3(0.18, 0.04, 0.18), 1.0)
			"stone_blocks":      # capstone and plinth
				var sb := _b(b, "cvs|stone_blocks")
				_box_full(sb, pos + Vector3(0, sz.y + 0.04, 0), Vector3(sz.x + 0.16, 0.1, sz.z + 0.16), 1.6)
				_box_full(sb, pos + Vector3(0, 0.09, 0), Vector3(sz.x + 0.1, 0.18, sz.z + 0.1), 1.6)
			"dark_wood":
				if area != "courtyard":
					_color(dd, Color(0.74, 0.56, 0.24))      # brass trim
					FoundryDressing.uv_box(dd, pos + Vector3(0, sz.y - 0.03, 0), Vector3(sz.x + 0.03, 0.05, sz.z + 0.03), 1.0)
					FoundryDressing.uv_box(dd, pos + Vector3(0, 0.1, 0), Vector3(sz.x + 0.03, 0.05, sz.z + 0.03), 1.0)
				else:
					_color(dd, Color(0.74, 0.56, 0.24))
					FoundryDressing.uv_box(dd, pos + Vector3(0, sz.y - 0.03, 0), Vector3(sz.x + 0.03, 0.05, sz.z + 0.03), 1.0)
		# small clutter on top of low cover
		if not tall and sz.y < 1.7 and area != "courtyard" and sz.x >= 1.2:
			var k := i % 3
			var top := pos + Vector3(0, sz.y, 0)
			if k == 0 or k == 1:
				var pb := _b(b, "pots|terracotta_tiles")
				FoundryDressing.uv_box(pb, top + Vector3(0.0, 0.18, 0.0), Vector3(0.34, 0.36, 0.34), 0.5)
				var fb := _b(b, "foliage|_foliage")
				FoundryDressing._ico(fb, top + Vector3(0, 0.55, 0), 0.3, Color(0.12, 0.5, 0.16))
				FoundryDressing._ico(fb, top + Vector3(0.08, 0.82, 0.04), 0.2, Color(0.2, 0.62, 0.2))


# ------------------------------------------------------------------ bunting

static func _bunting(b: Dictionary) -> void:
	var lines := []
	for z in [14.0, 24.0, 30.0]:
		lines.append([Vector3(-36, 4.5, z), Vector3(-26, 4.5, z)])
		lines.append([Vector3(26, 4.5, z), Vector3(36, 4.5, z)])
	for z in [16.0, 26.0, -16.0, -24.0]:
		lines.append([Vector3(-4, 4.55, z), Vector3(4, 4.55, z)])
	for z in [-14.0, -22.0]:
		lines.append([Vector3(-42, 4.5, z), Vector3(-22, 4.5, z)])
		lines.append([Vector3(22, 4.5, z), Vector3(42, 4.5, z)])
	var bt := _b(b, "bunting|_paint")
	var k := 0
	for ln in lines:
		var p0: Vector3 = ln[0]
		var p1: Vector3 = ln[1]
		var d := p1 - p0
		var length := d.length()
		var dir := d / length
		var sag := 0.05 * length
		var segs := int(length / 0.65)
		var last := p0
		for i in range(1, segs + 1):
			var t := float(i) / segs
			var pt := p0.lerp(p1, t) + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0)
			_color(bt, Color(0.2, 0.18, 0.18))
			var side := Vector3(-dir.z, 0, dir.x)
			FoundryDressing.quad(bt, [last, pt, pt + Vector3(0, 0.035, 0), last + Vector3(0, 0.035, 0)], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], side)
			FoundryDressing.quad(bt, [last - side * 0.02, pt - side * 0.02, pt + side * 0.02, last + side * 0.02], [Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO], Vector3.UP)
			if i % 1 == 0 and i < segs:
				var col: Color = PAINT[(k + i) % PAINT.size()]
				var half := dir * 0.17
				_tri(bt, pt - half, pt + half, pt + Vector3(0, -0.4, 0), col)
			last = pt
		k += 2


# ------------------------------------------------------------------ dust motes in the sun

static func _motes(parent: Node3D) -> void:
	for spec in [[Vector3(-32, 2.5, -17), Vector3(9, 2.5, 8)], [Vector3(32, 2.5, -17), Vector3(9, 2.5, 8)], [Vector3(0, 2.5, 0), Vector3(8, 2.5, 8)]]:
		var em := Vfx.emitter(parent, {"tex": Vfx.tex("soft"), "amount": 36 if Settings.quality >= 2 else 20, "life": 9.0, "size": Vector2(0.07, 0.07),
			"shape": "box", "extents": spec[1], "dir": Vector3(0.4, 0.2, 0.2), "spread": 180.0, "vel": Vector2(0.03, 0.12),
			"gravity": Vector3(0.02, 0.01, 0.0), "scale": Vector2(0.6, 1.4),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.95, 0.8, 0.0)], [0.25, Color(1.0, 0.95, 0.8, 0.55)], [0.75, Color(1.0, 0.95, 0.8, 0.5)], [1.0, Color(1.0, 0.95, 0.8, 0.0)]]),
			"pos": spec[0]})
		em.preprocess = 8.0
