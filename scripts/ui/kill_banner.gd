class_name KillBanner
extends RefCounted
## Kill banner: a round badge with a skull that pops up when you kill an enemy.
## Headshot kills get a gold ring and a bullet piercing the skull. Position and size come from
## the button layout (Settings > Edit button layout), default on the left side of the screen.

const ID := "kill_banner"
const DEFAULT_ANCHOR := Vector2(0.507, 0.58)
const RADIUS := 46.0          # reference pixels at 720p
const SHOW_TIME := 1.8

const BG := Color(0.07, 0.08, 0.11, 0.92)
const RED := Color(1.0, 0.3, 0.27)
const GOLD := Color(1.0, 0.8, 0.3)
const BONE := Color(0.95, 0.93, 0.88)
const SOCKET := Color(0.07, 0.08, 0.11)
const BRASS := Color(0.9, 0.68, 0.3)
const COPPER := Color(0.85, 0.45, 0.25)


## [anchor (0..1 of screen), size scale] from the saved layout.
static func placement() -> Array:
	var o: Array = Settings.button_layout.get(ID, [])
	if o.size() == 3:
		return [Vector2(float(o[0]), float(o[1])), float(o[2])]
	return [DEFAULT_ANCHOR, 1.0]


## Draws the badge at `c` with radius `r`. `pop` 0..1 (0 = just appeared), `alpha` fade,
## `count` kills this round (shown as pips).
static func draw_badge(ci: CanvasItem, c: Vector2, r: float, headshot: bool, alpha := 1.0, count := 1, pop := 1.0) -> void:
	var s := r * (1.0 + 0.35 * (1.0 - clampf(pop, 0.0, 1.0)))
	var ring := (GOLD if headshot else RED)
	var a := func(col: Color) -> Color: return Color(col, col.a * alpha)
	# Disc, ring and target ticks
	ci.draw_circle(c, s, a.call(BG))
	ci.draw_arc(c, s, 0, TAU, 64, a.call(ring), maxf(s * 0.07, 2.0), true)
	ci.draw_arc(c, s * 0.84, 0, TAU, 64, a.call(Color(ring, 0.35)), maxf(s * 0.025, 1.0), true)
	for i in 8:
		var ang := TAU * i / 8.0 + PI / 8.0
		var d := Vector2(cos(ang), sin(ang))
		ci.draw_line(c + d * s * 0.88, c + d * s * 1.0, a.call(ring), maxf(s * 0.04, 1.5), true)
	# Skull
	var u := s / 46.0
	var head_c := c + Vector2(0, -6) * u
	ci.draw_circle(head_c, 21.0 * u, a.call(BONE))
	var jaw := PackedVector2Array([c + Vector2(-13, 8) * u, c + Vector2(13, 8) * u, c + Vector2(11, 22) * u,
		c + Vector2(-11, 22) * u])
	ci.draw_colored_polygon(jaw, a.call(BONE))
	ci.draw_circle(c + Vector2(-12, 7) * u, 7.0 * u, a.call(BONE))       # cheekbones
	ci.draw_circle(c + Vector2(12, 7) * u, 7.0 * u, a.call(BONE))
	ci.draw_circle(c + Vector2(-8.5, -3) * u, 6.2 * u, a.call(SOCKET))    # eye sockets
	ci.draw_circle(c + Vector2(8.5, -3) * u, 6.2 * u, a.call(SOCKET))
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, 3) * u, c + Vector2(-3.5, 10) * u, c + Vector2(3.5, 10) * u]),
		a.call(SOCKET))                                                   # nose
	for tx in [-6.0, -2.0, 2.0, 6.0]:                                     # teeth
		ci.draw_line(c + Vector2(tx, 14) * u, c + Vector2(tx, 21) * u, a.call(SOCKET), maxf(1.2 * u, 1.0), true)
	ci.draw_line(c + Vector2(-10, 14) * u, c + Vector2(10, 14) * u, a.call(SOCKET), maxf(1.0 * u, 1.0), true)
	if headshot:
		_draw_bullet(ci, c, u, a)
	# Kills this round
	if count > 1:
		var n := mini(count, 5)
		for i in n:
			var px := c + Vector2((i - (n - 1) * 0.5) * 11.0, 0) * u + Vector2(0, s + 10.0 * u)
			ci.draw_circle(px, 3.6 * u, a.call(ring))


## Headshot: a bullet driven through the forehead, entry crack on the left, tip out the right.
static func _draw_bullet(ci: CanvasItem, c: Vector2, u: float, a: Callable) -> void:
	var entry := c + Vector2(-10, -14) * u
	var exit_ := c + Vector2(13, -18) * u
	var dir := (exit_ - entry).normalized()
	var nrm := Vector2(-dir.y, dir.x)
	# motion streak coming in from outside the badge
	for i in 3:
		var off := nrm * (float(i) - 1.0) * 2.2 * u
		ci.draw_line(entry - dir * (34.0 + i * 4.0) * u + off, entry - dir * 6.0 * u + off,
			a.call(Color(1, 1, 1, 0.35 - i * 0.08)), maxf(1.4 * u, 1.0), true)
	# entry hole + cracks
	ci.draw_circle(entry, 3.2 * u, a.call(SOCKET))
	for ang in [0.6, 1.9, 3.3, 4.4, 5.5]:
		var d := Vector2(cos(ang), sin(ang))
		var mid := entry + d * 5.0 * u + Vector2(-d.y, d.x) * 1.5 * u
		ci.draw_polyline(PackedVector2Array([entry + d * 2.5 * u, mid, entry + d * 9.0 * u]), a.call(SOCKET), maxf(1.1 * u, 1.0), true)
	# bullet sticking out of the far side: brass case + copper tip
	var back := exit_ - dir * 4.0 * u
	var tip_base := exit_ + dir * 16.0 * u
	var tip := tip_base + dir * 11.0 * u
	var w := 4.6 * u
	ci.draw_colored_polygon(PackedVector2Array([back + nrm * w, tip_base + nrm * w, tip_base - nrm * w, back - nrm * w]), a.call(BRASS))
	ci.draw_colored_polygon(PackedVector2Array([tip_base + nrm * w, tip, tip_base - nrm * w]), a.call(COPPER))
	ci.draw_line(back + nrm * w * 0.4, tip_base + nrm * w * 0.4, a.call(Color(1, 1, 1, 0.45)), maxf(0.9 * u, 1.0), true)
	ci.draw_circle(exit_, 3.0 * u, a.call(SOCKET))
