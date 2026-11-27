class_name MvpCeremony
extends Control
## End-of-match MVP moment: white flash, the MVP agent spins in on the hangar stage while the camera
## pushes in, a diagonal banner slides over, stat cards count up and confetti falls. Shows the
## MATCH MVP (best on the winning side) and then the TEAM MVP (best on the other side). Tap to skip.
## `info` is the match summary from MatchManager (keys: mvp, team_mvp).

signal finished

const PHASE_TIME := 4.4
const CARD_STAT := ["KILLS", "DEATHS", "ASSISTS", "SCORE"]

var info: Dictionary = {}
var my_team := 0
var my_name := ""

var _entries: Array = []      # [{title, data}]
var _idx := -1
var _t := 0.0
var _stage: LobbyStage
var _fx: Control
var _font: Font
var _done := false
var _confetti: Array = []


static func attach(parent: Control, summary: Dictionary, my_team_: int, my_name_: String) -> MvpCeremony:
	var c := MvpCeremony.new()
	c.info = summary
	c.my_team = my_team_
	c.my_name = my_name_
	# Own canvas layer: the HUD control has no size of its own (it draws from the viewport).
	var layer := CanvasLayer.new()
	layer.layer = 30
	parent.add_child(layer)
	layer.add_child(c)
	c.tree_exited.connect(layer.queue_free)
	return c


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_font = ThemeDB.fallback_font
	var mvp: Dictionary = info.get("mvp", {})
	if not mvp.is_empty():
		_entries.append({"title": "MATCH MVP", "data": mvp})
	var tm: Dictionary = info.get("team_mvp", {})
	if not tm.is_empty():
		_entries.append({"title": "TEAM MVP", "data": tm})
	if _entries.is_empty():
		_finish()
		return
	_stage = LobbyStage.new()
	add_child(_stage)
	_stage.solo = true
	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.draw.connect(_draw_fx)
	add_child(_fx)
	gui_input.connect(_on_input)
	_next()


func _next() -> void:
	_idx += 1
	if _idx >= _entries.size():
		_finish()
		return
	_t = 0.0
	var d: Dictionary = _entries[_idx].data
	_stage.inspect_yaw = 3.4
	_stage._idle_since = -999.0       # no idle spin: the ceremony drives the turn
	_stage.set_lineup([{"agent": str(d.get("agent", GameData.agent_order[0])), "name": "", "team": int(d.get("team", 0))}])
	_confetti.clear()
	if int(d.get("team", 0)) == my_team or bool(d.get("is_you", false)):
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + _idx
		for i in 70:
			_confetti.append({"x": rng.randf(), "y": rng.randf() * -1.0, "v": rng.randf_range(0.18, 0.42),
				"s": rng.randf_range(6, 12), "r": rng.randf() * TAU, "w": rng.randf_range(-2, 2),
				"c": rng.randi() % 3})
	Sfx.play("round_win", -2.0)


func _finish() -> void:
	if _done:
		return
	_done = true
	finished.emit()
	queue_free()


func _on_input(ev: InputEvent) -> void:
	var tap: bool = (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed)
	if tap and _t > 0.9:
		skip()


func skip() -> void:
	if _t < PHASE_TIME - 0.5 and _idx < _entries.size():
		_t = PHASE_TIME - 0.5       # jump to the end of this phase (cards fully shown)
		if _t > 0.0:
			return
	_next()


func _process(dt: float) -> void:
	if _done or _idx < 0 or _idx >= _entries.size():
		return
	_t += dt
	# Camera dolly + spin-in, eased.
	var k := _ease_out(clampf(_t / 1.5, 0.0, 1.0))
	_stage.inspect_yaw = lerpf(3.4, 0.0, k)
	if _stage._cam:
		_stage._cam.position = Vector3(lerpf(0.0, -0.85, k), lerpf(1.7, 1.2, k), lerpf(6.4, 3.7, k))
		_stage._cam.look_at(Vector3(lerpf(0.0, -0.85, k), lerpf(1.2, 1.0, k), 0.0), Vector3.UP)
	if _t >= PHASE_TIME:
		_next()
	_fx.queue_redraw()


static func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_fx.draw_string_outline(_font, pos, s, align, width, size, maxi(size / 6, 2), Color(0, 0, 0, 0.75 * col.a))
	_fx.draw_string(_font, pos, s, align, width, size, col)


func _draw_fx() -> void:
	if _idx < 0 or _idx >= _entries.size():
		return
	var sz := _fx.size
	var u := sz.y / 720.0
	var e: Dictionary = _entries[_idx]
	var d: Dictionary = e.data
	var team := int(d.get("team", 0))
	var accent: Color = LobbyStage.TEAM_COLORS[0] if team == my_team else LobbyStage.TEAM_COLORS[1]
	if not info.get("is_ffa", false) and team == my_team:
		accent = LobbyStage.TEAM_COLORS[0]
	# Vignette bars
	_fx.draw_rect(Rect2(0, 0, sz.x, 54 * u), Color(0, 0, 0, 0.55))
	_fx.draw_rect(Rect2(0, sz.y - 54 * u, sz.x, 54 * u), Color(0, 0, 0, 0.55))
	# Diagonal banner sliding in from the left
	var bt := _ease_out(clampf((_t - 0.25) / 0.5, 0.0, 1.0))
	var bx := lerpf(-sz.x * 0.6, 0.0, bt)
	var h := 150 * u
	var y0 := 96 * u
	var poly := PackedVector2Array([Vector2(bx, y0), Vector2(bx + sz.x * 0.52, y0), Vector2(bx + sz.x * 0.52 - 60 * u, y0 + h), Vector2(bx, y0 + h)])
	_fx.draw_colored_polygon(poly, Color(0.04, 0.05, 0.08, 0.88))
	var slash := PackedVector2Array([Vector2(bx + sz.x * 0.52, y0), Vector2(bx + sz.x * 0.52 + 14 * u, y0), Vector2(bx + sz.x * 0.52 - 46 * u, y0 + h), Vector2(bx + sz.x * 0.52 - 60 * u, y0 + h)])
	_fx.draw_colored_polygon(slash, accent)
	_text(Vector2(bx + 36 * u, y0 + 62 * u), str(e.title), int(58 * u), accent)
	var is_you := bool(d.get("is_you", false)) or (str(d.get("name", "")) == my_name and not bool(d.get("is_bot", true)))
	var who := ("YOU" if is_you else str(d.get("name", "")).to_upper())
	_text(Vector2(bx + 38 * u, y0 + 112 * u), who, int(34 * u), Color.WHITE)
	var ag := str(GameData.agent(str(d.get("agent", ""))).get("name", "")).to_upper()
	_text(Vector2(bx + 38 * u + _font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, int(34 * u)).x + 18 * u, y0 + 112 * u), ag, int(22 * u), Color(1, 1, 1, 0.6))
	# Stat cards on the right, staggered with count-up
	var vals := [int(d.get("kills", 0)), int(d.get("deaths", 0)), int(d.get("assists", 0)), int(d.get("score", 0))]
	for i in 4:
		var start := 1.0 + i * 0.22
		var p := clampf((_t - start) / 0.45, 0.0, 1.0)
		if p <= 0.0:
			continue
		var pe := _ease_out(p)
		var cw := 170 * u
		var ch := 92 * u
		var cx := sz.x - 36 * u - cw
		var cy := sz.y * 0.30 + i * (ch + 12 * u)
		var off := (1.0 - pe) * 160 * u
		_fx.draw_rect(Rect2(cx + off, cy, cw, ch), Color(0.04, 0.05, 0.08, 0.86 * pe))
		_fx.draw_rect(Rect2(cx + off, cy, 6 * u, ch), Color(accent, pe))
		_text(Vector2(cx + off + 20 * u, cy + 28 * u), CARD_STAT[i], int(17 * u), Color(1, 1, 1, 0.65 * pe))
		_text(Vector2(cx + off + 20 * u, cy + 76 * u), str(int(round(vals[i] * pe))), int(46 * u), Color(1, 1, 1, pe))
	# Confetti
	for c in _confetti:
		var t2: float = maxf(_t - 0.4, 0.0)
		var yy: float = (c.y + t2 * c.v) * sz.y
		if yy < -20 or yy > sz.y + 20:
			continue
		var xx: float = (c.x + sin(t2 * 2.0 + c.r) * 0.02 * c.w) * sz.x
		var col: Color = [accent, Color(1, 0.85, 0.4), Color.WHITE][c.c]
		var ang: float = c.r + t2 * c.w * 3.0
		var a: Vector2 = Vector2(cos(ang), sin(ang)) * float(c.s) * u
		var b: Vector2 = Vector2(-a.y, a.x) * 0.45
		_fx.draw_colored_polygon(PackedVector2Array([Vector2(xx, yy) + a + b, Vector2(xx, yy) + a - b, Vector2(xx, yy) - a - b, Vector2(xx, yy) - a + b]), Color(col, 0.9))
	# Flash at the start + fade in from black
	var fl := 1.0 - clampf(_t / 0.35, 0.0, 1.0)
	if fl > 0.0:
		_fx.draw_rect(Rect2(Vector2.ZERO, sz), Color(1, 1, 1, fl * 0.85))
	# Hint
	if _t > 1.2:
		var more := _idx + 1 < _entries.size()
		_text(Vector2(0, sz.y - 18 * u), "tap to continue" if more else "tap to see the scoreboard", int(16 * u), Color(1, 1, 1, 0.55 + 0.2 * sin(_t * 4.0)), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
