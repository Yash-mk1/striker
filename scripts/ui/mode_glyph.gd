class_name ModeGlyph
extends Control
## The little drawing of a game mode (play card, mode picker): a bolt, crossed sights, a flame, a skull, an open book.
## Also the header's gear, the shop's crate and the Core Bits currency.

var id := "":
	set(v):
		id = v
		queue_redraw()
var color := Color.WHITE:
	set(v):
		color = v
		queue_redraw()


func _init(mode := "", col := Color.WHITE) -> void:
	id = mode
	color = col
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var s := minf(size.x, size.y) * 0.5
	var w := maxf(s * 0.09, 1.5)
	match id:
		"swiftplay":
			draw_colored_polygon(_pts(c, s, [0.18, -0.95, -0.52, 0.12, -0.04, 0.12, -0.2, 0.95, 0.54, -0.2, 0.06, -0.2]), color)
		"standard":
			draw_arc(c, s * 0.66, 0, TAU, 40, color, w, true)
			draw_arc(c, s * 0.24, 0, TAU, 24, color, w, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				draw_line(c + d * s * 0.46, c + d * s * 0.95, color, w * 1.2, true)
		"blitz":
			draw_colored_polygon(_pts(c, s, [0.05, -0.95, 0.42, -0.35, 0.62, 0.2, 0.42, 0.75, 0.0, 0.92, -0.42, 0.75, -0.62, 0.25, -0.45, -0.2, -0.2, 0.05, -0.15, -0.5]), color)
			draw_colored_polygon(_pts(c, s, [0.05, 0.02, 0.28, 0.42, 0.2, 0.72, 0.0, 0.8, -0.2, 0.72, -0.26, 0.42]), Color(color.lightened(0.6), color.a))
		"deathmatch":
			draw_circle(c + Vector2(0, -s * 0.16), s * 0.66, color)
			draw_rect(Rect2(c + Vector2(-s * 0.36, s * 0.3), Vector2(s * 0.72, s * 0.5)), color)
			var dark := Color(0.05, 0.06, 0.08, color.a)
			draw_circle(c + Vector2(-s * 0.26, -s * 0.1), s * 0.18, dark)
			draw_circle(c + Vector2(s * 0.26, -s * 0.1), s * 0.18, dark)
			draw_colored_polygon(_pts(c, s, [0.0, 0.1, 0.1, 0.32, -0.1, 0.32]), dark)
			for k in 3:
				draw_line(c + Vector2((k - 1) * s * 0.2, s * 0.5), c + Vector2((k - 1) * s * 0.2, s * 0.82), dark, w * 0.8)
		"basics":
			draw_polyline(_pts(c, s, [0.0, -0.45, -0.35, -0.66, -0.9, -0.6, -0.9, 0.55, -0.35, 0.5, 0.0, 0.7, 0.35, 0.5, 0.9, 0.55, 0.9, -0.6, 0.35, -0.66, 0.0, -0.45, 0.0, 0.7]), color, w * 1.1, true)
			for y in [-0.25, 0.0, 0.25]:
				draw_line(c + Vector2(-0.68, y) * s, c + Vector2(-0.24, y + 0.02) * s, Color(color, color.a * 0.6), w * 0.8, true)
				draw_line(c + Vector2(0.24, y + 0.02) * s, c + Vector2(0.68, y) * s, Color(color, color.a * 0.6), w * 0.8, true)
		"crate":
			var line := maxf(s * 0.15, 1.8)
			draw_polyline(_pts(c, s, [-0.88, -0.2, -0.62, -0.78, 0.62, -0.78, 0.88, -0.2, -0.88, -0.2]), color, line, true)
			draw_polyline(_pts(c, s, [-0.78, -0.2, -0.78, 0.76, 0.78, 0.76, 0.78, -0.2]), color, line, true)
			draw_rect(Rect2(c + Vector2(-0.17, -0.34) * s, Vector2(0.34, 0.46) * s), color)
		"corebit":                      # a Core Bit: a hexagonal cell with a bright core
			var hex := func(k: float) -> PackedVector2Array:
				var o := PackedVector2Array()
				for i in 7:
					o.append(c + Vector2.from_angle(TAU * i / 6.0 - PI / 2.0) * s * k)
				return o
			draw_colored_polygon(hex.call(0.98).slice(0, 6), color)
			draw_colored_polygon(hex.call(0.72).slice(0, 6), Color(0.2, 0.11, 0.02, color.a))
			draw_colored_polygon(hex.call(0.46).slice(0, 6), color.lightened(0.45))
		"gear":
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				draw_line(c + d * s * 0.5, c + d * s * 0.86, color, s * 0.26, true)
			draw_arc(c, s * 0.46, 0, TAU, 32, color, s * 0.24, true)


func _pts(c: Vector2, s: float, xy: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, xy.size(), 2):
		out.append(c + Vector2(xy[i], xy[i + 1]) * s)
	return out
