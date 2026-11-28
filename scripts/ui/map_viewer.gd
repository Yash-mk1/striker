class_name MapViewer
extends Control
## Tap the minimap to open a big, readable map with callout names; the X button (top right) closes it.
## Same orientation as the minimap (attackers' spawn at the bottom). Read-only: nothing is placed on it.

var manager: MatchManager
var hud: MatchHud
var blocked := Callable()   # true while another full-screen menu (buy, pause, spot picker) owns taps
var _font: Font
var _close_rect := Rect2()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_font = ThemeDB.fallback_font
	set_process(false)


func open() -> void:
	if visible:
		return
	visible = true
	set_process(true)
	Sfx.play("equip", -8.0, 1.3)
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	set_process(false)
	Sfx.play("equip", -10.0, 1.7)


func _process(_dt: float) -> void:
	queue_redraw()   # players move


## Taps are read straight from the touchscreen (any finger) so a tap while another finger rests on the
## joystick still counts. This node is added after the touch controls, so it sees taps first.
func _input(event: InputEvent) -> void:
	var pos := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		pos = event.position
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_M:
			if not visible and blocked.is_valid() and blocked.call():
				return
			if visible:
				close()
			else:
				open()
			get_viewport().set_input_as_handled()
			return
		if visible and event.physical_keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
			return
	if not visible:
		if blocked.is_valid() and blocked.call():
			return
		if pos != Vector2.INF and hud != null and hud.minimap_rect().has_point(pos):
			open()
			get_viewport().set_input_as_handled()
		return
	# Open: the map owns the screen.
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		get_viewport().set_input_as_handled()
	if pos != Vector2.INF and _close_rect.grow(14.0).has_point(pos):
		close()


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, pos, s, align, width, size, maxi(size / 6, 2), Color(0, 0, 0, 0.8 * col.a))
	draw_string(_font, pos, s, align, width, size, col)


func _draw() -> void:
	if manager == null or not visible:
		return
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.05, 0.86))
	var side := sz.y - 70.0 * u
	var origin := Vector2((sz.x - side) * 0.5, 40.0 * u)
	var scale := side / FoundryMap.BOUNDS.size.x
	var my_team := manager.human_stats.team if manager.human_stats else 0
	var flip := manager.is_ffa() or manager.side_of_team(my_team) == MatchRules.Side.ATTACK
	var to_map := func(p: Vector3) -> Vector2:
		var x := (p.x - FoundryMap.BOUNDS.position.x) * scale
		var y := (p.z - FoundryMap.BOUNDS.position.y) * scale
		if not flip:
			x = side - x
			y = side - y
		return origin + Vector2(x, y)
	draw_rect(Rect2(origin, Vector2(side, side)), Color(0.1, 0.11, 0.14))
	draw_rect(Rect2(origin, Vector2(side, side)), Color(1, 1, 1, 0.25), false, 2.0)
	for k in FoundryMap.AREAS:
		var r: Array = FoundryMap.AREAS[k]
		var a: Vector2 = to_map.call(Vector3(r[0], 0, r[2]))
		var b: Vector2 = to_map.call(Vector3(r[1], 0, r[3]))
		var rect := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
		var col := Color(0.62, 0.65, 0.72, 0.8)
		if k == "site_a" or k == "site_b":
			col = Color(0.95, 0.66, 0.4, 0.85)
		elif k == "atk_spawn":
			col = Color(0.85, 0.5, 0.48, 0.8)
		elif k == "def_spawn":
			col = Color(0.45, 0.65, 0.85, 0.8)
		elif FoundryMap.ROOFED.has(k):
			col = Color(0.52, 0.55, 0.64, 0.85)   # covered rooms read a little darker
		draw_rect(rect, col)
	for k in FoundryMap.CALLOUTS:
		var r: Array = FoundryMap.AREAS[k]
		var c: Vector2 = to_map.call(Vector3((r[0] + r[1]) * 0.5, 0, (r[2] + r[3]) * 0.5))
		var w := absf(float(r[1] - r[0])) * scale
		var fs := int(clampf(w / 7.5, 10.0 * u, 16.0 * u))
		var lw := maxf(w, 78.0 * u)
		_text(c + Vector2(-lw * 0.5, fs * 0.35), FoundryMap.CALLOUTS[k], fs, Color(1, 1, 1, 0.95), HORIZONTAL_ALIGNMENT_CENTER, lw)
	for site in ["A", "B"]:
		var pt: Vector3 = manager.map.wp(FoundryMap.SITE_WAYPOINT[site])
		var p: Vector2 = to_map.call(pt)
		_text(p + Vector2(-14 * u, -22 * u), site, int(40 * u), Color(1, 0.85, 0.4))
	if manager.spike.visible or manager.spike.state == Spike.State.PLANTED:
		var sp: Vector2 = to_map.call(manager.spike.global_position)
		draw_rect(Rect2(sp - Vector2(7, 7) * u, Vector2(14, 14) * u), Color(1, 0.3, 0.25))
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
				draw_line(p, p + dir.normalized() * 22 * u, col, 3 * u)
			draw_circle(p, 8 * u, col)
			_text(p + Vector2(10 * u, -8 * u), s.display_name, int(12 * u), Color(col, 0.9))
			if s.has_spike:
				draw_arc(p, 11 * u, 0, TAU, 16, Color(1, 0.8, 0.3), 2.0 * u)
		elif manager.is_spotted(s):
			draw_circle(p, 8 * u, Color(1, 0.35, 0.3))
	# Close button
	var bs := 54.0 * u
	_close_rect = Rect2(Vector2(sz.x - bs - 24.0 * u, 20.0 * u), Vector2(bs, bs))
	draw_rect(_close_rect, Color(0.55, 0.16, 0.16, 0.95))
	draw_rect(_close_rect, Color(1, 1, 1, 0.8), false, 2.0)
	var m := bs * 0.28
	draw_line(_close_rect.position + Vector2(m, m), _close_rect.end - Vector2(m, m), Color.WHITE, 4.0 * u)
	draw_line(Vector2(_close_rect.end.x - m, _close_rect.position.y + m), Vector2(_close_rect.position.x + m, _close_rect.end.y - m), Color.WHITE, 4.0 * u)
	_text(Vector2(origin.x, origin.y - 12.0 * u), "MAP", int(20 * u), Color(1, 1, 1, 0.8))
