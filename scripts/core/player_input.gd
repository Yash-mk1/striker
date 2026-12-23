extends Node
## Unified input state, filled by touch controls (phone) or keyboard/mouse
## (desktop testing). Gameplay code only reads from here. Autoloaded as `PlayerInput`.

var move := Vector2.ZERO          # x = strafe right, y = forward; length 0..1
var look_delta := Vector2.ZERO    # accumulated degrees (yaw, pitch) since last consume
var fire_held := false
var ads_active := false
var crouch_held := false
var walk_held := false
var jump_requested := false
var reload_requested := false
var switch_slot := -1             # 0 primary, 1 sidearm, 2 melee
var cycle_requested := false
var interact_held := false       # hold to plant / defuse
var buy_requested := false
var drop_requested := false
var scoreboard_held := false
var ability_slot := ""            # "C" / "Q" / "E" / "X" pressed this frame
var rift_recall := ""             # ability slot whose placed rift to recall from any distance
var held_slot := ""               # ability held in the hand ("" = none), set by AbilityInput
var held_wait := false            # held before the round: it can be used once the round starts
var held_armed := false           # taken out before the round, and the round is on: one tap uses it
var plans := {}                   # map abilities set up before the round: slot -> [{pos, radius}] (drawn on the maps and buttons)
var held_kind := ""               # "flash" or "rift"
var swipe_throw := 0              # Flashorb swipe: 1 = to the right, -1 = to the left
var put_away := false             # tapped the held flash's button again
var trap_note := ""             # what the Watcher button will do (PICK UP / PLACED / "")
var rift_note := ""               # what the Zap Rift button does right now
var comms_open := false           # the comms wheel is open (COMMS held / T held)
var comms_dir := Vector2.ZERO     # finger / mouse offset from where it opened, in wheel radii (y down)
var comms_send := false           # let go: send what comms_dir points at (Comms.pick; centre = smart ping)
var enabled := true

var _mouse_captured := false


func consume_look() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d


func consume_jump() -> bool:
	var j := jump_requested
	jump_requested = false
	return j


func consume_reload() -> bool:
	var r := reload_requested
	reload_requested = false
	return r


func consume_switch() -> int:
	var s := switch_slot
	switch_slot = -1
	return s


func consume_cycle() -> bool:
	var c := cycle_requested
	cycle_requested = false
	return c


func reset() -> void:
	move = Vector2.ZERO
	look_delta = Vector2.ZERO
	fire_held = false
	ads_active = false
	crouch_held = false
	walk_held = false
	jump_requested = false
	reload_requested = false
	switch_slot = -1
	cycle_requested = false
	drop_requested = false
	ability_slot = ""
	rift_recall = ""
	scoreboard_held = false
	interact_held = false
	held_slot = ""
	held_kind = ""
	held_wait = false
	held_armed = false
	swipe_throw = 0
	put_away = false
	comms_open = false
	comms_dir = Vector2.ZERO
	comms_send = false


# --- Desktop keyboard & mouse (for testing in the editor) -------------------

func _process(_dt: float) -> void:
	if Settings.use_touch_ui() or not enabled:
		return
	var v := Input.get_vector("move_left", "move_right", "move_back", "move_forward")
	move = v
	walk_held = Input.is_key_pressed(KEY_SHIFT)
	crouch_held = Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)
	interact_held = Input.is_key_pressed(KEY_F)
	scoreboard_held = Input.is_key_pressed(KEY_TAB)
	if _mouse_captured:
		fire_held = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


func _unhandled_input(event: InputEvent) -> void:
	if Settings.use_touch_ui() or not enabled:
		return
	if event is InputEventMouseButton and event.pressed:
		if not _mouse_captured:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			_mouse_captured = true
			get_viewport().set_input_as_handled()
			return
		if event.button_index == MOUSE_BUTTON_RIGHT:
			ads_active = not ads_active
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cycle_requested = true
	elif event is InputEventMouseMotion and _mouse_captured and comms_open:
		# The comms wheel is open: the mouse picks a slice instead of turning.
		comms_dir = (comms_dir + Vector2(event.relative.x, event.relative.y) / 120.0).limit_length(1.4)
	elif event is InputEventKey and event.physical_keycode == KEY_T and not event.echo:
		if event.pressed:
			comms_open = true
			comms_dir = Vector2.ZERO
		elif comms_open:
			comms_open = false
			comms_send = true
	elif event is InputEventMouseMotion and _mouse_captured:
		var s := Settings.mouse_sensitivity * (Settings.ads_sensitivity if ads_active else 1.0)
		look_delta += Vector2(event.relative.x, event.relative.y) * s
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_SPACE:
				ads_active = false
				jump_requested = true
			KEY_R: reload_requested = true
			KEY_1: switch_slot = 0
			KEY_2: switch_slot = 1
			KEY_3: switch_slot = 2
			KEY_4: switch_slot = 3
			KEY_Q: cycle_requested = true
			KEY_B: buy_requested = true
			KEY_H: drop_requested = true
			KEY_Z: ability_slot = "C"
			KEY_X: ability_slot = "Q"
			KEY_E: ability_slot = "E"
			KEY_V: ability_slot = "X"
			KEY_G: rift_recall = "E"
			KEY_LEFT: swipe_throw = -1
			KEY_RIGHT: swipe_throw = 1
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_mouse_captured = false


func release_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_mouse_captured = false


func consume_recall() -> String:
	var r := rift_recall
	rift_recall = ""
	return r


func consume_ability() -> String:
	var a := ability_slot
	ability_slot = ""
	return a


func consume_swipe() -> int:
	var s := swipe_throw
	swipe_throw = 0
	return s


func consume_put_away() -> bool:
	var p := put_away
	put_away = false
	return p


func consume_drop() -> bool:
	var d := drop_requested
	drop_requested = false
	return d


func consume_buy() -> bool:
	var b := buy_requested
	buy_requested = false
	return b
