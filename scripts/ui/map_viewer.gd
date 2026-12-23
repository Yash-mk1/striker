class_name MapViewer
extends Control
## Tap the minimap to open a big, readable map with callout names; the X button (top right) closes it.
## Same orientation as the minimap (attackers' spawn at the bottom). Read-only: nothing is placed on it.

signal finger_up(index: int)

var manager: MatchManager
var hud: MatchHud
var blocked := Callable()   # true while another full-screen menu (buy, pause, spot picker) owns taps
var _close_rect := Rect2()
var _rect := Rect2()   # where the map is drawn, kept for taps


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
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
	# Open: the map owns the screen (but a lifted thumb must still let go of its button).
	if event is InputEventScreenTouch and not event.pressed:
		finger_up.emit(event.index)
	if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		get_viewport().set_input_as_handled()
	if pos != Vector2.INF and _close_rect.grow(14.0).has_point(pos):
		close()
	elif pos != Vector2.INF and _rect.has_point(pos) and manager != null:
		_tap_map(pos)


## Tap the map to drop the marker there; tap the pin itself to take it away.
func _tap_map(pos: Vector2) -> void:
	var flip := MapPaint.upright(manager)
	var u := get_viewport_rect().size.y / 720.0
	if MapMarker.active:
		var at := MapPaint.to_screen(MapMarker.pos, _rect, flip)
		if pos.distance_to(at) < 26.0 * u or pos.distance_to(at + Vector2(0, -21 * u)) < 26.0 * u:
			MapMarker.clear()
			manager.request_marker(Vector3.ZERO, true)
			Sfx.play("equip", -10.0, 1.7)
			return
	var world := MapPaint.to_world(pos, _rect, flip)
	MapMarker.place(world, manager.round_no)
	manager.request_marker(world, false)
	Sfx.play("equip", -6.0, 1.6)


func _draw() -> void:
	if manager == null or not visible:
		return
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.05, 0.86))
	var side := sz.y - 70.0 * u
	var rect := Rect2(Vector2((sz.x - side) * 0.5, 40.0 * u), Vector2(side, side))
	_rect = rect
	var flip := MapPaint.upright(manager)
	var my_team := manager.human_stats.team if manager.human_stats else 0
	MapPaint.areas(self, rect, flip)
	MapPaint.labels(self, manager, rect, flip, u)
	MapPaint.live_smokes(self, manager.world, -1 if manager.is_ffa() else my_team, rect, flip, u, true)
	MapPaint.plans(self, rect, flip, u)
	MapPaint.people(self, manager, rect, flip, u)
	if MapMarker.active:
		MapPaint.pin(self, MapPaint.to_screen(MapMarker.pos, rect, flip), u, MapMarker.place_name())
	MapPaint.text(self, Vector2(rect.position.x, rect.end.y + 22.0 * u),
		"TAP THE MAP TO DROP A MARKER  •  TAP THE PIN AGAIN TO REMOVE IT", int(15 * u), Color(MapMarker.COLOR, 0.9))
	# Close button
	var bs := 54.0 * u
	_close_rect = Rect2(Vector2(sz.x - bs - 24.0 * u, 20.0 * u), Vector2(bs, bs))
	draw_rect(_close_rect, Color(0.55, 0.16, 0.16, 0.95))
	draw_rect(_close_rect, Color(1, 1, 1, 0.8), false, 2.0)
	var m := bs * 0.28
	draw_line(_close_rect.position + Vector2(m, m), _close_rect.end - Vector2(m, m), Color.WHITE, 4.0 * u)
	draw_line(Vector2(_close_rect.end.x - m, _close_rect.position.y + m), Vector2(_close_rect.position.x + m, _close_rect.end.y - m), Color.WHITE, 4.0 * u)
	MapPaint.text(self, Vector2(rect.position.x, rect.position.y - 12.0 * u), "MAP", int(20 * u), Color(1, 1, 1, 0.8))
