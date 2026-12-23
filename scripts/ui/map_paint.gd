class_name MapPaint
extends RefCounted
## Draws the labelled Foundry map. The zoomed minimap, the corner minimap and the screen where
## you place smokes and other map abilities all use it, so they look the same and face the same way.

const SMOKE_FILL := Color(0.56, 0.32, 0.86)      # solid violet: nothing else on the map is this colour
const SMOKE_EDGE := Color(1.0, 1.0, 1.0)
const SITE_GOLD := Color(1, 0.85, 0.4)


## Attackers see their own spawn at the bottom; defenders get the same map turned round.
static func upright(manager: MatchManager) -> bool:
	if manager == null:
		return true
	var mine := manager.human_stats.team if manager.human_stats else 0
	return manager.is_ffa() or manager.side_of_team(mine) == MatchRules.Side.ATTACK


## World position -> point inside `rect`. `bounds` is the world X/Z area the rect shows.
static func to_screen(p: Vector3, rect: Rect2, flip: bool, bounds: Rect2 = FoundryMap.BOUNDS) -> Vector2:
	var k := Vector2((p.x - bounds.position.x) / bounds.size.x, (p.z - bounds.position.y) / bounds.size.y)
	if not flip:
		k = Vector2.ONE - k
	return rect.position + k * rect.size


static func to_world(s: Vector2, rect: Rect2, flip: bool, bounds: Rect2 = FoundryMap.BOUNDS) -> Vector3:
	var k := (s - rect.position) / rect.size
	if not flip:
		k = Vector2.ONE - k
	return Vector3(bounds.position.x + k.x * bounds.size.x, 0.0, bounds.position.y + k.y * bounds.size.y)


static func text(ci: CanvasItem, pos: Vector2, s: String, size: int, col: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var font := ThemeDB.fallback_font
	ci.draw_string_outline(font, pos, s, align, width, size, maxi(size / 5, 3), Color(0, 0, 0, 0.85 * col.a))
	ci.draw_string(font, pos, s, align, width, size, col)


## Floor plan: every area in its colour.
static func areas(ci: CanvasItem, rect: Rect2, flip: bool) -> void:
	ci.draw_rect(rect, Color(0.1, 0.11, 0.14))
	ci.draw_rect(rect, Color(1, 1, 1, 0.25), false, 2.0)
	for k in FoundryMap.AREAS:
		var r: Array = FoundryMap.AREAS[k]
		var a := to_screen(Vector3(r[0], 0, r[2]), rect, flip)
		var b := to_screen(Vector3(r[1], 0, r[3]), rect, flip)
		var area := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
		var col := Color(0.62, 0.65, 0.72, 0.8)
		if k == "site_a" or k == "site_b":
			col = Color(0.95, 0.66, 0.4, 0.85)
		elif k == "atk_spawn":
			col = Color(0.85, 0.5, 0.48, 0.8)
		elif k == "def_spawn":
			col = Color(0.45, 0.65, 0.85, 0.8)
		elif FoundryMap.ROOFED.has(k):
			col = Color(0.52, 0.55, 0.64, 0.85)   # covered rooms read a little darker
		ci.draw_rect(area, col)


## Area names and the big site letters. Smokes go on top of these, with their own name tags.
static func labels(ci: CanvasItem, manager: MatchManager, rect: Rect2, flip: bool, u: float) -> void:
	var scale := rect.size.x / FoundryMap.BOUNDS.size.x
	for k in FoundryMap.CALLOUTS:
		var r: Array = FoundryMap.AREAS[k]
		var c := to_screen(Vector3((r[0] + r[1]) * 0.5, 0, (r[2] + r[3]) * 0.5), rect, flip)
		var w := absf(float(r[1] - r[0])) * scale
		var fs := int(clampf(w / 6.5, 13.0 * u, 18.0 * u))
		var lw := maxf(w + 60.0 * u, 150.0 * u)   # centred, so extra room is harmless
		text(ci, c + Vector2(-lw * 0.5, fs * 0.35), FoundryMap.CALLOUTS[k], fs, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_CENTER, lw)
	if manager == null or manager.map == null:
		return
	for site in ["A", "B"]:
		# The big letter sits above the site's name.
		var area: Array = FoundryMap.AREAS["site_" + site.to_lower()]
		var p := to_screen(Vector3((area[0] + area[1]) * 0.5, 0, (area[2] + area[3]) * 0.5), rect, flip)
		text(ci, p + Vector2(-14 * u, -18 * u), site, int(40 * u), SITE_GOLD)


## The planted or dropped Core, your team, and enemies your team has spotted.
static func people(ci: CanvasItem, manager: MatchManager, rect: Rect2, flip: bool, u: float, names := true) -> void:
	if manager == null:
		return
	if manager.spike.visible or manager.spike.state in [Spike.State.PLANTED, Spike.State.DROPPED]:
		spike_at(ci, to_screen(manager.spike.global_position, rect, flip), u, manager.spike.state == Spike.State.PLANTED, true)
	var mine := manager.human_stats.team if manager.human_stats else 0
	for s in manager.stats:
		if not s.alive:
			continue
		var body: Node3D = manager.bodies[s.id]
		var p := to_screen(body.global_position, rect, flip)
		if s.team == mine:
			var col := Color(0.45, 0.85, 1.0)
			if body == manager.human:
				col = Color(1, 1, 0.6)
				var fwd := -body.global_transform.basis.z
				var dir := Vector2(fwd.x, fwd.z) * (1.0 if flip else -1.0)
				ci.draw_line(p, p + dir.normalized() * 22 * u, col, 3 * u)
			ci.draw_circle(p, 8 * u, col)
			if names:
				text(ci, p + Vector2(10 * u, -8 * u), s.display_name, int(12 * u), Color(col, 0.9))
			if s.has_spike:
				ci.draw_arc(p, 11 * u, 0, TAU, 16, Color(1, 0.8, 0.3), 2.0 * u)
		elif manager.is_spotted(s):
			ci.draw_circle(p, 8 * u, AgentVisuals.enemy_ui_color())


## The marker pin: a teardrop with its tip on `at`, and a ring that pulses outwards from the spot.
static func pin(ci: CanvasItem, at: Vector2, u: float, label := "") -> void:
	var col := MapMarker.COLOR
	var pulse := fmod(Time.get_ticks_msec() / 1000.0, 1.4) / 1.4
	ci.draw_arc(at, (7.0 + 20.0 * pulse) * u, 0, TAU, 32, Color(col, 0.8 * (1.0 - pulse)), 2.5 * u, true)
	var head := at + Vector2(0, -21 * u)
	var r := 9.0 * u
	var tip := PackedVector2Array([head + Vector2(-r * 0.86, r * 0.5), at, head + Vector2(r * 0.86, r * 0.5)])
	ci.draw_colored_polygon(tip, Color(0, 0, 0, 0.55))
	ci.draw_circle(head, r + 2.0 * u, Color(0, 0, 0, 0.55))
	ci.draw_colored_polygon(tip, col)
	ci.draw_circle(head, r, col)
	ci.draw_circle(head, r * 0.4, Color(0.05, 0.1, 0.08))
	if label != "":
		text(ci, at + Vector2(-80 * u, 18 * u), label.to_upper(), int(13 * u), col, HORIZONTAL_ALIGNMENT_CENTER, 160 * u)


## One smoke: a solid disc at its true size, with a name tag under it (`tag` "" = no tag).
static func smoke(ci: CanvasItem, at: Vector2, radius_px: float, u: float, tag := "", picked := false) -> void:
	ci.draw_circle(at, radius_px, SMOKE_FILL)
	ci.draw_arc(at, radius_px, 0, TAU, 40, SMOKE_EDGE, (3.5 if picked else 2.0) * u, true)
	if tag != "":
		name_tag(ci, at + Vector2(0, radius_px + 4.0 * u), tag, u, picked)


## A dark label with its own background, so it reads on top of any part of the map.
static func name_tag(ci: CanvasItem, top: Vector2, s: String, u: float, picked := false) -> void:
	var font := ThemeDB.fallback_font
	var fs := int((16.0 if picked else 13.0) * u)
	var size := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs) + Vector2(12, 4) * u
	var box := Rect2(top - Vector2(size.x * 0.5, 0), size)
	ci.draw_rect(box, Color(0.16, 0.05, 0.28, 0.96))
	ci.draw_rect(box, SMOKE_EDGE if picked else Color(1, 1, 1, 0.5), false, 1.5 * u)
	ci.draw_string(font, Vector2(box.position.x + 6.0 * u, box.position.y + size.y * 0.5 + fs * 0.35), s,
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)


## Your team's smokes that are up right now.
static func live_smokes(ci: CanvasItem, world: AbilityWorld, team: int, rect: Rect2, flip: bool, u: float,
		labelled: bool, bounds: Rect2 = FoundryMap.BOUNDS) -> void:
	if world == null:
		return
	var scale := rect.size.x / bounds.size.x
	for s in world.smokes_of(team):
		var at := to_screen(s.pos, rect, flip, bounds)
		smoke(ci, at, float(s.radius) * scale, u, ("SMOKE UP  %ds" % ceili(float(s.left))) if labelled else "")


## Spots you placed before the round: dashed rings that wait for your tap.
static func plans(ci: CanvasItem, rect: Rect2, flip: bool, u: float, bounds: Rect2 = FoundryMap.BOUNDS) -> void:
	var scale := rect.size.x / bounds.size.x
	for slot in PlayerInput.plans:
		for s in PlayerInput.plans[slot]:
			var at := to_screen(s.pos, rect, flip, bounds)
			var r := maxf(float(s.radius) * scale, 6.0 * u)
			ci.draw_circle(at, r, Color(0.55, 0.85, 1.0, 0.18))
			for k in 8:
				ci.draw_arc(at, r, TAU * k / 8.0, TAU * (k + 0.55) / 8.0, 6, Color(0.7, 0.92, 1.0, 0.95), 2.0 * u, true)


## The core on the map: a pulsing diamond with a tag, so a dropped or planted core is easy to find.
static func spike_at(ci: CanvasItem, at: Vector2, u: float, planted: bool, tag := true) -> void:
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 6.0)
	var col := Color(1.0, 0.3, 0.25) if planted else Color(1.0, 0.8, 0.3)
	ci.draw_arc(at, (9.0 + pulse * 5.0) * u, 0, TAU, 24, Color(col, 0.7 - pulse * 0.4), 2.0 * u, true)
	var d := 8.0 * u
	ci.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0)]), col)
	ci.draw_polyline(PackedVector2Array([at + Vector2(0, -d), at + Vector2(d, 0), at + Vector2(0, d), at + Vector2(-d, 0), at + Vector2(0, -d)]),
		Color(0.1, 0.05, 0.05), 1.5 * u)
	if tag:
		name_tag(ci, at + Vector2(0, 12.0 * u), "CORE PLANTED" if planted else "CORE DROPPED", u)


## Live ability zones (molly fire, Blight, quakes, recon pings, strikes) as coloured discs at their true size.
static func zones(ci: CanvasItem, world: AbilityWorld, rect: Rect2, flip: bool, bounds: Rect2 = FoundryMap.BOUNDS) -> void:
	if world == null:
		return
	var scale := rect.size.x / bounds.size.x
	for n in world.effects.values():
		if not is_instance_valid(n) or n.is_queued_for_deletion() or not ("spec" in n):
			continue
		var kind := str(n.spec.get("kind", ""))
		var col := Color.TRANSPARENT
		match kind:
			"area": col = Color(1.0, 0.5, 0.2)
			"blight": col = Color(0.55, 1.0, 0.35)
			"pulse": col = Color(0.4, 0.8, 1.0)
			"orbital", "cataclysm", "aftershock", "quake": col = Color(1.0, 0.4, 0.3)
			"slow", "boost": col = Color(0.5, 0.8, 1.0)
		if col.a == 0.0:
			continue
		var r := float(n.spec.get("radius", 0.0))
		if kind == "quake":
			r = float(n.spec.get("width", 3.0))
		if r <= 0.0:
			continue
		var at := to_screen(n.global_position, rect, flip, bounds)
		ci.draw_circle(at, r * scale, Color(col, 0.28))
		ci.draw_arc(at, r * scale, 0, TAU, 32, Color(col, 0.9), 2.0, true)
