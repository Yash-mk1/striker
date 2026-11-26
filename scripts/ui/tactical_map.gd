class_name TacticalMap
extends Control
## Full-screen map for map-targeted abilities (e.g. Sky Smoke, Orbital Strike).
## Tap spots on the map, then CONFIRM. Works with the match map or Training.

signal closed

var bounds := Rect2(-50, -50, 100, 100)   # world XZ shown
var areas: Array = []                       # [x0, x1, z0, z1] walkable rects to draw
var player: Node3D
var _max := 1
var _points: Array[Vector3] = []
var _cb: Callable
var _font: Font
var _confirm: Button
var _cancel: Button
var _title: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_font = ThemeDB.fallback_font
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.position = Vector2(24, 16)
	add_child(_title)
	_confirm = _btn("CONFIRM", Color(0.25, 0.7, 0.45))
	_confirm.pressed.connect(func():
		if _points.is_empty():
			return
		var pts := _points.duplicate()
		visible = false
		closed.emit()
		_cb.call(pts))
	_cancel = _btn("CANCEL", Color(0.4, 0.2, 0.2))
	_cancel.pressed.connect(func():
		visible = false
		closed.emit())
	resized.connect(_layout)


func _btn(t: String, c: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(220, 70)
	b.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	add_child(b)
	return b


func _layout() -> void:
	var sz := get_viewport_rect().size
	_confirm.position = Vector2(sz.x - 250, sz.y - 180)
	_cancel.position = Vector2(sz.x - 250, sz.y - 95)


func open(max_points: int, cb: Callable, title: String) -> void:
	_max = maxi(max_points, 1)
	_cb = cb
	_points.clear()
	_title.text = "%s  —  tap up to %d spot%s" % [title, _max, "" if _max == 1 else "s"]
	visible = true
	_layout()
	queue_redraw()


func _map_rect() -> Rect2:
	var sz := get_viewport_rect().size
	var side := minf(sz.y - 90.0, sz.x - 320.0)
	return Rect2(Vector2((sz.x - 270.0 - side) * 0.5 + 10.0, 70.0), Vector2(side, side))


func _to_screen(p: Vector3) -> Vector2:
	var r := _map_rect()
	return r.position + Vector2((p.x - bounds.position.x) / bounds.size.x, (p.z - bounds.position.y) / bounds.size.y) * r.size


func _to_world(s: Vector2) -> Vector3:
	var r := _map_rect()
	var k := (s - r.position) / r.size
	return Vector3(bounds.position.x + k.x * bounds.size.x, 0.0, bounds.position.y + k.y * bounds.size.y)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if _map_rect().has_point(event.position):
			if _points.size() >= _max:
				_points.remove_at(0)
			_points.append(_to_world(event.position))
			queue_redraw()
			accept_event()


func _draw() -> void:
	var sz := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.04, 0.06, 0.92))
	var r := _map_rect()
	draw_rect(r, Color(0.12, 0.13, 0.16))
	for a in areas:
		var p0 := _to_screen(Vector3(a[0], 0, a[2]))
		var p1 := _to_screen(Vector3(a[1], 0, a[3]))
		draw_rect(Rect2(p0, p1 - p0), Color(0.55, 0.58, 0.64, 0.55))
	if player:
		var pp := _to_screen(player.global_position)
		draw_circle(pp, 7, Color(1, 1, 0.5))
		var fwd: Vector3 = player.aim_direction() if player.has_method("aim_direction") else Vector3.FORWARD
		draw_line(pp, pp + Vector2(fwd.x, fwd.z).normalized() * 18, Color(1, 1, 0.5), 3)
	for i in _points.size():
		var sp := _to_screen(_points[i])
		draw_circle(sp, 16, Color(0.6, 0.65, 0.75, 0.6))
		draw_arc(sp, 16, 0, TAU, 24, Color.WHITE, 2)
		draw_string(_font, sp + Vector2(-5, 6), str(i + 1), HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.BLACK)
