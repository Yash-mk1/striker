class_name Crosshair
extends RefCounted
## Draws the hip crosshair in the player's chosen style (Settings > Crosshair). Used by the HUD and by the
## live preview in Settings, so what you set is exactly what you get.

const COLORS: Array[Color] = [Color(0.4, 1.0, 0.75), Color(1, 1, 1), Color(1, 0.95, 0.3), Color(0.35, 0.9, 1.0),
	Color(1, 0.45, 0.85), Color(1, 0.3, 0.3), Color(0.45, 1.0, 0.3)]
const COLOR_NAMES: Array[String] = ["Mint", "White", "Yellow", "Cyan", "Pink", "Red", "Green"]
const STYLE_NAMES: Array[String] = ["Dynamic cross", "Fixed cross", "Dot", "Circle"]


static func color() -> Color:
	return COLORS[clampi(Settings.crosshair_color, 0, COLORS.size() - 1)]


## `spread_px`: how far the gun's current spread reaches on screen (the dynamic cross and circle open with it).
static func draw(ci: CanvasItem, c: Vector2, u: float, spread_px: float) -> void:
	var col := color()
	col.a = 0.95
	var out := Color(0, 0, 0, 0.6)
	var th := Settings.crosshair_thickness * u
	var ow := 2.0 * u if Settings.crosshair_outline else 0.0
	var rest := Settings.crosshair_gap * u
	match Settings.crosshair_style:
		2:   # dot
			if ow > 0.0:
				ci.draw_circle(c, th + ow * 0.5, out)
			ci.draw_circle(c, th, col)
			return
		3:   # circle that opens with the spread
			var r := clampf(maxf(spread_px, rest + 6.0 * u), 6.0 * u, 140.0 * u)
			if ow > 0.0:
				ci.draw_arc(c, r, 0, TAU, 40, out, th + ow, true)
			ci.draw_arc(c, r, 0, TAU, 40, col, th, true)
		_:   # cross: dynamic opens with the spread, fixed stays at its gap
			var gap := clampf(maxf(spread_px, rest), rest, 140.0 * u) if Settings.crosshair_style == 0 else rest
			var len := 7.0 * u * Settings.crosshair_size
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				var a: Vector2 = c + d * gap
				var b: Vector2 = c + d * (gap + len)
				if ow > 0.0:
					ci.draw_line(a - d * ow * 0.5, b + d * ow * 0.5, out, th + ow)
				ci.draw_line(a, b, col, th)
	if Settings.crosshair_dot:
		if ow > 0.0:
			ci.draw_circle(c, maxf(th * 0.7, 1.4 * u) + ow * 0.5, out)
		ci.draw_circle(c, maxf(th * 0.7, 1.4 * u), col)
