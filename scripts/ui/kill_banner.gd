class_name KillBanner
extends RefCounted
## Kill banner: a round badge with a skull that pops up when you kill an enemy.
## Headshot kills get a gold ring and a bullet piercing the skull. Position and size come from
## the button layout (Settings > Edit button layout), default on the left side of the screen.

const ID := "kill_banner"
const DEFAULT_ANCHOR := Vector2(0.507, 0.58)
const RADIUS := 46.0          # reference pixels at 720p
const SHOW_TIME := 1.8

const SKIN_TIME := 2.0        # a skin's banner
const SKINS := {              # glow and spark colours
	"nightmare": [Color(0.42, 0.08, 0.85), Color(0.86, 0.78, 1.0), Color(0.78, 0.42, 1.0)],
	"magma": [Color(0.85, 0.2, 0.03), Color(1.0, 0.86, 0.5), Color(1.0, 0.55, 0.14)],
	"devil": [Color(0.7, 0.02, 0.03), Color(1.0, 0.72, 0.7), Color(1.0, 0.16, 0.14)],
	"neon": [Color(0.03, 0.48, 0.62), Color(0.75, 1.0, 1.0), Color(0.15, 0.92, 1.0)],
	"dragon": [Color(0.75, 0.14, 0.02), Color(1.0, 0.8, 0.45), Color(1.0, 0.42, 0.08)],
	"galaxy": [Color(0.24, 0.12, 0.8), Color(1.0, 0.93, 0.7), Color(0.62, 0.45, 1.0)],
	"tiger": [Color(0.66, 0.36, 0.04), Color(1.0, 0.92, 0.6), Color(1.0, 0.72, 0.2)],
}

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


## A skin's kill banner. One animation for all of them (made after the Nightmare Tangle clip), with each skin's own ring
## and centre piece (assets/icons/kills): the ring turns in while the centre grows, sparks are pulled inwards, a comet
## curls into the middle, it flashes and sends out a shock ring, holds, and shrinks away. `t` = seconds since the kill.
static func draw_skin(ci: CanvasItem, c: Vector2, r: float, skin: String, t: float, headshot := false, count := 1) -> void:
	warm(skin)                                                # (also keeps the pictures loaded while they are drawn)
	var ring: Texture2D = _kept[skin][0]
	var core: Texture2D = _kept[skin][1]
	var soft := Vfx.tex("soft")
	var glow: Color = SKINS[skin][0]
	var spark: Color = SKINS[skin][1]
	var comet: Color = SKINS[skin][2]
	var rad := r * 1.25                                       # the ring's radius (small enough to stay below the crosshair)
	var hit := t - 0.52                                       # the flash
	var into := clampf(t / 0.5, 0.0, 1.0)
	var out := smoothstep(1.5, 1.96, t)
	var a := smoothstep(0.02, 0.12, t) * (1.0 - out)
	var shrink := 1.0 - 0.5 * out
	var pop := 0.10 * exp(-hit * 9.0) if hit > 0.0 else 0.0
	var ease_in := 1.0 - pow(1.0 - into, 3.0)
	var ring_s := (lerpf(1.14, 1.0, ease_in) + pop) * shrink
	var core_s := (1.12 * (1.0 - pow(1.0 - clampf((t - 0.02) / 0.34, 0.0, 1.0), 1.8)) - 0.12 * smoothstep(0.3, 0.5, t) + pop) * shrink
	var bright := lerpf(0.55, 1.0, smoothstep(0.12, 0.45, t)) + (0.9 * exp(-hit * 8.0) if hit > 0.0 else 0.0)
	var disc := func(p: Vector2, s: float, col: Color) -> void:
		ci.draw_texture_rect(soft, Rect2(p - Vector2(s, s), Vector2(s, s) * 2.0), false, col)
	disc.call(c, rad * 1.25 * shrink, Color(glow, a))
	disc.call(c, rad * 0.95 * shrink, Color(glow, 0.6 * a))
	var side := rad * 320.0 / 112.0                           # the pictures are 320 px with the ring at 112
	ci.draw_set_transform(c, deg_to_rad(-24.0) * (1.0 - ease_in), Vector2.ONE * ring_s)
	ci.draw_texture_rect(ring, Rect2(Vector2(-side, -side) * 0.5, Vector2(side, side)), false, Color(bright, bright, bright, a))
	ci.draw_set_transform(c, 0.0, Vector2.ONE * core_s)
	ci.draw_texture_rect(core, Rect2(Vector2(-side, -side) * 0.5, Vector2(side, side)), false, Color(bright, bright, bright, a))
	ci.draw_set_transform(Vector2.ZERO)
	# Sparks: drawn in, thrown out again by the flash
	for i in 34:
		var h := fposmod(sin(i * 12.9898) * 43758.5453, 1.0)
		var h2 := fposmod(sin(i * 78.233) * 12543.123, 1.0)
		var ang := TAU * h
		var d := lerpf(1.0 + 0.65 * h2, 0.28 + 0.7 * h2, ease_in)
		var sa := smoothstep(0.03, 0.1, t)
		if hit > 0.0:
			d = 0.25 + (0.35 + 0.95 * h2) * (1.0 - exp(-hit * 3.2))
			sa = 1.0 - smoothstep(0.1, 0.75, hit)
		if sa <= 0.01:
			continue
		var p := c + Vector2(cos(ang + d * 0.5), sin(ang + d * 0.5)) * d * rad
		var s := rad * (0.025 + 0.03 * h2)
		ci.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.6), p + Vector2(s, 0), p + Vector2(0, s * 1.6), p + Vector2(-s, 0)]), Color(spark, sa * 0.9))
	# The comet curls in from the top
	if t > 0.03 and hit < 0.0:
		for i in 12:
			var k := clampf(t / 0.52 - i * 0.022, 0.0, 1.0)
			var p2 := c + Vector2(sin(k * 3.6) * 0.62 * (1.0 - k * k), -1.12 * (1.0 - k)) * rad
			disc.call(p2, rad * 0.17 * (1.0 - i / 14.0), Color(comet.lightened(0.55 if i < 2 else 0.0), 0.85 * (1.0 - i / 12.0)))
	if hit > 0.0:
		disc.call(c, rad * (0.5 + hit * 1.6), Color(comet.lightened(0.75), clampf(1.15 - hit * 6.0, 0.0, 1.0)))
		disc.call(c, rad * (0.3 + hit), Color(1, 1, 1, clampf(1.1 - hit * 9.0, 0.0, 1.0)))
		var w := clampf(hit / 0.42, 0.0, 1.0)
		if w < 1.0:
			ci.draw_arc(c, rad * lerpf(0.4, 1.5, 1.0 - pow(1.0 - w, 2.0)), 0, TAU, 72, Color(comet.lightened(0.4), 0.8 * (1.0 - w)), maxf(rad * 0.03 * (1.0 - w), 1.0), true)
	# Kills this round (gold after a headshot)
	var n := mini(count, 5)
	if hit > 0.0 and (n > 1 or headshot):
		for i in n:
			var px := c + Vector2((i - (n - 1) * 0.5) * 12.0, 0) * r / 46.0 + Vector2(0, rad * 1.38 * shrink)
			ci.draw_circle(px, 4.0 * r / 46.0, Color(GOLD if headshot else comet, a))


## Loads a skin banner's pictures ahead of time, so the first kill doesn't stall.
static var _kept := {}
static func warm(skin: String) -> void:
	if skin != "" and not _kept.has(skin):
		_kept[skin] = [load("res://assets/icons/kills/ring_%s.png" % skin), load("res://assets/icons/kills/core_%s.png" % skin)]
