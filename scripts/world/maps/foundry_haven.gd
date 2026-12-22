class_name FoundryHaven
extends RefCounted
## Haven-style architecture for the open-air parts of the map: stone-framed arched doorways, striped cloth awnings
## over windows, and tiled roof overhangs with timber rafters. Visual only; everything merges into the shared
## wall batches (a handful of draw calls for the whole set).

## Open-air streets and both sites get the whole set (roof overhangs, arched doors, awnings): the layout's "haven".
## Covered rooms get the stone-framed arched doors only ("haven_doors"): an awning or eave inside a roofed hall
## makes no sense.
const EAVE_DEPTH := 0.6
const STRIPES := [Color(0.93, 0.88, 0.78), Color(0.78, 0.3, 0.22)]


static func applies(area: String) -> bool:
	return FoundryMap.LAYOUT.haven.has(area)


static func doors_only(area: String) -> bool:
	return FoundryMap.LAYOUT.haven_doors.has(area)


## Roof overhang along the top of one wall face (2 m cell).
static func eave(batches: Dictionary, a: Vector3, c: Vector3, n: Vector3) -> void:
	var top := FoundryMap.WALL_HEIGHT
	var mid := (a + c) * 0.5
	var left := n.cross(Vector3.UP)
	var sz := func(along: float, up: float, depth: float) -> Vector3:
		return FoundryDressing._sz(n, along, up, depth)
	if FoundryKit.on():
		FoundryKit.put("eave:%.2f%s" % [EAVE_DEPTH, "" if Settings.quality >= 2 else ":far"], mid + Vector3(0, top, 0), n)
		FoundryKit.put("slab:%.2f" % EAVE_DEPTH, mid + Vector3(0, top, 0), n, true)
		return
	var tiles := FoundryDressing._batch(batches, "eave|roof_tiles")
	FoundryDressing.uv_box(tiles, mid + n * (EAVE_DEPTH * 0.5) + Vector3(0, top + 0.07, 0), sz.call(2.02, 0.14, EAVE_DEPTH), 2.4)
	var wood := FoundryDressing._batch(batches, "eave_rafters|dark_wood")
	for k in 3:
		var off := (k - 1) * 0.62
		FoundryDressing.uv_box(wood, mid + left * off + n * (EAVE_DEPTH * 0.45) + Vector3(0, top - 0.06, 0), sz.call(0.1, 0.12, EAVE_DEPTH * 0.9), 1.0)


## Stone-framed arched doorway with a timber door. Spans one face.
static func arched_door(batches: Dictionary, mid: Vector3, left: Vector3, n: Vector3) -> void:
	if FoundryKit.on():
		FoundryKit.put("door:%d" % int(FoundryDressing._hash01(mid, n, 85) * 3.0), mid, n)
		return
	var stone := FoundryDressing._batch(batches, "arch|stone_blocks")
	var wood := FoundryDressing._batch(batches, "door|dark_wood")
	var r_in := 0.68
	var r_out := 0.94
	var spring := 1.95
	var depth := 0.16
	var seg := 8
	var base := mid + n * 0.02
	for k in seg:
		var a0 := PI * float(k) / seg
		var a1 := PI * float(k + 1) / seg
		var p := func(rad: float, ang: float, d: float) -> Vector3:
			return base + left * (cos(ang) * rad) + Vector3(0, spring + sin(ang) * rad, 0) + n * d
		# front face of the ring
		FoundryDressing.quad(stone, [p.call(r_in, a0, depth), p.call(r_out, a0, depth), p.call(r_out, a1, depth), p.call(r_in, a1, depth)],
			[Vector2(k * 0.3, 0), Vector2(k * 0.3, 0.3), Vector2(k * 0.3 + 0.3, 0.3), Vector2(k * 0.3 + 0.3, 0)], n)
		# reveal (the inside of the arch, so the door sits recessed)
		var mid_ang := (a0 + a1) * 0.5
		var inward := -(left * cos(mid_ang) + Vector3.UP * sin(mid_ang))
		FoundryDressing.quad(stone, [p.call(r_in, a0, depth), p.call(r_in, a1, depth), p.call(r_in, a1, 0.0), p.call(r_in, a0, 0.0)],
			[Vector2(0, 0), Vector2(0.3, 0), Vector2(0.3, 0.16), Vector2(0, 0.16)], inward)
		# timber door: half-disc fan, recessed
		var dc := base + Vector3(0, spring, 0) + n * 0.01
		var q0 := dc + left * (cos(a0) * r_in) + Vector3(0, sin(a0) * r_in, 0)
		var q1 := dc + left * (cos(a1) * r_in) + Vector3(0, sin(a1) * r_in, 0)
		FoundryDressing.quad(wood, [dc, q0, q1, q1], [Vector2(0.5, 0.5), Vector2(cos(a0) * 0.5 + 0.5, 0.5 - sin(a0) * 0.5),
			Vector2(cos(a1) * 0.5 + 0.5, 0.5 - sin(a1) * 0.5), Vector2(cos(a1) * 0.5 + 0.5, 0.5 - sin(a1) * 0.5)], n)
	# door below the spring line + stone jambs
	var d0 := base + n * 0.01
	var lw := left * r_in
	FoundryDressing.quad(wood, [d0 - lw, d0 + lw, d0 + lw + Vector3(0, spring, 0), d0 - lw + Vector3(0, spring, 0)],
		[Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)], n)
	for sgn in [-1.0, 1.0]:
		var jc: Vector3 = base + left * ((r_in + r_out) * 0.5 * sgn) + n * (depth * 0.5) + Vector3(0, spring * 0.5, 0)
		FoundryDressing.uv_box(stone, jc, FoundryDressing._sz(n, r_out - r_in, spring, depth), 1.2)
	# doorstep
	FoundryDressing.uv_box(stone, mid + n * 0.2 + Vector3(0, 0.05, 0), FoundryDressing._sz(n, 1.7, 0.1, 0.4), 1.2)


## Sloped striped cloth awning with a timber front beam, above a window.
static func awning(batches: Dictionary, mid: Vector3, left: Vector3, n: Vector3, y: float, hash: float) -> void:
	if FoundryKit.on():
		FoundryKit.put("awning:%d" % (int(hash * 40.0) % 4), mid + Vector3(0, y + 0.05, 0), n, true)
		return
	var paint := FoundryDressing._batch(batches, "awning|_paint")
	var wood := FoundryDressing._batch(batches, "awning_beam|dark_wood")
	var hw := 1.0
	var out := 1.15
	var drop := 0.38
	var stripes := 6
	var flip := 1 if hash < 0.5 else 0
	for k in stripes:
		var x0 := -hw + 2.0 * hw * float(k) / stripes
		var x1 := -hw + 2.0 * hw * float(k + 1) / stripes
		var col: Color = STRIPES[(k + flip) % 2]
		var p0 := mid + left * x0 + Vector3(0, y, 0) + n * 0.04
		var p1 := mid + left * x1 + Vector3(0, y, 0) + n * 0.04
		var p2 := mid + left * x1 + Vector3(0, y - drop, 0) + n * out
		var p3 := mid + left * x0 + Vector3(0, y - drop, 0) + n * out
		var up_n := (p1 - p0).cross(p3 - p0).normalized()
		if up_n.dot(Vector3.UP + n) < 0.0:
			up_n = -up_n
		_painted_quad(paint, [p0, p1, p2, p3], up_n, col)
	FoundryDressing.uv_box(wood, mid + Vector3(0, y - drop - 0.03, 0) + n * (out + 0.01), FoundryDressing._sz(n, 2.06, 0.07, 0.07), 1.0)
	for sgn in [-1.0, 1.0]:
		FoundryDressing.uv_box(wood, mid + left * (hw * sgn) + Vector3(0, y - drop * 0.5, 0) + n * (out * 0.5), FoundryDressing._sz(n, 0.05, 0.05, out), 1.0)


static func _painted_quad(b: FoundryDressing.Batch, p: Array, n: Vector3, col: Color) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		b.st.set_normal(n)
		b.st.set_color(col)
		b.st.set_uv(Vector2.ZERO)
		b.st.add_vertex(p[i])
	b.count += 1
