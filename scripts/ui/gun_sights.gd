class_name GunSights
extends RefCounted
## What each gun shows when you aim (weapons.json "sight"). The sights themselves are real models on the guns
## ("optic", tools/props/make_sights.py); this draws the light inside them, exactly on `c`, the spot the shot
## goes to. Sniper scopes fill the screen and are drawn whole.
##   iron_post  Sidekick   notch, post and three white dots (all on the model)
##   ghost_ring Hush       peep ring with glowing tritium lamps
##   buckhorn   Hammer     curled horns, brass bead (all on the model)
##   micro_dot  Wasp       small round tube, red dot
##   delta      Hornet     three-sided window, orange triangle
##   holo       Kestrel    hooded box, red ring and dot
##   acog       Raptor     short scope, amber chevron with drop marks
##   visor      Falcon     wide display, cyan brackets and a magazine bar
##   breach     Boar       big ghost ring, circle as wide as the pellets spread
##   flak       Rhino      anti-aircraft web, red cross-dot
##   crescent   Leech      six-sided glass, crimson crescents
##   milidot    Longbow    full scope with duplex posts and mil dots
##   ranger     Heron      electronic scope, blue horseshoe and holdover tree
##   occult     Innate Hunter  ringed scope with a turning rune ring and one pip per bullet

const IDS := ["iron_post", "ghost_ring", "buckhorn", "micro_dot", "delta", "holo", "acog", "visor", "breach", "flak", "crescent",
	"milidot", "ranger", "occult"]


## cone: how wide the shots spread, in pixels.
static func draw(ci: CanvasItem, id: String, c: Vector2, u: float, sz: Vector2, t: float, ammo: int, mag: int, cone := 0.0) -> void:
	match id:
		"iron_post", "buckhorn": pass                 # nothing to light up: the dots are on the gun
		"ghost_ring": _ghost_ring(ci, c, u)
		"micro_dot": _micro_dot(ci, c, u)
		"delta": _delta(ci, c, u)
		"holo": _holo(ci, c, u)
		"acog": _acog(ci, c, u)
		"visor": _visor(ci, c, u, ammo, mag)
		"breach": _breach(ci, c, u, cone)
		"flak": _flak(ci, c, u)
		"crescent": _crescent(ci, c, u)
		"milidot": _milidot(ci, c, u, sz)
		"ranger": _ranger(ci, c, u, sz, ammo, mag)
		"occult": _occult(ci, c, u, sz, t, ammo, mag)


# ------------------------------------------------------------------ helpers

static func _glow_dot(ci: CanvasItem, p: Vector2, r: float, col: Color) -> void:
	ci.draw_circle(p, r * 3.2, Color(col, 0.16))
	ci.draw_circle(p, r * 1.9, Color(col, 0.3))
	ci.draw_circle(p, r, col)


## Dark corners around a round lens (scopes).
static func _lens(ci: CanvasItem, c: Vector2, rad: float, sz: Vector2) -> void:
	var col := Color(0, 0, 0, 1)
	ci.draw_rect(Rect2(0, 0, maxf(c.x - rad, 0.0), sz.y), col)
	ci.draw_rect(Rect2(c.x + rad, 0, maxf(sz.x - c.x - rad, 0.0), sz.y), col)
	ci.draw_rect(Rect2(c.x - rad, 0, rad * 2.0, maxf(c.y - rad, 0.0)), col)
	ci.draw_rect(Rect2(c.x - rad, c.y + rad, rad * 2.0, maxf(sz.y - c.y - rad, 0.0)), col)
	var ring_w := rad * 0.6
	ci.draw_arc(c, rad + ring_w * 0.5, 0, TAU, 96, col, ring_w, true)


# ------------------------------------------------------------------ sights on the gun (only the light is drawn here)

## Hush: the front lamp glows a little wider.
static func _ghost_ring(ci: CanvasItem, c: Vector2, u: float) -> void:
	_glow_dot(ci, c, 1.7 * u, Color(0.4, 1.0, 0.55))


## Wasp: one small red dot.
static func _micro_dot(ci: CanvasItem, c: Vector2, u: float) -> void:
	_glow_dot(ci, c, 2.2 * u, Color(1.0, 0.18, 0.15))


## Hornet: a hollow orange triangle with its tip on the aim point.
static func _delta(ci: CanvasItem, c: Vector2, u: float) -> void:
	var col := Color(1.0, 0.55, 0.12)
	var t := PackedVector2Array([c, c + Vector2(11, 18) * u, c + Vector2(-11, 18) * u, c])
	ci.draw_polyline(t, Color(col, 0.25), 5.0 * u, true)
	ci.draw_polyline(t, col, 1.8 * u, true)
	ci.draw_circle(c, 1.5 * u, Color(1.0, 0.85, 0.5))


## Kestrel: a ring with four ticks and a dot.
static func _holo(ci: CanvasItem, c: Vector2, u: float) -> void:
	var col := Color(1.0, 0.3, 0.25)
	var r := 17.0 * u
	ci.draw_arc(c, r, 0, TAU, 48, Color(col, 0.22), 4.5 * u, true)
	ci.draw_arc(c, r, 0, TAU, 48, col, 1.6 * u, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		ci.draw_line(c + d * r * 1.0, c + d * r * 1.4, col, 1.8 * u, true)
	_glow_dot(ci, c, 1.5 * u, col)


## Raptor: amber chevron, drop marks below it, etched black side lines.
static func _acog(ci: CanvasItem, c: Vector2, u: float) -> void:
	var amber := Color(1.0, 0.72, 0.2)
	var k := Color(0, 0, 0, 0.75)
	for sx in [-1.0, 1.0]:
		ci.draw_line(c + Vector2(sx * 22 * u, 0), c + Vector2(sx * 48 * u, 0), k, 1.6 * u)
	var pts := PackedVector2Array([c + Vector2(-9, 11) * u, c, c + Vector2(9, 11) * u])
	ci.draw_polyline(pts, Color(amber, 0.3), 6.0 * u, true)
	ci.draw_polyline(pts, amber, 2.4 * u, true)
	ci.draw_line(c + Vector2(0, 15 * u), c + Vector2(0, 46 * u), k, 1.4 * u)
	for i in 3:
		var y := (22.0 + i * 9.0) * u
		var half := (7.0 - i * 1.6) * u
		ci.draw_line(c + Vector2(-half, y), c + Vector2(half, y), amber, 1.6 * u, true)


## Falcon: battle display. Corner brackets, a dot, a level line and the magazine as a bar.
static func _visor(ci: CanvasItem, c: Vector2, u: float, ammo: int, mag: int) -> void:
	var col := Color(0.4, 0.9, 1.0)
	var w := 26.0 * u
	var h := 17.0 * u
	var l := 7.0 * u
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := c + Vector2(sx * w, sy * h)
			ci.draw_polyline(PackedVector2Array([p - Vector2(sx * l, 0), p, p - Vector2(0, sy * l)]), Color(col, 0.95), 1.8 * u, true)
		ci.draw_line(c + Vector2(sx * 34 * u, 0), c + Vector2(sx * 62 * u, 0), Color(col, 0.6), 1.4 * u)
		for i in 3:
			ci.draw_line(c + Vector2(sx * (40 + i * 9) * u, -3 * u), c + Vector2(sx * (40 + i * 9) * u, 3 * u), Color(col, 0.6), 1.2 * u)
	_glow_dot(ci, c, 1.7 * u, col)
	var full := clampf(float(ammo) / maxf(mag, 1.0), 0.0, 1.0)
	var bar := Rect2(c + Vector2(-w, h + 7 * u), Vector2(w * 2.0, 3.0 * u))
	ci.draw_rect(bar, Color(col, 0.2))
	ci.draw_rect(Rect2(bar.position, Vector2(bar.size.x * full, bar.size.y)), Color(1.0, 0.4, 0.3) if full < 0.26 else col)


## Boar: a broken ring as wide as the pellets really spread.
static func _breach(ci: CanvasItem, c: Vector2, u: float, cone: float) -> void:
	var col := Color(1.0, 0.6, 0.2)
	var r := maxf(cone, 12.0 * u)
	for i in 4:
		var a := PI * 0.25 + i * PI * 0.5
		ci.draw_arc(c, r, a - 0.55, a + 0.55, 14, Color(col, 0.22), 5.0 * u, true)
		ci.draw_arc(c, r, a - 0.55, a + 0.55, 14, col, 2.0 * u, true)
	_glow_dot(ci, c, 1.8 * u, col)


## Rhino: a red cross-dot in the middle of the iron web.
static func _flak(ci: CanvasItem, c: Vector2, u: float) -> void:
	var col := Color(1.0, 0.24, 0.16)
	for d in [Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		ci.draw_line(c + d * 6 * u, c + d * 15 * u, col, 2.0 * u, true)
	_glow_dot(ci, c, 2.0 * u, col)


## Leech: crimson crescents round the dot, a drop below.
static func _crescent(ci: CanvasItem, c: Vector2, u: float) -> void:
	var crim := Color(1.0, 0.2, 0.38)
	var r := 19.0 * u
	for m in [0.0, PI]:
		ci.draw_arc(c, r, m - PI * 0.24, m + PI * 0.24, 14, Color(crim, 0.28), 6.0 * u, true)
		ci.draw_arc(c, r, m - PI * 0.24, m + PI * 0.24, 14, crim, 2.4 * u, true)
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


## Heron: electronic marksman scope. Blue horseshoe and a holdover tree in a soft-cornered window with a data strip.
static func _ranger(ci: CanvasItem, c: Vector2, u: float, sz: Vector2, ammo: int, mag: int) -> void:
	var h := sz.y * 0.43
	var w := h * 1.32
	var win := Rect2(c - Vector2(w, h), Vector2(w, h) * 2.0)
	var blk := Color(0, 0, 0, 1)
	ci.draw_rect(Rect2(0, 0, sz.x, maxf(win.position.y, 0.0)), blk)
	ci.draw_rect(Rect2(0, win.end.y, sz.x, maxf(sz.y - win.end.y, 0.0)), blk)
	ci.draw_rect(Rect2(0, win.position.y, maxf(win.position.x, 0.0), win.size.y), blk)
	ci.draw_rect(Rect2(win.end.x, win.position.y, maxf(sz.x - win.end.x, 0.0), win.size.y), blk)
	var cut := h * 0.34
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			var p := c + Vector2(sx * w, sy * h)
			ci.draw_colored_polygon(PackedVector2Array([p, p - Vector2(sx * cut, 0), p - Vector2(0, sy * cut)]), blk)
	var blue := Color(0.35, 0.78, 1.0)
	var oct := PackedVector2Array([c + Vector2(-w + cut, -h), c + Vector2(w - cut, -h), c + Vector2(w, -h + cut), c + Vector2(w, h - cut),
		c + Vector2(w - cut, h), c + Vector2(-w + cut, h), c + Vector2(-w, h - cut), c + Vector2(-w, -h + cut), c + Vector2(-w + cut, -h)])
	ci.draw_polyline(oct, Color(blue, 0.35), 3.0 * u, true)
	# horseshoe, centre dot, side lines
	var r := h * 0.11
	ci.draw_arc(c, r, PI * 0.78, PI * 2.22, 40, Color(blue, 0.25), 6.0 * u, true)
	ci.draw_arc(c, r, PI * 0.78, PI * 2.22, 40, blue, 2.2 * u, true)
	_glow_dot(ci, c, 1.6 * u, Color(1.0, 0.3, 0.25))
	var k := Color(0, 0, 0, 0.85)
	for sx in [-1.0, 1.0]:
		ci.draw_line(c + Vector2(sx * r * 1.5, 0), c + Vector2(sx * w * 0.6, 0), k, 1.3 * u)
		ci.draw_line(c + Vector2(sx * w * 0.6, 0), c + Vector2(sx * w, 0), k, 4.0 * u)
	# holdover tree
	ci.draw_line(c + Vector2(0, r * 1.3), c + Vector2(0, h * 0.72), k, 1.3 * u)
	for i in 5:
		var y := r * 1.9 + i * h * 0.105
		var half := h * (0.035 + i * 0.022)
		ci.draw_line(c + Vector2(-half, y), c + Vector2(half, y), Color(blue, 0.95), 1.5 * u, true)
		for sx in [-1.0, 1.0]:
			ci.draw_circle(c + Vector2(sx * (half + 6 * u), y), 1.3 * u, Color(blue, 0.7))
	# bullets left, along the bottom edge
	for i in mag:
		var q := c + Vector2((i - (mag - 1) * 0.5) * 22 * u - 8 * u, h * 0.86)
		ci.draw_rect(Rect2(q, Vector2(16, 5) * u), blue if i < ammo else Color(blue, 0.2))
