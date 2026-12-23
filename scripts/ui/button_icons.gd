class_name ButtonIcons
extends RefCounted
## Line icons for the touch buttons, drawn with plain shapes so they stay sharp at any size and need no
## texture: a bullet to fire, a scope to aim, arrows to jump and crouch, three bullets in a circular arrow
## to reload, a cart to buy, a list for the scoreboard, pause bars for the menu, the Core to use.
## Returns false for a button that has no icon (it keeps its text).


static func draw(ci: CanvasItem, id: String, c: Vector2, r: float, col: Color) -> bool:
	var s := r * 0.5          # icon half-size
	var w := maxf(r * 0.075, 1.5)   # stroke
	match id:
		"fire", "fire2":
			_bullet(ci, c + Vector2(0, s * 0.05), s * 1.05, col)
		"ads":
			ci.draw_arc(c, s * 0.72, 0, TAU, 32, col, w, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				ci.draw_line(c + d * s * 0.32, c + d * s * 1.0, col, w, true)
			ci.draw_circle(c, w * 0.9, col)
		"jump":
			_chevron(ci, c + Vector2(0, -s * 0.15), s * 0.6, -1.0, col, w * 1.2)
			_chevron(ci, c + Vector2(0, s * 0.3), s * 0.6, -1.0, Color(col, col.a * 0.55), w * 1.2)
			ci.draw_line(c + Vector2(-s * 0.6, s * 0.75), c + Vector2(s * 0.6, s * 0.75), col, w, true)
		"crouch":
			_chevron(ci, c + Vector2(0, -s * 0.35), s * 0.6, 1.0, Color(col, col.a * 0.55), w * 1.2)
			_chevron(ci, c + Vector2(0, s * 0.1), s * 0.6, 1.0, col, w * 1.2)
			ci.draw_line(c + Vector2(-s * 0.6, s * 0.6), c + Vector2(s * 0.6, s * 0.6), col, w * 1.3, true)
		"reload":
			# Three bullets standing in a circular arrow (a bigger icon: the button is small).
			s = r * 0.62
			for k in 3:
				_bullet(ci, c + Vector2((k - 1) * s * 0.33, s * 0.04), s * 0.86, col, 0.15)
			ci.draw_arc(c, s * 0.98, deg_to_rad(-60.0), deg_to_rad(230.0), 36, col, w, true)
			var tip := c + Vector2.from_angle(deg_to_rad(-60.0)) * s * 0.98
			var t1 := tip + Vector2(-s * 0.32, -s * 0.06)
			var t2 := tip + Vector2(-s * 0.02, s * 0.32)
			ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(s * 0.12, -s * 0.12), t1, t2]), col)
		"buy":
			# A shopping cart.
			var pts := PackedVector2Array([c + Vector2(-s * 0.95, -s * 0.6), c + Vector2(-s * 0.65, -s * 0.6),
				c + Vector2(-s * 0.35, s * 0.3), c + Vector2(s * 0.65, s * 0.3), c + Vector2(s * 0.85, -s * 0.35),
				c + Vector2(-s * 0.55, -s * 0.35)])
			ci.draw_polyline(pts, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.45, -s * 0.02), c + Vector2(s * 0.75, -s * 0.02), Color(col, col.a * 0.6), w * 0.8, true)
			ci.draw_circle(c + Vector2(-s * 0.2, s * 0.62), s * 0.13, col)
			ci.draw_circle(c + Vector2(s * 0.5, s * 0.62), s * 0.13, col)
		"drop":
			# A gun with an arrow to the floor.
			ci.draw_rect(Rect2(c + Vector2(-s * 0.95, -s * 0.75), Vector2(s * 1.9, s * 0.34)), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.95, -s * 0.5), Vector2(s * 0.42, s * 0.62)), col)
			ci.draw_line(c + Vector2(s * 0.28, -s * 0.22), c + Vector2(s * 0.28, s * 0.62), col, w * 1.2, true)
			_chevron(ci, c + Vector2(s * 0.28, s * 0.5), s * 0.36, 1.0, col, w * 1.2)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.92), c + Vector2(s * 0.95, s * 0.92), col, w, true)
		"comms":
			# Comms: a speech bubble with a ping diamond inside.
			var bub := PackedVector2Array()
			for k in 25:
				bub.append(c + Vector2(cos(TAU * k / 24.0) * s * 0.82, sin(TAU * k / 24.0) * s * 0.62 - s * 0.08))
			ci.draw_polyline(bub, col, w, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.32, s * 0.44), c + Vector2(-s * 0.05, s * 0.5),
				c + Vector2(-s * 0.45, s * 0.85)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.42), c + Vector2(s * 0.24, -s * 0.08),
				c + Vector2(0, s * 0.26), c + Vector2(-s * 0.24, -s * 0.08)]), col)
		"score":
			# Scoreboard: three rows, each a dot and a bar.
			for k in 3:
				var y := (k - 1) * s * 0.5
				ci.draw_circle(c + Vector2(-s * 0.62, y), s * 0.11, col)
				ci.draw_line(c + Vector2(-s * 0.36, y), c + Vector2(s * (0.75 - k * 0.15), y), col, w * 1.1, true)
		"menu":
			for k in [-1, 1]:
				ci.draw_rect(Rect2(c + Vector2(k * s * 0.3 - s * 0.13, -s * 0.5), Vector2(s * 0.26, s)), col)
		"use":
			# The Core: a hexagon cell with a lit heart, the thing you plant, defuse or the orb you take.
			var hexa := PackedVector2Array()
			for k in 7:
				hexa.append(c + Vector2.from_angle(TAU * k / 6.0 + PI / 6.0) * s * 0.78)
			ci.draw_polyline(hexa, col, w * 1.2, true)
			var inner := PackedVector2Array()
			for k in 6:
				inner.append(c + Vector2.from_angle(TAU * k / 6.0 + PI / 6.0) * s * 0.36)
			ci.draw_colored_polygon(inner, col)
		_:
			return false
	return true


## A cartridge pointing up: casing, a rim line and a rounded tip. len = full height.
static func _bullet(ci: CanvasItem, c: Vector2, len: float, col: Color, width_k := 0.18) -> void:
	var hw := len * width_k
	var top := c.y - len * 0.5
	var bottom := c.y + len * 0.5
	var shoulder := top + len * 0.38
	var pts := PackedVector2Array()
	pts.append(Vector2(c.x - hw, bottom))
	pts.append(Vector2(c.x - hw, shoulder))
	for k in 9:
		var a := PI + PI * k / 8.0
		pts.append(Vector2(c.x + cos(a) * hw, shoulder + sin(a) * (shoulder - top)))
	pts.append(Vector2(c.x + hw, bottom))
	ci.draw_colored_polygon(pts, col)
	# Line where the bullet meets the casing, and the casing rim.
	var gap := Color(0, 0, 0, col.a * 0.55)
	ci.draw_line(Vector2(c.x - hw, shoulder + len * 0.08), Vector2(c.x + hw, shoulder + len * 0.08), gap, maxf(len * 0.04, 1.0))
	ci.draw_line(Vector2(c.x - hw * 1.15, bottom - len * 0.06), Vector2(c.x + hw * 1.15, bottom - len * 0.06), col, maxf(len * 0.06, 1.0))


## A V-shaped arrow head: dir -1 points up, +1 points down.
static func _chevron(ci: CanvasItem, c: Vector2, half: float, dir: float, col: Color, w: float) -> void:
	var tip := c + Vector2(0, dir * half * 0.45)
	ci.draw_polyline(PackedVector2Array([c + Vector2(-half, -dir * half * 0.45), tip, c + Vector2(half, -dir * half * 0.45)]),
		col, w, true)
