class_name MatchHud
extends Control
## Match overlay: score + round timer, alive counters, Spike status, plant/defuse
## progress, buy-phase prompt, credits, minimap, round banners, spectating label,
## scoreboard and the end-of-match screen.

var manager: MatchManager
var _font: Font
var _banner := ""
var _banner_color := Color.WHITE
var _banner_t := 0.0
var _end_info: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	manager.announce.connect(func(t, c):
		_banner = t
		_banner_color = c
		_banner_t = 3.0)
	manager.match_ended.connect(func(info): _end_info = info)


func _process(dt: float) -> void:
	_banner_t = maxf(_banner_t - dt, 0.0)
	queue_redraw()


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, pos, s, align, width, size, maxi(size / 6, 2), Color(0, 0, 0, 0.7 * col.a))
	draw_string(_font, pos, s, align, width, size, col)


func _draw() -> void:
	if manager == null:
		return
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	var c := sz * 0.5
	var my_team := manager.human_stats.team if manager.human_stats else 0

	if not _end_info.is_empty():
		_draw_end(sz, u)
		return

	_draw_top_bar(sz, u, my_team)
	_draw_minimap(sz, u, my_team)

	# Phase prompts
	if manager.phase == MatchManager.Phase.BUY and manager.human_stats and manager.human_stats.alive:
		_text(Vector2(0, 118 * u), "BUY PHASE  •  %ds  —  tap BUY" % ceili(manager.time_left), int(20 * u),
			Color(1, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_text(Vector2(0, 144 * u), "%d credits" % manager.human_stats.credits, int(18 * u),
			Color(0.45, 1.0, 0.65), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Plant / defuse progress for the human
	if manager.human and manager.human_stats.alive:
		var hs := manager.human_stats
		var prog := -1.0
		var label := ""
		if hs.has_spike and manager.plant_progress.get(hs.id, 0.0) > 0.0:
			prog = manager.plant_progress[hs.id] / float(manager.mode.get("plant_time", 4.0))
			label = "PLANTING"
		elif manager.defuser_id == hs.id:
			prog = manager.defuse_progress / float(manager.mode.get("defuse_time", 7.0))
			label = "DEFUSING"
		if prog >= 0.0:
			var w := 300.0 * u
			var r := Rect2(c.x - w * 0.5, c.y + 70 * u, w, 12 * u)
			draw_rect(r, Color(0, 0, 0, 0.6))
			draw_rect(Rect2(r.position, Vector2(w * clampf(prog, 0, 1), r.size.y)), Color(1, 0.8, 0.3))
			if label == "DEFUSING":
				draw_line(Vector2(c.x, r.position.y - 3 * u), Vector2(c.x, r.end.y + 3 * u), Color.WHITE, 2 * u)
			_text(Vector2(0, c.y + 64 * u), label, int(16 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		elif hs.has_spike and manager.phase == MatchManager.Phase.COMBAT:
			var on_site := FoundryMap.plant_site_at(manager.human.global_position) != ""
			_text(Vector2(0, c.y + 80 * u), "HOLD USE TO PLANT" if on_site else "YOU CARRY THE SPIKE — go to a site",
				int(16 * u), Color(1, 0.8, 0.3, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Spectating
	if manager.human and not manager.human_stats.alive and manager.spectating:
		_text(Vector2(0, sz.y - 120 * u), "SPECTATING  %s   (SWAP to switch)" % manager.spectating.display_name,
			int(18 * u), Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Banner
	if _banner_t > 0.0:
		var a := clampf(_banner_t, 0.0, 1.0)
		var bh := 56 * u
		draw_rect(Rect2(0, sz.y * 0.3 - bh * 0.75, sz.x, bh), Color(0, 0, 0, 0.45 * a))
		_text(Vector2(0, sz.y * 0.3), _banner, int(30 * u), Color(_banner_color, a), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	if PlayerInput.scoreboard_held or manager.phase == MatchManager.Phase.ROUND_END and manager._match_over:
		_draw_scoreboard(sz, u, my_team)


func _draw_top_bar(sz: Vector2, u: float, my_team: int) -> void:
	var cx := sz.x * 0.5
	var y := 46 * u
	# Timer / spike
	var tstr := ""
	var tcol := Color.WHITE
	if manager.spike.state == Spike.State.PLANTED:
		tstr = "SPIKE %d" % ceili(manager.spike.time_left)
		tcol = Color(1, 0.35, 0.3)
	elif manager.phase == MatchManager.Phase.BUY:
		tstr = "%d" % ceili(manager.time_left)
		tcol = Color(1, 0.85, 0.4)
	elif manager.phase == MatchManager.Phase.COMBAT:
		var t := maxf(manager.time_left, 0.0)
		tstr = "%d:%02d" % [int(t) / 60, int(t) % 60]
	draw_rect(Rect2(cx - 70 * u, y - 30 * u, 140 * u, 40 * u), Color(0, 0, 0, 0.5))
	_text(Vector2(cx - 70 * u, y), tstr, int(26 * u), tcol, HORIZONTAL_ALIGNMENT_CENTER, 140 * u)
	# Scores
	var my_score: int = manager.score[my_team]
	var their: int = manager.score[1 - my_team]
	_text(Vector2(cx - 150 * u, y), str(my_score), int(30 * u), Color(0.45, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 70 * u)
	_text(Vector2(cx + 80 * u, y), str(their), int(30 * u), Color(1, 0.45, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 70 * u)
	# Alive pips
	for t in 2:
		var team_id := my_team if t == 0 else 1 - my_team
		var col := Color(0.45, 0.85, 1.0) if t == 0 else Color(1, 0.45, 0.4)
		var i := 0
		for s in manager.stats:
			if s.team != team_id:
				continue
			var x := (cx - 170 * u - i * 18 * u) if t == 0 else (cx + 170 * u + i * 18 * u)
			var p := Vector2(x, y - 10 * u)
			if s.alive:
				draw_circle(p, 6 * u, col)
				if s.has_spike and t == 0:
					draw_arc(p, 9 * u, 0, TAU, 16, Color(1, 0.8, 0.3), 2 * u)
			else:
				draw_arc(p, 6 * u, 0, TAU, 16, Color(col, 0.4), 1.5 * u)
			i += 1
	var side := "ATTACK" if manager.side_of_team(my_team) == MatchRules.Side.ATTACK else "DEFEND"
	_text(Vector2(cx - 100 * u, y + 24 * u), "ROUND %d  •  %s" % [manager.round_no, side], int(14 * u),
		Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 200 * u)


func _draw_minimap(sz: Vector2, u: float, my_team: int) -> void:
	var size := 170.0 * u
	var origin := Vector2(14 * u, 34 * u)   # top-left, clear of the thumb buttons
	var scale := size / FoundryMap.BOUNDS.size.x
	var flip := manager.side_of_team(my_team) == MatchRules.Side.ATTACK  # attackers see their spawn at the bottom
	var to_map := func(p: Vector3) -> Vector2:
		var x := (p.x - FoundryMap.BOUNDS.position.x) * scale
		var y := (p.z - FoundryMap.BOUNDS.position.y) * scale
		if not flip:
			x = size - x
			y = size - y
		return origin + Vector2(x, y)
	draw_rect(Rect2(origin, Vector2(size, size)), Color(0, 0, 0, 0.45))
	for k in FoundryMap.AREAS:
		var r: Array = FoundryMap.AREAS[k]
		var a: Vector2 = to_map.call(Vector3(r[0], 0, r[2]))
		var b: Vector2 = to_map.call(Vector3(r[1], 0, r[3]))
		var rect := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
		var col := Color(0.75, 0.78, 0.82, 0.35)
		if k == "site_a" or k == "site_b":
			col = Color(1, 0.75, 0.35, 0.35)
		draw_rect(rect, col)
	for site in ["A", "B"]:
		var pt: Vector3 = manager.map.wp(FoundryMap.SITE_WAYPOINT[site])
		var p: Vector2 = to_map.call(pt)
		_text(p - Vector2(6 * u, -6 * u), site, int(16 * u), Color(1, 0.85, 0.4))
	# Spike
	if manager.spike.visible or manager.spike.state == Spike.State.PLANTED:
		var sp: Vector2 = to_map.call(manager.spike.global_position)
		draw_rect(Rect2(sp - Vector2(4, 4) * u, Vector2(8, 8) * u), Color(1, 0.3, 0.25))
	# Combatants
	for s in manager.stats:
		if not s.alive:
			continue
		var body: Node3D = manager.bodies[s.id]
		var p: Vector2 = to_map.call(body.global_position)
		if s.team == my_team:
			var col := Color(0.45, 0.85, 1.0)
			if body == manager.human:
				col = Color(1, 1, 0.6)
				var fwd := -body.global_transform.basis.z
				var dir := Vector2(fwd.x, fwd.z) * (1.0 if flip else -1.0)
				draw_line(p, p + dir.normalized() * 10 * u, col, 2 * u)
			draw_circle(p, 4 * u, col)
			if s.has_spike:
				draw_arc(p, 6 * u, 0, TAU, 12, Color(1, 0.8, 0.3), 1.5 * u)
		elif manager.is_spotted(s):
			draw_circle(p, 4 * u, Color(1, 0.35, 0.3))


func _draw_scoreboard(sz: Vector2, u: float, my_team: int) -> void:
	var w := 720 * u
	var x := sz.x * 0.5 - w * 0.5
	var y := 160 * u
	draw_rect(Rect2(x - 12 * u, y - 34 * u, w + 24 * u, 420 * u), Color(0.04, 0.05, 0.07, 0.88))
	_text(Vector2(x, y), "PLAYER", int(15 * u), Color(1, 1, 1, 0.6))
	for h in [["K / D / A", 380], ["SCORE", 520], ["CREDITS", 620]]:
		_text(Vector2(x + h[1] * u, y), h[0], int(15 * u), Color(1, 1, 1, 0.6))
	y += 30 * u
	for t in [my_team, 1 - my_team]:
		var rows := []
		for s in manager.stats:
			if s.team == t:
				rows.append(s)
		rows.sort_custom(func(a, b): return a.score > b.score)
		for s in rows:
			var col := Color(0.55, 0.88, 1.0) if t == my_team else Color(1, 0.55, 0.5)
			if not s.alive:
				col.a = 0.5
			var name: String = s.display_name + ("  (you)" if not s.is_bot else "")
			_text(Vector2(x, y), name, int(17 * u), col)
			_text(Vector2(x + 380 * u, y), s.kda(), int(17 * u), col)
			_text(Vector2(x + 520 * u, y), str(s.score), int(17 * u), col)
			if t == my_team:
				_text(Vector2(x + 620 * u, y), str(s.credits), int(17 * u), Color(0.5, 1.0, 0.65, col.a))
			y += 30 * u
		y += 18 * u


func _draw_end(sz: Vector2, u: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.04, 0.06, 0.92))
	var my_team := manager.human_stats.team if manager.human_stats else 0
	var w: int = _end_info.get("winner_team", -1)
	var title := "DRAW"
	var col := Color(1, 1, 1)
	if w == my_team:
		title = "VICTORY"
		col = Color(0.4, 1.0, 0.7)
	elif w >= 0:
		title = "DEFEAT"
		col = Color(1, 0.4, 0.35)
	_text(Vector2(0, 110 * u), title, int(64 * u), col, HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	var sc: Array = _end_info.get("score", [0, 0])
	_text(Vector2(0, 150 * u), "%d  —  %d" % [sc[my_team], sc[1 - my_team]], int(30 * u), Color.WHITE,
		HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_draw_scoreboard(Vector2(sz.x, sz.y), u, my_team)
	var hint := "Tap II to return to the lobby" if Net.is_host() else ("Waiting for the host..." if Net.online else "Tap II for the menu")
	_text(Vector2(0, sz.y - 40 * u), hint, int(18 * u), Color(1, 1, 1, 0.7),
		HORIZONTAL_ALIGNMENT_CENTER, sz.x)
