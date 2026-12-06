class_name GunSights
extends RefCounted
## The view through each gun's sight when aiming. One look per gun (weapons.json "sight"), all drawn
## by the HUD in code. Every sight places its aim point exactly on `c`, the spot the shot goes to.
##   iron_post  Sidekick   notch and post
##   ghost_ring Hush       aperture ring with glowing tritium dots
##   buckhorn   Hammer     wide U-notch, brass bead, hammer spur
##   micro_dot  Wasp       tiny open window with a red dot
##   holo       Kestrel    wide holographic window, ring-dot reticle
##   acog       Raptor     round magnified tube, amber chevron with drop marks
##   crescent   Leech      hex glass, crimson crescent brackets
##   milidot    Longbow    full scope with duplex posts and mil dots
##   occult     Innate Hunter  ringed scope with a turning rune ring and one pip per bullet

const IDS := ["iron_post", "ghost_ring", "buckhorn", "micro_dot", "holo", "acog", "crescent", "milidot", "occult"]


static func draw(ci: CanvasItem, id: String, c: Vector2, u: float, sz: Vector2, t: float, ammo: int, mag: int) -> void:
	match id:
		"iron_post": _iron_post(ci, c, u, sz)
		"ghost_ring": _ghost_ring(ci, c, u, sz)
		"buckhorn": _buckhorn(ci, c, u, sz)
		"micro_dot": _micro_dot(ci, c, u, sz)
		"holo": _holo(ci, c, u, sz)
		"acog": _acog(ci, c, u, sz)
		"crescent": _crescent(ci, c, u, sz)
		"milidot": _milidot(ci, c, u, sz)
		"occult": _occult(ci, c, u, sz, t, ammo, mag)


# ------------------------------------------------------------------ helpers

const STEEL := Color(0.07, 0.075, 0.085, 0.98)
const EDGE := Color(0.26, 0.28, 0.31, 0.9)
const SKIN := Color(0.84, 0.64, 0.54, 1.0)


static func _glow_dot(ci: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(p, r * 3.2, Color(col, 0.16))
	ci.draw_circle(p, r * 1.9, Color(col, 0.3))
	ci.draw_circle(p, r, col)


static func _slide(ci: CanvasItem, c: Vector2, sz: Vector2, top_y: float, half_top: float, half_bottom: float) -> PackedVector2Array:
	var sl := PackedVector2Array([Vector2(c.x - sz.y * half_bottom, sz.y), Vector2(c.x - sz.y * half_top, top_y),
		Vector2(c.x + sz.y * half_top, top_y), Vector2(c.x + sz.y * half_bottom, sz.y)])
	ci.draw_colored_polygon(sl, STEEL)
	ci.draw_line(sl[1], sl[2], EDGE, 2.0)
	return sl


static func _hands(ci: CanvasItem, c: Vector2, sy: float) -> void:
	for sx in [-1.0, 1.0]:
		var hc := Vector2(c.x + sx * sy * 0.17, sy * 0.99)
		ci.draw_set_transform(hc, sx * 0.35, Vector2(0.8, 1.0))
		ci.draw_circle(Vector2.ZERO, sy * 0.08, SKIN)
		ci.draw_circle(Vector2(0, -sy * 0.03), sy * 0.055, SKIN.lightened(0.06))
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Dark corners around a round lens (scopes).
static func _lens(ci: CanvasItem, c: Vector2, rad: float, sz: Vector2) -> void:
	var col := Color(0, 0, 0, 1)
	ci.draw_rect(Rect2(0, 0, maxf(c.x - rad, 0.0), sz.y), col)
	ci.draw_rect(Rect2(c.x + rad, 0, maxf(sz.x - c.x - rad, 0.0), sz.y), col)
	ci.draw_rect(Rect2(c.x - rad, 0, rad * 2.0, maxf(c.y - rad, 0.0)), col)
	ci.draw_rect(Rect2(c.x - rad, c.y + rad, rad * 2.0, maxf(sz.y - c.y - rad, 0.0)), col)
	var ring_w := rad * 0.6
	ci.draw_arc(c, rad + ring_w * 0.5, 0, TAU, 96, col, ring_w, true)


# ------------------------------------------------------------------ pistols

static func _iron_post(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var pw := sy * 0.011
	var post_top := c.y - pw * 0.5
	var gap := sy * 0.022
	var bw := sy * 0.05
	var bh := sy * 0.05
	var slide_top := post_top + bh * 0.6
	var sl := _slide(ci, c, sz, slide_top, 0.065, 0.13)
	ci.draw_line(sl[1], sl[2], EDGE, 2.0 * u)
	_hands(ci, c, sy)
	ci.draw_rect(Rect2(c.x - gap - bw, post_top, bw, bh), STEEL)
	ci.draw_rect(Rect2(c.x + gap, post_top, bw, bh), STEEL)
	ci.draw_line(Vector2(c.x - gap - bw, post_top), Vector2(c.x - gap, post_top), EDGE, 1.5 * u)
	ci.draw_line(Vector2(c.x + gap, post_top), Vector2(c.x + gap + bw, post_top), EDGE, 1.5 * u)
	ci.draw_rect(Rect2(c.x - pw * 0.5, post_top, pw, bh * 1.1), STEEL)
	ci.draw_circle(c, pw * 0.42, Color(1, 1, 1, 0.95))
	ci.draw_rect(Rect2(0, 0, sz.x, sz.y), Color(0, 0, 0, 0.08))


## Suppressed pistol: a rear ring (ghost ring) around a thin front blade, tritium dots on both.
static func _ghost_ring(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var green := Color(0.4, 1.0, 0.55)
	_slide(ci, c, sz, c.y + sy * 0.035, 0.05, 0.115)
	_hands(ci, c, sy)
	var rr := sy * 0.052
	ci.draw_arc(c, rr, 0, TAU, 48, STEEL, sy * 0.016, true)
	ci.draw_arc(c, rr + sy * 0.009, PI * 1.05, PI * 1.95, 24, EDGE, 1.6 * u, true)
	# rear base the ring stands on
	ci.draw_rect(Rect2(c.x - sy * 0.07, c.y + rr * 0.9, sy * 0.14, sy * 0.03), STEEL)
	# front blade, thin and tall
	ci.draw_rect(Rect2(c.x - sy * 0.004, c.y - sy * 0.002, sy * 0.008, sy * 0.06), STEEL)
	_glow_dot(ci, c, sy * 0.0055, green)
	_glow_dot(ci, c + Vector2(-rr, 0), sy * 0.004, green)
	_glow_dot(ci, c + Vector2(rr, 0), sy * 0.004, green)
	ci.draw_rect(Rect2(0, 0, sz.x, sz.y), Color(0, 0, 0, 0.08))


## Revolver: wide U-notch rear plate, tall blade with a brass bead, hammer spur and cylinder at the bottom.
static func _buckhorn(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var brass := Color(1.0, 0.78, 0.3)
	# barrel rib
	var rib := PackedVector2Array([Vector2(c.x - sy * 0.15, sy), Vector2(c.x - sy * 0.045, c.y + sy * 0.045),
		Vector2(c.x + sy * 0.045, c.y + sy * 0.045), Vector2(c.x + sy * 0.15, sy)])
	ci.draw_colored_polygon(rib, STEEL)
	ci.draw_line(rib[1], rib[2], EDGE, 2.0 * u)
	_hands(ci, c, sy)
	# rear plate with the U cut out
	var top := c.y - sy * 0.012
	var wing := sy * 0.075
	var notch := sy * 0.034
	ci.draw_rect(Rect2(c.x - notch - wing, top, wing, sy * 0.06), STEEL)
	ci.draw_rect(Rect2(c.x + notch, top, wing, sy * 0.06), STEEL)
	ci.draw_rect(Rect2(c.x - notch, top + sy * 0.035, notch * 2.0, sy * 0.025), STEEL)
	ci.draw_arc(Vector2(c.x, top + sy * 0.035), notch, 0, PI, 20, STEEL, sy * 0.012, true)
	ci.draw_line(Vector2(c.x - notch - wing, top), Vector2(c.x - notch, top), EDGE, 1.5 * u)
	ci.draw_line(Vector2(c.x + notch, top), Vector2(c.x + notch + wing, top), EDGE, 1.5 * u)
	# front blade and bead
	ci.draw_rect(Rect2(c.x - sy * 0.009, c.y, sy * 0.018, sy * 0.05), STEEL)
	_glow_dot(ci, c, sy * 0.0085, brass)
	# hammer spur and cylinder edges
	var spur := PackedVector2Array([Vector2(c.x - sy * 0.022, sy), Vector2(c.x - sy * 0.012, sy - sy * 0.09),
		Vector2(c.x + sy * 0.03, sy - sy * 0.12), Vector2(c.x + sy * 0.05, sy - sy * 0.07), Vector2(c.x + sy * 0.022, sy)])
	ci.draw_colored_polygon(spur, STEEL.lightened(0.04))
	ci.draw_line(spur[1], spur[2], EDGE, 1.6 * u)
	ci.draw_rect(Rect2(0, 0, sz.x, sz.y), Color(0, 0, 0, 0.08))


# ------------------------------------------------------------------ SMG and rifles

## Wasp: a very small open window with a red dot; nothing else in the way.
static func _micro_dot(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var red := Color(1.0, 0.18, 0.15)
	var w := sy * 0.3
	var h := sy * 0.2
	var win := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	var bd := sy * 0.022
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = Color(0.05, 0.05, 0.06, 0.97)
	box.set_border_width_all(int(bd))
	box.set_corner_radius_all(int(sy * 0.04))
	box.anti_aliasing_size = 1.5
	ci.draw_style_box(box, win.grow(bd))
	ci.draw_rect(win, Color(0.7, 0.85, 1.0, 0.05))
	# mount below
	var mount := StyleBoxFlat.new()
	mount.bg_color = Color(0.06, 0.06, 0.07, 0.97)
	mount.set_corner_radius_all(int(sy * 0.02))
	ci.draw_style_box(mount, Rect2(Vector2(c.x - w * 0.34, win.end.y + bd * 0.5), Vector2(w * 0.68, sz.y - win.end.y)))
	_glow_dot(ci, c, 2.1 * u, red)


## Kestrel: wide holographic window, thin top and side bars, a ring-dot reticle with a short bar.
static func _holo(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var col := Color(1.0, 0.3, 0.25)
	var w := sy * 0.86
	var h := sy * 0.46
	var win := Rect2(c - Vector2(w, h) * 0.5, Vector2(w, h))
	var bd := sy * 0.05
	var dark := Color(0.05, 0.05, 0.06, 0.97)
	ci.draw_rect(Rect2(win.position.x - bd, win.position.y - bd, w + bd * 2.0, bd), dark)                    # top bar
	ci.draw_rect(Rect2(win.position.x - bd, win.position.y, bd, h + bd), dark)                              # left bar
	ci.draw_rect(Rect2(win.end.x, win.position.y, bd, h + bd), dark)                                          # right bar
	ci.draw_rect(Rect2(win.position.x - bd, win.end.y, w + bd * 2.0, bd), dark)                          # bottom bar
	ci.draw_rect(Rect2(c.x - w * 0.2, win.end.y, w * 0.4, sz.y - win.end.y), dark)                        # mount
	ci.draw_rect(win, Color(0.9, 0.95, 1.0, 0.035))
	ci.draw_line(win.position + Vector2(w * 0.06, h * 0.08), win.position + Vector2(w * 0.3, h * 0.08), Color(1, 1, 1, 0.16), 2.0 * u)
	var r := 20.0 * u
	ci.draw_arc(c, r, 0, TAU, 48, Color(col, 0.22), 5.0 * u, true)
	ci.draw_arc(c, r, 0, TAU, 48, col, 1.8 * u, true)
	ci.draw_line(c + Vector2(-r * 1.9, 0), c + Vector2(-r * 1.15, 0), col, 1.8 * u, true)
	ci.draw_line(c + Vector2(r * 1.15, 0), c + Vector2(r * 1.9, 0), col, 1.8 * u, true)
	_glow_dot(ci, c, 1.6 * u, col)


## Raptor: round magnified tube. Amber chevron with wings, drop marks below, red fibre marker on top.
static func _acog(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var rad := sy * 0.36
	var amber := Color(1.0, 0.72, 0.2)
	_lens(ci, c, rad, sz)
	ci.draw_arc(c, rad, 0, TAU, 96, Color(0.2, 0.22, 0.26, 0.9), 2.5 * u, true)
	ci.draw_arc(c, rad * 0.985, PI * 1.1, PI * 1.5, 20, Color(1, 1, 1, 0.12), 3.0 * u, true)
	# thin horizontal and vertical stadia
	var k := Color(0, 0, 0, 0.85)
	ci.draw_line(Vector2(c.x - rad, c.y), Vector2(c.x - rad * 0.28, c.y), k, 2.0 * u)
	ci.draw_line(Vector2(c.x + rad * 0.28, c.y), Vector2(c.x + rad, c.y), k, 2.0 * u)
	ci.draw_line(Vector2(c.x, c.y + rad * 0.55), Vector2(c.x, c.y + rad), k, 2.0 * u)
	# chevron: tip on the aim point
	var arm := rad * 0.2
	var pts := PackedVector2Array([c + Vector2(-arm, arm * 1.2), c, c + Vector2(arm, arm * 1.2)])
	ci.draw_polyline(pts, Color(amber, 0.3), 7.0 * u, true)
	ci.draw_polyline(pts, amber, 2.6 * u, true)
	# drop marks
	for i in 3:
		var y := c.y + rad * (0.3 + i * 0.13)
		var half := rad * (0.05 + i * 0.015)
		ci.draw_line(Vector2(c.x - half, y), Vector2(c.x + half, y), amber, 1.8 * u, true)
	# red fibre marker on the rim
	var top := Vector2(c.x, c.y - rad * 0.93)
	ci.draw_colored_polygon(PackedVector2Array([top + Vector2(-7 * u, -3 * u), top + Vector2(7 * u, -3 * u), top + Vector2(0, 10 * u)]), Color(1.0, 0.15, 0.1))
	_glow_dot(ci, top + Vector2(0, 2 * u), 1.5 * u, Color(1.0, 0.3, 0.2))


## Leech: hex-cut glass, crimson crescent brackets round the dot.
static func _crescent(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var sy := sz.y
	var crim := Color(1.0, 0.2, 0.38)
	var rx := sy * 0.38
	var ry := sy * 0.27
	var dark := Color(0.06, 0.04, 0.06, 0.99)
	# the window is a flattened hexagon; everything outside it is the dark housing
	var hex := PackedVector2Array([c + Vector2(-rx, 0), c + Vector2(-rx * 0.55, -ry), c + Vector2(rx * 0.55, -ry),
		c + Vector2(rx, 0), c + Vector2(rx * 0.55, ry), c + Vector2(-rx * 0.55, ry)])
	ci.draw_rect(Rect2(0, 0, sz.x, maxf(c.y - ry, 0.0)), dark)
	ci.draw_rect(Rect2(0, c.y + ry, sz.x, maxf(sz.y - c.y - ry, 0.0)), dark)
	ci.draw_rect(Rect2(0, c.y - ry, maxf(c.x - rx, 0.0), ry * 2.0), dark)
	ci.draw_rect(Rect2(c.x + rx, c.y - ry, maxf(sz.x - c.x - rx, 0.0), ry * 2.0), dark)
	# four corner wedges between the bounding box and the hexagon
	for sx in [-1.0, 1.0]:
		for sy2 in [-1.0, 1.0]:
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(sx * rx, sy2 * ry), c + Vector2(sx * rx * 0.55, sy2 * ry), c + Vector2(sx * rx, 0)]), dark)
	ci.draw_polyline(hex + PackedVector2Array([hex[0]]), Color(crim, 0.6), 2.4 * u, true)
	# crescent brackets
	var r := 24.0 * u
	ci.draw_arc(c, r, PI * 0.78, PI * 1.22, 14, Color(crim, 0.28), 6.0 * u, true)
	ci.draw_arc(c, r, -PI * 0.22, PI * 0.22, 14, Color(crim, 0.28), 6.0 * u, true)
	ci.draw_arc(c, r, PI * 0.78, PI * 1.22, 14, crim, 2.4 * u, true)
	ci.draw_arc(c, r, -PI * 0.22, PI * 0.22, 14, crim, 2.4 * u, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-4 * u, r * 0.95), c + Vector2(4 * u, r * 0.95), c + Vector2(0, r * 0.95 + 7 * u)]), crim)
	_glow_dot(ci, c, 1.6 * u, crim)


# ------------------------------------------------------------------ scopes

## Longbow: full-size lens, hairline cross with thick duplex posts and mil dots.
static func _milidot(ci: CanvasItem, c: Vector2, u: float, sz: Vector2) -> void:
	var rad := sz.y * 0.47
	var k := Color(0, 0, 0, 0.92)
	_lens(ci, c, rad, sz)
	ci.draw_arc(c, rad * 0.99, 0, TAU, 96, Color(0.15, 0.2, 0.3, 0.7), 3.0 * u, true)
	ci.draw_arc(c, rad * 0.97, PI * 1.05, PI * 1.45, 24, Color(0.7, 0.85, 1.0, 0.16), 4.0 * u, true)   # glare on the glass
	# hairlines across the whole lens, thick duplex posts on the outer part
	ci.draw_line(Vector2(c.x - rad, c.y), Vector2(c.x + rad, c.y), k, 1.2 * u)
	ci.draw_line(Vector2(c.x, c.y - rad), Vector2(c.x, c.y + rad), k, 1.2 * u)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		ci.draw_line(c + d * rad * 0.52, c + d * rad, k, 5.0 * u)
	# mil dots every tenth of the radius (a top post is the only one left out, as on a real duplex)
	for i in range(1, 5):
		var o := rad * 0.1 * i
		for d in [Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT, Vector2.UP]:
			ci.draw_circle(c + d * o, 2.1 * u, k)
	ci.draw_circle(c, 1.7 * u, Color(1.0, 0.2, 0.2))


## Innate Hunter: green-lit rune scope. A dashed ring turns slowly, a star marks the centre, one pip per bullet left.
static func _occult(ci: CanvasItem, c: Vector2, u: float, sz: Vector2, t: float, ammo: int, mag: int) -> void:
	var rad := sz.y * 0.47
	var g := Color(0.45, 1.0, 0.62)
	_lens(ci, c, rad, sz)
	ci.draw_arc(c, rad * 0.985, 0, TAU, 96, Color(g, 0.28), 3.0 * u, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-rad, 0), c + Vector2(0, -rad), c + Vector2(rad, 0), c + Vector2(0, rad)]), Color(g, 0.0))
	# turning dashed ring
	var dashes := 28
	var r2 := rad * 0.82
	for i in dashes:
		var a := TAU * i / dashes + t * 0.25
		ci.draw_arc(c, r2, a, a + TAU / dashes * 0.5, 4, Color(g, 0.55), 2.4 * u, true)
	# runes: four small marks at the compass points, counter-rotating
	for i in 4:
		var a := TAU * i / 4.0 - t * 0.12
		var p := c + Vector2(cos(a), sin(a)) * rad * 0.7
		ci.draw_line(p + Vector2(-4 * u, -4 * u), p + Vector2(4 * u, 4 * u), Color(g, 0.8), 1.8 * u, true)
		ci.draw_line(p + Vector2(4 * u, -4 * u), p + Vector2(-4 * u, 4 * u), Color(g, 0.8), 1.8 * u, true)
	# cross with an open centre
	var gap := rad * 0.07
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		ci.draw_line(c + d * gap, c + d * rad * 0.62, Color(g, 0.9), 1.6 * u, true)
	# four-pointed star on the aim point
	var s := rad * 0.045
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 1.6), c + Vector2(s * 0.5, -s * 0.5), c + Vector2(s * 1.6, 0), c + Vector2(s * 0.5, s * 0.5),
		c + Vector2(0, s * 1.6), c + Vector2(-s * 0.5, s * 0.5), c + Vector2(-s * 1.6, 0), c + Vector2(-s * 0.5, -s * 0.5)]), Color(1.0, 0.25, 0.25, 0.95))
	# ammo pips under the aim point
	for i in mag:
		var x := c.x + (i - (mag - 1) * 0.5) * 14.0 * u
		var p2 := Vector2(x, c.y + rad * 0.5)
		if i < ammo:
			_glow_dot(ci, p2, 3.2 * u, g)
		else:
			ci.draw_arc(p2, 3.2 * u, 0, TAU, 12, Color(g, 0.35), 1.2 * u, true)
