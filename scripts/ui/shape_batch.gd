extends RefCounted
## Collects HUD shapes into one triangle list, so a whole overlay costs one draw call instead of one per
## circle, ring or line. It takes the same draw_* calls as a CanvasItem: shapes are merged, textures and text
## are held back and drawn after them by flush(). Nothing shows until flush() is called.

const FEATHER := 1.0      # px of fade on each side of an anti-aliased stroke
const CACHE_MAX := 300    # shape templates kept (same button, same size and colour, every repaint)

var _pts := PackedVector2Array()
var _cols := PackedColorArray()
var _textures: Array = []
var _texts: Array = []
var _cache: Dictionary = {}


func flush(ci: CanvasItem) -> void:
	if not _pts.is_empty():
		RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), PackedInt32Array(), _pts, _cols)
		_pts.clear()
		_cols.clear()
	for args in _textures:
		ci.callv("draw_texture_rect", args)
	for t in _texts:
		ci.callv(t[0], t[1])
	_textures.clear()
	_texts.clear()


func draw_texture_rect(tex: Texture2D, rect: Rect2, tile: bool, modulate := Color.WHITE) -> void:
	_textures.append([tex, rect, tile, modulate])


func draw_string(font: Font, pos: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0,
		font_size := 16, modulate := Color.WHITE) -> void:
	_texts.append(["draw_string", [font, pos, text, align, width, font_size, modulate]])


func draw_string_outline(font: Font, pos: Vector2, text: String, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0,
		font_size := 16, size := 1, modulate := Color.WHITE) -> void:
	_texts.append(["draw_string_outline", [font, pos, text, align, width, font_size, size, modulate]])


func draw_circle(center: Vector2, radius: float, color: Color) -> void:
	var key := [0, radius, color]
	if not _cache.has(key):
		var pts := PackedVector2Array()
		var n := clampi(int(radius), 12, 48)
		for i in n:
			pts.append(Vector2.ZERO)
			pts.append(Vector2.from_angle(TAU * i / n) * radius)
			pts.append(Vector2.from_angle(TAU * (i + 1) / n) * radius)
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(color)
		_keep(key, pts, cols)
	_stamp(key, center)


func draw_arc(center: Vector2, radius: float, start: float, end: float, points: int, color: Color,
		width := -1.0, antialiased := false) -> void:
	var w := width if width > 0.0 else 1.0
	var key := [1, radius, start, end, points, color, w, antialiased]
	if not _cache.has(key):
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var rows := _rows(w, color, antialiased)
		var n := maxi(points, 3)
		for i in n:
			var d0 := Vector2.from_angle(lerpf(start, end, float(i) / n))
			var d1 := Vector2.from_angle(lerpf(start, end, float(i + 1) / n))
			for k in rows.size() - 1:
				var r0: float = radius + rows[k][0]
				var r1: float = radius + rows[k + 1][0]
				_quad(pts, cols, d0 * r0, d1 * r0, d1 * r1, d0 * r1, rows[k][1], rows[k][1], rows[k + 1][1], rows[k + 1][1])
		_keep(key, pts, cols)
	_stamp(key, center)


func draw_line(from: Vector2, to: Vector2, color: Color, width := -1.0, antialiased := false) -> void:
	var key := [2, from, to, color, width, antialiased]
	if not _cache.has(key):
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var w := width if width > 0.0 else 1.0
		var side := (to - from).orthogonal().normalized()
		var rows := _rows(w, color, antialiased)
		for k in rows.size() - 1:
			var a: Vector2 = side * float(rows[k][0])
			var b: Vector2 = side * float(rows[k + 1][0])
			_quad(pts, cols, from + a, to + a, to + b, from + b, rows[k][1], rows[k][1], rows[k + 1][1], rows[k + 1][1])
		_keep(key, pts, cols)
	_add(key)


func draw_polyline(points: PackedVector2Array, color: Color, width := -1.0, antialiased := false) -> void:
	for i in points.size() - 1:
		draw_line(points[i], points[i + 1], color, width, antialiased)


func draw_rect(rect: Rect2, color: Color, filled := true, width := -1.0) -> void:
	var a := rect.position
	var b := rect.end
	if filled:
		_quad(_pts, _cols, a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), color, color, color, color)
		return
	var h := (width if width > 0.0 else 1.0) * 0.5
	draw_rect(Rect2(a.x - h, a.y - h, rect.size.x + h * 2.0, h * 2.0), color)
	draw_rect(Rect2(a.x - h, b.y - h, rect.size.x + h * 2.0, h * 2.0), color)
	draw_rect(Rect2(a.x - h, a.y + h, h * 2.0, rect.size.y - h * 2.0), color)
	draw_rect(Rect2(b.x - h, a.y + h, h * 2.0, rect.size.y - h * 2.0), color)


func draw_colored_polygon(points: PackedVector2Array, color: Color) -> void:
	var key := [3, points, color]
	if not _cache.has(key):
		var pts := PackedVector2Array()
		for i in Geometry2D.triangulate_polygon(points):
			pts.append(points[i])
		var cols := PackedColorArray()
		cols.resize(pts.size())
		cols.fill(color)
		_keep(key, pts, cols)
	_add(key)


## A StyleBoxFlat with the same corner radius and border width all round (the weapon slot boxes).
func draw_style_box(box: StyleBoxFlat, rect: Rect2) -> void:
	var radius := float(box.corner_radius_top_left)
	var border := float(box.border_width_left)
	var key := [4, rect, radius, border, box.bg_color, box.border_color]
	if not _cache.has(key):
		var pts := PackedVector2Array()
		var cols := PackedColorArray()
		var outer := _rounded(rect, radius)
		var inner := _rounded(rect.grow(-border), maxf(radius - border, 0.0))
		var mid := rect.get_center()
		var fill := box.bg_color
		var edge := box.border_color
		for k in outer.size():
			var n := (k + 1) % outer.size()
			pts.append_array(PackedVector2Array([mid, inner[k], inner[n]]))
			cols.append_array(PackedColorArray([fill, fill, fill]))
			if border > 0.0:
				_quad(pts, cols, outer[k], outer[n], inner[n], inner[k], edge, edge, edge, edge)
		_keep(key, pts, cols)
	_add(key)


func _rounded(rect: Rect2, radius: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := minf(radius, minf(rect.size.x, rect.size.y) * 0.5)
	var corners := [rect.end - Vector2(r, r), Vector2(rect.position.x + r, rect.end.y - r),
		rect.position + Vector2(r, r), Vector2(rect.end.x - r, rect.position.y + r)]
	for c in 4:
		for i in 6:
			out.append(corners[c] + Vector2.from_angle(PI * 0.5 * (c + i / 5.0)) * r)
	return out


## Strips across a stroke: [offset from its centre line, colour].
func _rows(width: float, color: Color, antialiased: bool) -> Array:
	if not antialiased:
		return [[-width * 0.5, color], [width * 0.5, color]]
	var h := maxf(width * 0.5 - FEATHER * 0.4, 0.1)
	var clear := Color(color, 0.0)
	return [[-h - FEATHER, clear], [-h, color], [h, color], [h + FEATHER, clear]]


func _quad(pts: PackedVector2Array, cols: PackedColorArray, a: Vector2, b: Vector2, c: Vector2, d: Vector2,
		ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	pts.append(a)
	pts.append(b)
	pts.append(c)
	pts.append(a)
	pts.append(c)
	pts.append(d)
	cols.append(ca)
	cols.append(cb)
	cols.append(cc)
	cols.append(ca)
	cols.append(cc)
	cols.append(cd)


func _keep(key: Array, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if _cache.size() >= CACHE_MAX:
		_cache.clear()   # animated shapes (pulses, progress arcs) would otherwise pile up
	_cache[key] = [pts, cols]


func _stamp(key: Array, at: Vector2) -> void:
	var t: Array = _cache[key]
	_pts.append_array(Transform2D(0.0, at) * (t[0] as PackedVector2Array))
	_cols.append_array(t[1])


func _add(key: Array) -> void:
	var t: Array = _cache[key]
	_pts.append_array(t[0])
	_cols.append_array(t[1])
