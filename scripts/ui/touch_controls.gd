class_name TouchControls
extends Control
## Multi-touch phone controls:
##  - Left side: floating joystick (light push = walk, full push = run)
##  - Right side: drag anywhere to aim
##  - Buttons: FIRE (also aims while dragging), second FIRE, ADS, JUMP, CROUCH, RELOAD, SWITCH
## Everything is drawn in code so it scales cleanly with any screen.

signal menu_pressed

class TButton:
	var id: String
	var label: String
	var anchor: Vector2      # 0..1 of screen
	var radius: float        # in reference pixels (720p)
	var toggle := false
	var active := false
	var touch := -1
	var center := Vector2.ZERO
	var r := 0.0
	var aims := false        # dragging this button also rotates the camera
	func _init(i: String, l: String, a: Vector2, rad: float) -> void:
		id = i; label = l; anchor = a; radius = rad

var buttons: Array[TButton] = []
var _joy_touch := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _look_touch := -1
var _look_last := Vector2.ZERO
var _last_drag: Dictionary = {}   # touch index -> last position
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	var fire := TButton.new("fire", "FIRE", Vector2(0.885, 0.70), 62)
	fire.aims = true
	var fire2 := TButton.new("fire2", "FIRE", Vector2(0.075, 0.36), 40)
	var ads := TButton.new("ads", "AIM", Vector2(0.775, 0.84), 40)
	ads.toggle = true
	var jump := TButton.new("jump", "JUMP", Vector2(0.95, 0.47), 36)
	var crouch := TButton.new("crouch", "CROUCH", Vector2(0.79, 0.57), 33)
	crouch.toggle = true
	var reload := TButton.new("reload", "R", Vector2(0.69, 0.92), 28)
	var swap := TButton.new("switch", "SWAP", Vector2(0.95, 0.24), 30)
	var menu := TButton.new("menu", "II", Vector2(0.965, 0.06), 22)
	buttons = [fire, fire2, ads, jump, crouch, reload, swap, menu]
	resized.connect(_layout)
	Settings.changed.connect(_layout)
	_layout()


func _layout() -> void:
	var sz := get_viewport_rect().size
	var unit := sz.y / 720.0 * Settings.button_scale
	for b in buttons:
		b.center = b.anchor * sz
		b.r = b.radius * unit
	queue_redraw()


func _button_at(pos: Vector2) -> TButton:
	for b in buttons:
		if pos.distance_to(b.center) <= b.r * 1.15:
			return b
	return null


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		_on_touch(event)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		_on_drag(event)
		get_viewport().set_input_as_handled()


func _on_touch(e: InputEventScreenTouch) -> void:
	var sz := get_viewport_rect().size
	if e.pressed:
		var b := _button_at(e.position)
		if b and b.touch == -1:
			b.touch = e.index
			_last_drag[e.index] = e.position
			_press(b)
		elif e.position.x < sz.x * 0.42 and _joy_touch == -1:
			_joy_touch = e.index
			_joy_origin = e.position
			_joy_pos = e.position
		elif _look_touch == -1:
			_look_touch = e.index
			_look_last = e.position
	else:
		for b in buttons:
			if b.touch == e.index:
				b.touch = -1
				_release(b)
		if e.index == _joy_touch:
			_joy_touch = -1
			PlayerInput.move = Vector2.ZERO
		if e.index == _look_touch:
			_look_touch = -1
		_last_drag.erase(e.index)
	queue_redraw()


func _on_drag(e: InputEventScreenDrag) -> void:
	var sz := get_viewport_rect().size
	if e.index == _joy_touch:
		_joy_pos = e.position
		var max_r := 90.0 * sz.y / 720.0
		var v := (_joy_pos - _joy_origin)
		if v.length() > max_r:
			# Floating joystick follows the thumb.
			_joy_origin = _joy_pos - v.normalized() * max_r
			v = v.normalized() * max_r
		var n := v / max_r
		PlayerInput.move = Vector2(n.x, -n.y)
		queue_redraw()
		return
	var aiming := e.index == _look_touch
	for b in buttons:
		if b.touch == e.index and b.aims:
			aiming = true
	if aiming:
		var last: Vector2 = _last_drag.get(e.index, e.position - e.relative)
		var delta := e.position - last
		_last_drag[e.index] = e.position
		var sens := Settings.look_sensitivity * (Settings.ads_sensitivity if PlayerInput.ads_active else 1.0)
		# 180 degrees per full screen-height swipe at sensitivity 1.0
		PlayerInput.look_delta += delta / sz.y * 180.0 * sens


func _press(b: TButton) -> void:
	match b.id:
		"fire", "fire2": PlayerInput.fire_held = true
		"ads":
			PlayerInput.ads_active = not PlayerInput.ads_active
		"jump": PlayerInput.jump_requested = true
		"crouch":
			b.active = not b.active
			PlayerInput.crouch_held = b.active
		"reload": PlayerInput.reload_requested = true
		"switch": PlayerInput.cycle_requested = true
		"menu": menu_pressed.emit()


func _release(b: TButton) -> void:
	match b.id:
		"fire", "fire2":
			var other_held := false
			for o in buttons:
				if (o.id == "fire" or o.id == "fire2") and o.touch != -1:
					other_held = true
			if not other_held:
				PlayerInput.fire_held = false


func sync_toggles() -> void:
	for b in buttons:
		if b.id == "crouch":
			b.active = PlayerInput.crouch_held
	queue_redraw()


func reset_touches() -> void:
	for b in buttons:
		b.touch = -1
	_joy_touch = -1
	_look_touch = -1
	PlayerInput.move = Vector2.ZERO
	PlayerInput.fire_held = false
	queue_redraw()


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var a := Settings.controls_opacity
	var sz := get_viewport_rect().size
	var unit := sz.y / 720.0
	# Joystick
	if _joy_touch != -1:
		var max_r := 90.0 * unit
		draw_circle(_joy_origin, max_r, Color(1, 1, 1, 0.08 * a / 0.55))
		draw_arc(_joy_origin, max_r, 0, TAU, 48, Color(1, 1, 1, 0.35 * a / 0.55), 2.0 * unit, true)
		draw_arc(_joy_origin, max_r * 0.6, 0, TAU, 40, Color(1, 1, 1, 0.12 * a / 0.55), 1.5 * unit, true)
		var knob := _joy_origin + (_joy_pos - _joy_origin).limit_length(max_r)
		draw_circle(knob, 34.0 * unit, Color(1, 1, 1, 0.55 * a / 0.55))
	else:
		var hint := Vector2(sz.x * 0.16, sz.y * 0.72)
		draw_arc(hint, 70.0 * unit, 0, TAU, 48, Color(1, 1, 1, 0.12 * a / 0.55), 2.0 * unit, true)
		draw_circle(hint, 26.0 * unit, Color(1, 1, 1, 0.12 * a / 0.55))

	for b in buttons:
		var pressed := b.touch != -1 or (b.toggle and _is_toggled(b))
		var fill := Color(1, 1, 1, (0.32 if pressed else 0.14) * a / 0.55)
		var ring := Color(1, 1, 1, (0.85 if pressed else 0.45) * a / 0.55)
		if b.id.begins_with("fire"):
			fill = Color(1.0, 0.33, 0.3, (0.55 if pressed else 0.28) * a / 0.55)
			ring = Color(1.0, 0.55, 0.5, 0.9 * a / 0.55)
		draw_circle(b.center, b.r, fill)
		draw_arc(b.center, b.r, 0, TAU, 48, ring, 2.5 * unit, true)
		var fs := int(maxf(b.r * (0.42 if b.label.length() <= 4 else 0.3), 10))
		var tsize := _font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(_font, b.center + Vector2(-tsize.x * 0.5, fs * 0.35), b.label,
			HORIZONTAL_ALIGNMENT_CENTER, -1, fs, Color(1, 1, 1, minf(1.0, a * 1.6)))


func _is_toggled(b: TButton) -> bool:
	match b.id:
		"ads": return PlayerInput.ads_active
		"crouch": return b.active
	return false
