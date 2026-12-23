class_name TouchControls
extends Control
## Multi-touch phone controls:
##  - Left side: floating joystick (light push = walk, full push = run)
##  - Right side: drag anywhere to aim
##  - Buttons: FIRE (also aims while dragging), second FIRE, ADS, JUMP, CROUCH, RELOAD, SWITCH
## Everything is drawn in code so it scales cleanly with any screen.

signal menu_pressed
signal tapped(pos: Vector2)          # quick tap in the aiming area (used to pick up guns)
signal button_selected(id: String)   # layout editor

## Layout editor mode: every button is shown and can be dragged; no game input is sent.
var edit_mode := false
var selected_id := ""
var _drag_id := ""
var _tap_start := {}                 # touch index -> [position, time]

class TButton:
	var id: String
	var label: String
	var anchor: Vector2      # 0..1 of screen
	var radius: float        # in reference pixels (720p)
	var default_anchor := Vector2.ZERO
	var default_radius := 0.0
	var toggle := false
	var touch := -1
	var center := Vector2.ZERO
	var r := 0.0
	var aims := false        # dragging this button also rotates the camera
	var shown := true
	var pending := false     # Zap Rift button: tap = teleport on lift, hold = recall (decided in _process)
	var press_ms := 0
	var again := false       # this press landed on the already-held flash (lifting puts it away)
	var wide := 0.0          # > 0: rounded rectangle this many radii wide (weapon slots)
	func _init(i: String, l: String, a: Vector2, rad: float) -> void:
		id = i; label = l; anchor = a; radius = rad
		default_anchor = a; default_radius = rad

var buttons: Array[TButton] = []
## Dead (spectating): only the menu, scoreboard and NEXT (watch the next teammate) stay on screen.
## Set every frame by the match; a revive turns everything back on.
var dead := false
const DEAD_BUTTONS := ["menu", "score", "spec_next"]
var kit_provider: Callable          # returns the local player's AbilityKit (or null)
var weapon_provider: Callable       # returns the local player's WeaponController (or null)
var _joy_touch := -1
var _joy_origin := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _look_touch := -1
var _last_drag: Dictionary = {}   # touch index -> last position
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	var fire := TButton.new("fire", "FIRE", Vector2(0.888, 0.79), 62)
	fire.aims = true
	var fire2 := TButton.new("fire2", "FIRE", Vector2(0.075, 0.42), 40)
	var ads := TButton.new("ads", "AIM", Vector2(0.875, 0.475), 38)
	ads.toggle = true
	var jump := TButton.new("jump", "JUMP", Vector2(0.956, 0.658), 36)
	var crouch := TButton.new("crouch", "CROUCH", Vector2(0.787, 0.917), 33)
	crouch.toggle = true
	var reload := TButton.new("reload", "R", Vector2(0.69, 0.92), 28)
	# Weapon slots (primary / secondary / knife): tap to switch, the equipped one is lit.
	var slot_btns := []
	for spec in [["slot_0", "1", 0.40, 0.90, 27], ["slot_1", "2", 0.50, 0.90, 27], ["slot_2", "3", 0.91, 0.20, 31], ["slot_3", "4", 0.30, 0.90, 27]]:
		var sbtn := TButton.new(spec[0], spec[1], Vector2(spec[2], spec[3]), spec[4])
		sbtn.wide = 2.7
		slot_btns.append(sbtn)
	var menu := TButton.new("menu", "II", Vector2(0.965, 0.06), 22)
	# Match-only context buttons (hidden until enabled)
	var drop := TButton.new("drop", "DROP", Vector2(0.578, 0.938), 21)
	drop.shown = false
	var use := TButton.new("use", "USE", Vector2(0.5, 0.56), 36)
	use.shown = false
	var buy := TButton.new("buy", "BUY", Vector2(0.31, 0.88), 32)
	buy.shown = false
	var sb := TButton.new("score", "TAB", Vector2(0.885, 0.06), 22)
	sb.shown = false
	# Comms: tap = ping where you aim; hold and slide = the ping / quick-chat wheel.
	var cm := TButton.new("comms", "COMMS", Vector2(0.805, 0.06), 22)
	cm.shown = false
	# Spectating: watch the next living teammate.
	var nx := TButton.new("spec_next", "NEXT", Vector2(0.888, 0.79), 44)
	nx.shown = false
	buttons = [fire, fire2, ads, jump, crouch, reload, menu, use, buy, sb, cm, nx, drop]
	buttons.append_array(slot_btns)
	# Agent abilities (an arc along the bottom, left of centre)
	for spec in [["C", 0.395, 0.776], ["Q", 0.467, 0.787], ["E", 0.546, 0.79], ["X", 0.618, 0.82]]:
		var ab := TButton.new("ab_" + spec[0], spec[0], Vector2(spec[1], spec[2]), 31)
		ab.shown = false
		buttons.append(ab)
	# Kill banner: not a button; listed so the layout editor can move/resize it (the HUD draws it).
	var kb := TButton.new(KillBanner.ID, "KILL", KillBanner.DEFAULT_ANCHOR, KillBanner.RADIUS)
	kb.shown = false
	buttons.append(kb)
	# FPS counter line: same idea, so it can be dragged out from under a notch or the minimap.
	var fl := TButton.new(FpsLine.ID, "FPS", FpsLine.DEFAULT_ANCHOR, FpsLine.RADIUS)
	fl.wide = FpsLine.WIDE
	fl.shown = false
	buttons.append(fl)
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # keeps the shrunk ability icons smooth
	_joy_layer = Control.new()
	_joy_layer.name = "Joystick"
	_joy_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_joy_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_layer.show_behind_parent = true
	_joy_layer.draw.connect(func(): _draw_joystick(_joy_layer))
	add_child(_joy_layer)
	resized.connect(_layout)
	Settings.changed.connect(_layout)
	_layout()


func _layout() -> void:
	var sz := get_viewport_rect().size
	var unit := sz.y / 720.0 * Settings.button_scale
	for b in buttons:
		# Player's custom layout (Settings > Edit button layout) overrides the defaults.
		var o: Array = Settings.button_layout.get(b.id, [])
		if o.size() == 3:
			b.anchor = Vector2(float(o[0]), float(o[1]))
			b.radius = b.default_radius * float(o[2])
		else:
			b.anchor = b.default_anchor
			b.radius = b.default_radius
		b.center = b.anchor * sz
		b.r = b.radius * unit
	_painted = []        # new size or settings: repaint at the next check


## Current layout as saved in Settings (only buttons that differ from the default).
func layout_snapshot() -> Dictionary:
	var out := {}
	for b in buttons:
		var sc := b.radius / maxf(b.default_radius, 0.01)
		if b.anchor.distance_to(b.default_anchor) > 0.002 or absf(sc - 1.0) > 0.01:
			out[b.id] = [b.anchor.x, b.anchor.y, sc]
	return out


func set_button_scale(id: String, sc: float) -> void:
	for b in buttons:
		if b.id == id:
			b.radius = b.default_radius * sc
			Settings.button_layout[id] = [b.anchor.x, b.anchor.y, sc]
	_layout()
	queue_redraw()


func set_shown(id: String, on: bool) -> void:
	if dead and not edit_mode and not (id in DEAD_BUTTONS):
		on = false
	for b in buttons:
		if b.id == id and b.shown != on:
			b.shown = on
			if not on and b.touch != -1:
				b.touch = -1
				_release(b)


func _button_at(pos: Vector2) -> TButton:
	for b in buttons:
		if not b.shown:
			continue
		if b.wide > 0.0:
			var d := (pos - b.center).abs()
			if d.x <= b.r * b.wide * 0.55 and d.y <= b.r * 0.9:
				return b
		elif pos.distance_to(b.center) <= b.r * 1.15:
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
	if edit_mode:
		_edit_touch(e)
		return
	if e.pressed:
		_tap_start[e.index] = [e.position, Time.get_ticks_msec()]
	else:
		# A quick tap in the aiming area (not a drag) = "tap on the world" (pick up a gun...).
		if _tap_start.has(e.index) and e.index == _look_touch:
			var st: Array = _tap_start[e.index]
			if Time.get_ticks_msec() - int(st[1]) < 280 and (st[0] as Vector2).distance_to(e.position) < 22.0 * sz.y / 720.0:
				tapped.emit(e.position)
		_tap_start.erase(e.index)
	if e.pressed:
		_swipes.erase(e.index)
		var b := _button_at(e.position)
		if b and b.touch == -1:
			b.touch = e.index
			_last_drag[e.index] = e.position
			_press(b)
		elif dead:
			pass    # spectating: no walking or aiming
		elif e.position.x < sz.x * 0.42 and _joy_touch == -1:
			_joy_touch = e.index
			_joy_origin = e.position
			_joy_pos = e.position
		elif _look_touch == -1:
			_look_touch = e.index
	else:
		let_go(e.index)
	queue_redraw()
	_joy_layer.queue_redraw()


## A finger left the screen. The full-screen maps call this too: they swallow touches while open, and a thumb
## lifted under one used to leave you running by yourself, with a dead joystick or FIRE button afterwards.
func let_go(index: int) -> void:
	for b in buttons:
		if b.touch == index:
			b.touch = -1
			_release(b)
	if index == _joy_touch:
		_joy_touch = -1
		PlayerInput.move = Vector2.ZERO
	if index == _look_touch:
		_look_touch = -1
	_tap_start.erase(index)
	_last_drag.erase(index)
	_swipes.erase(index)


func _edit_touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		var b := _button_at(e.position)
		_drag_id = b.id if b else ""
		if b:
			selected_id = b.id
			button_selected.emit(b.id)
	else:
		if _drag_id != "":
			for b in buttons:
				if b.id == _drag_id:
					Settings.button_layout[b.id] = [b.anchor.x, b.anchor.y, b.radius / maxf(b.default_radius, 0.01)]
		_drag_id = ""
	queue_redraw()


func _on_drag(e: InputEventScreenDrag) -> void:
	var sz := get_viewport_rect().size
	if edit_mode:
		for b in buttons:
			if b.id == _drag_id:
				b.anchor = Vector2(clampf(e.position.x / sz.x, 0.03, 0.97), clampf(e.position.y / sz.y, 0.05, 0.95))
				b.center = b.anchor * sz
		queue_redraw()
		return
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
		_joy_layer.queue_redraw()
		return
	for b in buttons:
		if b.id == "comms" and b.touch == e.index and PlayerInput.comms_open:
			# Sliding off the COMMS button picks a slice of the wheel (a wheel radius = 110 px at 720p).
			PlayerInput.comms_dir = ((e.position - b.center) / (110.0 * sz.y / 720.0)).limit_length(1.4)
			return
	if _flash_swipe(e, sz):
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


const SWIPE_FRACTION := 0.065    # of the screen height: how far a sideways swipe must travel to throw
const SWIPE_SPENT := Vector2.INF
var _swipes := {}               # touch index -> distance travelled so far (SWIPE_SPENT once it threw)
var _swipe_held := ""


## Flashorb: a sideways swipe throws it, curving the way the finger moved. It counts from the
## flash button itself (press and slide in one go) or, while the flare is in your hand, from
## anywhere on the aiming side. While the flare is held those swipes don't turn the view.
func _flash_swipe(e: InputEventScreenDrag, sz: Vector2) -> bool:
	if _swipe_held != PlayerInput.held_slot:
		_swipe_held = PlayerInput.held_slot
		for k in _swipes.keys():
			if _swipes[k] != SWIPE_SPENT:
				_swipes.erase(k)
	var on_button := false
	for b in buttons:
		if b.touch == e.index and _is_flash_button(b):
			on_button = true
	var held_look := PlayerInput.held_kind == "flash" and e.index == _look_touch
	if not on_button and not held_look and _swipes.get(e.index) != SWIPE_SPENT:
		return false
	var last: Vector2 = _last_drag.get(e.index, e.position - e.relative)
	_last_drag[e.index] = e.position
	if _swipes.get(e.index) == SWIPE_SPENT:
		return true    # this finger already threw: nothing more until it lifts
	var gone: Vector2 = _swipes.get(e.index, Vector2.ZERO) + (e.position - last)
	if gone.length() >= SWIPE_FRACTION * sz.y:
		if absf(gone.x) > absf(gone.y):
			PlayerInput.swipe_throw = 1 if gone.x > 0.0 else -1
			_swipes[e.index] = SWIPE_SPENT
			for b in buttons:
				if b.touch == e.index:
					b.again = false
			return true
		gone = Vector2.ZERO   # mostly up or down: not a throw, start measuring again
	_swipes[e.index] = gone
	return true


func _is_flash_button(b: TButton) -> bool:
	if not b.id.begins_with("ab_") or not kit_provider.is_valid():
		return false
	var kit: AbilityKit = kit_provider.call()
	return kit != null and str(kit.ability(b.id.substr(3)).get("type", "")) == "curveball"


func _press(b: TButton) -> void:
	match b.id:
		"fire", "fire2": PlayerInput.fire_held = true
		"ads":
			PlayerInput.ads_active = not PlayerInput.ads_active
		"jump":
			# Jumping leaves the scope, and a crouched player stands up as they jump.
			PlayerInput.ads_active = false
			PlayerInput.crouch_held = false
			PlayerInput.jump_requested = true
		"crouch":
			PlayerInput.crouch_held = not PlayerInput.crouch_held    # the button lights from this, so a respawn clears both
		"reload": PlayerInput.reload_requested = true
		"spec_next": PlayerInput.cycle_requested = true
		"slot_0": PlayerInput.switch_slot = 0
		"slot_1": PlayerInput.switch_slot = 1
		"slot_2": PlayerInput.switch_slot = 2
		"slot_3": PlayerInput.switch_slot = 3
		"menu": menu_pressed.emit()
		"use": PlayerInput.interact_held = true
		"buy": PlayerInput.buy_requested = true
		"drop": PlayerInput.drop_requested = true
		"score": PlayerInput.scoreboard_held = true
		"comms":
			PlayerInput.comms_open = true
			PlayerInput.comms_dir = Vector2.ZERO
		_:
			if b.id.begins_with("ab_"):
				b.again = PlayerInput.held_kind == "flash" and PlayerInput.held_slot == b.id.substr(3)
				if not b.again:
					if PlayerInput.rift_note in ["TELEPORT", "TOO FAR", "PICK UP"] and _is_rift(b):
						b.pending = true
						b.press_ms = Time.get_ticks_msec()
					else:
						PlayerInput.ability_slot = b.id.substr(3)


func _is_rift(b: TButton) -> bool:
	var kit: AbilityKit = kit_provider.call() if kit_provider.is_valid() else null
	return kit != null and str(kit.ability(b.id.substr(3)).get("type", "")) == "rendezvous"


func _release(b: TButton) -> void:
	if b.pending:
		b.pending = false   # lifted before the recall hold finished: a normal tap (teleport / pick up)
		PlayerInput.ability_slot = b.id.substr(3)
	if b.again:
		b.again = false
		PlayerInput.put_away = true   # tapped the held flare's button again without swiping
	match b.id:
		"use": PlayerInput.interact_held = false
		"score": PlayerInput.scoreboard_held = false
		"comms":
			if PlayerInput.comms_open:
				PlayerInput.comms_open = false
				PlayerInput.comms_send = true
		"fire", "fire2":
			var other_held := false
			for o in buttons:
				if (o.id == "fire" or o.id == "fire2") and o.touch != -1:
					other_held = true
			if not other_held:
				PlayerInput.fire_held = false


func reset_touches() -> void:
	for b in buttons:
		b.touch = -1
	_joy_touch = -1
	_look_touch = -1
	_swipes.clear()
	for b in buttons:
		b.again = false
	PlayerInput.move = Vector2.ZERO
	PlayerInput.fire_held = false
	PlayerInput.interact_held = false
	PlayerInput.scoreboard_held = false
	queue_redraw()
	if _joy_layer:
		_joy_layer.queue_redraw()


var _redraw_acc := 0.0
const REDRAW_EVERY := 0.03     # s: how often the overlay checks whether anything on it changed (touches repaint at once)
const REFRESH_EVERY := 0.5     # s: repaint anyway this often, in case something was missed
var _refresh_acc := 0.0
var _painted: Array = []       # what the last repaint showed (see _state)
var _joy_layer: Control
var draws := 0                 # full repaints so far (tests)


## Repaints the buttons only when something they show has changed.
func _maybe_redraw(dt: float) -> void:
	_redraw_acc += dt
	_refresh_acc += dt
	if _redraw_acc < REDRAW_EVERY:
		return
	_redraw_acc = 0.0
	var now := _state()
	if now == _painted and _refresh_acc < REFRESH_EVERY:
		return
	_painted = now
	_refresh_acc = 0.0
	queue_redraw()
	_joy_layer.queue_redraw()


## Everything the buttons draw that can change without a touch.
func _state() -> Array:
	var out := [dead, Settings.controls_opacity, PlayerInput.ads_active, PlayerInput.rift_note, PlayerInput.trap_note]
	var kit: AbilityKit = kit_provider.call() if kit_provider.is_valid() else null
	var wc = weapon_provider.call() if weapon_provider.is_valid() else null
	if wc != null:
		out.append(wc.current)
		for sl in wc.slots:
			out.append("" if sl == null else str(sl.def.get("id", "")))
	for b in buttons:
		if not b.shown:
			out.append(false)
			continue
		out.append_array([b.touch, _is_toggled(b), b.label, b.center, b.r])
		if kit != null and b.id.begins_with("ab_"):
			var slot := b.id.substr(3)
			out.append_array([kit.agent.get("id", ""), kit.can_use(slot), kit.charges.get(slot, 0), ceili(float(kit.recharge_left.get(slot, 0.0))), _plan_note() if PlayerInput.plans.has(slot) else ""])
	if kit != null:
		out.append_array([kit.ult_points, kit.ult_needed(), kit.unlimited])
	return out
var _slot_box: StyleBoxFlat


func _process(_dt: float) -> void:
	if edit_mode:
		for b in buttons:
			b.shown = true
		queue_redraw()
		return
	var kit: AbilityKit = kit_provider.call() if kit_provider.is_valid() else null
	if dead != _was_dead:
		_was_dead = dead
		_set_dead(dead)
	if dead:
		_maybe_redraw(_dt)
		return
	for b in buttons:
		if b.id.begins_with("ab_"):
			b.shown = kit != null
		elif b.id == KillBanner.ID or b.id == FpsLine.ID:
			b.shown = false
		elif b.id == "slot_3":
			# The ultimate weapon (Deon's Innate Hunter...) gets its own button while you carry one.
			# No separate box any more: tapping the ultimate icon takes the weapon out again.
			b.shown = false
	for b in buttons:
		if b.pending and Time.get_ticks_msec() - b.press_ms >= 450:
			b.pending = false   # held long enough: recall the rift from wherever it is
			PlayerInput.rift_recall = b.id.substr(3)
	_maybe_redraw(_dt)


var _was_dead := false
var _alive_shown := {}      # id -> shown, remembered when you die so a revive puts it all back


func _set_dead(on: bool) -> void:
	if on:
		_alive_shown.clear()
		for b in buttons:
			_alive_shown[b.id] = b.shown
			set_shown(b.id, b.id in DEAD_BUTTONS and (b.id != "score" or b.shown))
		set_shown("spec_next", true)
		_joy_touch = -1
		_look_touch = -1
		PlayerInput.reset()
	else:
		for b in buttons:
			set_shown(b.id, bool(_alive_shown.get(b.id, b.shown)) and b.id != "spec_next")
	queue_redraw()
	_joy_layer.queue_redraw()


## Weapon slot: rounded box with the gun's silhouette and name; lit when equipped.
func _draw_slot(b: TButton, a: float, unit: float) -> void:
	var idx := int(b.id.substr(5))
	var def := {}
	var equipped := false
	var wc = weapon_provider.call() if weapon_provider.is_valid() else null
	if wc != null:
		if idx < wc.slots.size() and wc.slots[idx] != null:
			def = wc.slots[idx].def
		equipped = wc.current == idx
	if edit_mode and def.is_empty():
		def = GameData.weapon(["raptor", "sidekick", "knife", "innate_hunter"][idx])
	var w := b.r * b.wide
	var h := b.r * 1.55
	var rect := Rect2(b.center - Vector2(w, h) * 0.5, Vector2(w, h))
	if _slot_box == null:
		_slot_box = StyleBoxFlat.new()
	var sb := _slot_box
	sb.set_corner_radius_all(int(8 * unit))
	sb.bg_color = Color(1.0, 0.82, 0.35, 0.3 * a / 0.55) if equipped else Color(0, 0, 0, 0.32 * a / 0.55)
	sb.border_color = Color(1.0, 0.82, 0.35, 0.95 * a / 0.55) if equipped else Color(1, 1, 1, 0.4 * a / 0.55)
	sb.set_border_width_all(int(maxf(2.5 * unit, 1.0)) if equipped else int(maxf(1.5 * unit, 1.0)))
	draw_style_box(sb, rect)
	if edit_mode and b.id == selected_id:
		draw_rect(rect.grow(5 * unit), Color(1.0, 0.8, 0.3), false, 3.0 * unit)
	var fs := int(maxf(h * 0.24, 9.0))
	draw_string(_font, rect.position + Vector2(5 * unit, fs + 2 * unit), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(1, 1, 1, 0.75 * a / 0.55))
	if def.is_empty():
		draw_string(_font, rect.position + Vector2(0, h * 0.62), "EMPTY", HORIZONTAL_ALIGNMENT_CENTER, w, fs,
			Color(1, 1, 1, 0.35 * a / 0.55))
		return
	var col := Color(1, 1, 1, (1.0 if equipped else 0.7) * a / 0.55)
	WeaponIcons.draw(self, Rect2(rect.position + Vector2(w * 0.2, h * 0.1), Vector2(w * 0.72, h * 0.55)), WeaponIcons.kind_of(def), col)
	draw_string(_font, rect.position + Vector2(0, h * 0.93), str(def.get("name", "")).to_upper(), HORIZONTAL_ALIGNMENT_CENTER, w,
		int(maxf(h * 0.2, 8.0)), col)


## The stick lives on its own layer: it follows the thumb every frame, and used to repaint every button with it.
func _draw_joystick(on: Control) -> void:
	var a := Settings.controls_opacity
	var sz := get_viewport_rect().size
	var unit := sz.y / 720.0
	# Joystick
	if _joy_touch != -1:
		var max_r := 90.0 * unit
		on.draw_circle(_joy_origin, max_r, Color(1, 1, 1, 0.08 * a / 0.55))
		on.draw_arc(_joy_origin, max_r, 0, TAU, 48, Color(1, 1, 1, 0.35 * a / 0.55), 2.0 * unit, true)
		on.draw_arc(_joy_origin, max_r * 0.6, 0, TAU, 40, Color(1, 1, 1, 0.12 * a / 0.55), 1.5 * unit, true)
		var knob := _joy_origin + (_joy_pos - _joy_origin).limit_length(max_r)
		on.draw_circle(knob, 34.0 * unit, Color(1, 1, 1, 0.55 * a / 0.55))
	elif not dead:      # spectating: no joystick
		var hint := Vector2(sz.x * 0.16, sz.y * 0.72)
		on.draw_arc(hint, 70.0 * unit, 0, TAU, 48, Color(1, 1, 1, 0.12 * a / 0.55), 2.0 * unit, true)
		on.draw_circle(hint, 26.0 * unit, Color(1, 1, 1, 0.12 * a / 0.55))


func _draw() -> void:
	draws += 1
	var a := Settings.controls_opacity
	var sz := get_viewport_rect().size
	var unit := sz.y / 720.0
	for b in buttons:
		if not b.shown:
			continue
		if b.id == FpsLine.ID:
			# Layout editor preview of the FPS counter.
			FpsLine.draw(self, _font, b.center, b.r, FpsLine.SAMPLE)
			if b.id == selected_id:
				draw_rect(FpsLine.rect(_font, b.center, b.r, FpsLine.SAMPLE).grow(4.0 * unit), Color(1.0, 0.8, 0.3), false, 3.0 * unit)
			continue
		if b.wide > 0.0:
			_draw_slot(b, a, unit)
			continue
		if b.id == KillBanner.ID:
			# Layout editor preview of the kill banner (headshot version).
			KillBanner.draw_badge(self, b.center, b.r, true, 1.0, 2)
			if b.id == selected_id:
				draw_arc(b.center, b.r + 6.0 * unit, 0, TAU, 48, Color(1.0, 0.8, 0.3), 3.0 * unit, true)
			continue
		var pressed := b.touch != -1 or (b.toggle and _is_toggled(b))
		var fill := Color(1, 1, 1, (0.32 if pressed else 0.14) * a / 0.55)
		var ring := Color(1, 1, 1, (0.85 if pressed else 0.45) * a / 0.55)
		if b.id.begins_with("fire"):
			fill = Color(1.0, 0.33, 0.3, (0.55 if pressed else 0.28) * a / 0.55)
			ring = Color(1.0, 0.55, 0.5, 0.9 * a / 0.55)
		elif b.id == "use":
			fill = Color(1.0, 0.8, 0.25, (0.6 if pressed else 0.32) * a / 0.55)
			ring = Color(1.0, 0.85, 0.4, 0.95 * a / 0.55)
		draw_circle(b.center, b.r, fill)
		draw_arc(b.center, b.r, 0, TAU, 48, ring, 2.5 * unit, true)
		if edit_mode and b.id == selected_id:
			draw_arc(b.center, b.r + 6.0 * unit, 0, TAU, 48, Color(1.0, 0.8, 0.3), 3.0 * unit, true)
		if edit_mode and b.id.begins_with("ab_"):
			# The layout editor shows the icons of the agent you played last.
			var last := str(GameData.match_setup.get("agent", ""))
			if last == "" and not GameData.agent_order.is_empty():
				last = GameData.agent_order[0]
			_draw_icon(GameData.ability_icon(last, b.id.substr(3)), b.center, b.r, Color.WHITE)
			continue
		if b.id.begins_with("ab_"):
			_draw_ability(b, a, unit)
			continue
		var ink := Color(1, 1, 1, minf(1.0, a * 1.6))
		if ButtonIcons.draw(self, b.id, b.center, b.r, ink):
			continue
		var fs := int(maxf(b.r * (0.42 if b.label.length() <= 4 else 0.3), 10))
		var tsize := _font.get_string_size(b.label, HORIZONTAL_ALIGNMENT_CENTER, -1, fs)
		draw_string(_font, b.center + Vector2(-tsize.x * 0.5, fs * 0.35), b.label,
			HORIZONTAL_ALIGNMENT_CENTER, -1, fs, ink)


func _is_toggled(b: TButton) -> bool:
	match b.id:
		"ads": return PlayerInput.ads_active
		"crouch": return PlayerInput.crouch_held
	return false



func _draw_icon(tex: Texture2D, center: Vector2, r: float, tint: Color) -> void:
	if tex == null:
		return
	var side := r * 1.34
	draw_texture_rect(tex, Rect2(center - Vector2(side, side) * 0.5, Vector2(side, side)), false, tint)


## A map ability set up before the round: does a tap use it now, or is it still waiting?
func _plan_note() -> String:
	return "PLACED" if AbilityWorld.current != null and AbilityWorld.current.waiting_for_round() else "TAP TO USE"


func _draw_ability(b: TButton, a: float, unit: float) -> void:
	var kit: AbilityKit = kit_provider.call() if kit_provider.is_valid() else null
	if kit == null:
		return
	var slot := b.id.substr(3)
	var kind := str(kit.ability(slot).get("type", ""))
	# A placed Watcher you're standing near lights its button up again, even with no charges left.
	var ready := kit.can_use(slot) or (kind == "trap" and PlayerInput.trap_note == "PICK UP")
	var col := Color(0.45, 0.85, 1.0) if slot != "X" else Color(1.0, 0.8, 0.3)
	draw_circle(b.center, b.r, Color(col, (0.4 if b.touch != -1 else 0.22) * a / 0.55) if ready else Color(0.2, 0.2, 0.22, 0.4 * a / 0.55))
	draw_arc(b.center, b.r, 0, TAU, 40, Color(col, (0.95 if ready else 0.35) * a / 0.55), 2.2 * unit, true)
	var recharging := float(kit.recharge_left.get(slot, 0.0)) if slot != "X" else 0.0
	var counting := recharging > 0.0 and int(kit.charges.get(slot, 0)) <= 0
	_draw_icon(GameData.ability_icon(str(kit.agent.get("id", "")), slot), b.center, b.r,
		Color(1, 1, 1, 0.96 if ready else (0.22 if counting else 0.4)))
	if slot == "X":
		var k := float(kit.ult_points) / float(maxi(kit.ult_needed(), 1)) if not kit.unlimited else 1.0
		draw_arc(b.center, b.r + 4 * unit, -PI * 0.5, -PI * 0.5 + TAU * k, 40, Color(1, 0.8, 0.3, 0.95), 3 * unit, true)
		var txt := "%d/%d" % [kit.ult_points, kit.ult_needed()] if not kit.unlimited else "READY"
		draw_string(_font, b.center + Vector2(-b.r, b.r + 16 * unit), txt, HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, int(12 * unit), Color(1, 0.85, 0.4))
	else:
		var n := int(kit.charges.get(slot, 0))
		var cap := kit.max_charges(slot)
		for i in cap:
			var px := b.center + Vector2((i - (cap - 1) * 0.5) * 9 * unit, b.r + 8 * unit)
			draw_circle(px, 3 * unit, Color(col, 0.95) if i < n else Color(1, 1, 1, 0.25))
		if counting:
			# Nothing left until it recharges: the seconds sit big on the dimmed icon.
			var big := int(b.r * 0.72)
			var at := b.center + Vector2(-b.r, big * 0.36)
			draw_string_outline(_font, at, "%d" % ceili(recharging), HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, big, int(maxf(5 * unit, 2)), Color(0, 0, 0, 0.8))
			draw_string(_font, at, "%d" % ceili(recharging), HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, big, Color.WHITE)
		elif recharging > 0.0 and n < cap:
			draw_string(_font, b.center + Vector2(-b.r, -b.r - 4 * unit), "%ds" % ceili(recharging), HORIZONTAL_ALIGNMENT_CENTER, b.r * 2, int(12 * unit), Color(1, 1, 1, 0.8))
		# Zap Rift and a placed Watcher say what a tap will do right now.
		var note := PlayerInput.rift_note if kind == "rendezvous" else (PlayerInput.trap_note if kind == "trap" else "")
		if note != "":
			var note_at := b.center + Vector2(-b.r * 2, b.r + 27 * unit)
			var note_col := Color(1.0, 0.5, 0.45) if note == "TOO FAR" else (Color(1, 1, 1, 0.75) if note == "PLACED" else Color(1.0, 0.86, 0.45))
			draw_string_outline(_font, note_at, note, HORIZONTAL_ALIGNMENT_CENTER, b.r * 4, int(14 * unit), int(maxf(4 * unit, 2)), Color(0, 0, 0, 0.85))
			draw_string(_font, note_at, note, HORIZONTAL_ALIGNMENT_CENTER, b.r * 4, int(14 * unit), note_col)
			if kind == "rendezvous" and note in ["TELEPORT", "TOO FAR"]:
				draw_string(_font, note_at + Vector2(0, 15 * unit), "HOLD: RECALL", HORIZONTAL_ALIGNMENT_CENTER, b.r * 4, int(11 * unit), Color(1, 1, 1, 0.7))
	if PlayerInput.plans.has(slot):
		var plan := _plan_note()
		var plan_at := b.center + Vector2(-b.r * 2, b.r + (31 if slot == "X" else 27) * unit)
		draw_string_outline(_font, plan_at, plan, HORIZONTAL_ALIGNMENT_CENTER, b.r * 4, int(14 * unit), int(maxf(4 * unit, 2)), Color(0, 0, 0, 0.85))
		draw_string(_font, plan_at, plan, HORIZONTAL_ALIGNMENT_CENTER, b.r * 4, int(14 * unit), Color(0.65, 0.92, 1.0) if plan == "PLACED" else Color(1.0, 0.86, 0.45))
