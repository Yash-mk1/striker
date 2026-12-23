extends Node3D
## Bot match scene: creates the MatchManager from GameData.match_setup and the match UI.

var manager: MatchManager
var hud: Hud
var match_hud: MatchHud
var touch: TouchControls
var buy_menu: BuyMenu
var pause: Control
var tactical: TacticalMap
var map_view: MapViewer
var ability_input: AbilityInput
var end_actions: Control      # the results screen's buttons (shown once the match is over)


func _ready() -> void:
	if GameData.mode(str(GameData.match_setup.get("mode", ""))).get("free_for_all", false):
		manager = DeathmatchManager.new()
	else:
		manager = MatchManager.new()
	manager.name = "Match"
	add_child(manager)
	manager.setup(GameData.match_setup)

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	hud.player = manager.human
	hud.world = manager.world
	ui.add_child(hud)
	match_hud = MatchHud.new()
	match_hud.manager = manager
	ui.add_child(match_hud)
	if manager.human_stats:
		match_hud.career = CareerTracker.attach(manager)   # this match goes into your Career record
	touch = TouchControls.new()
	touch.visible = Settings.use_touch_ui()
	ui.add_child(touch)
	touch.set_shown("score", true)
	touch.set_shown("comms", not manager.is_ffa())
	touch.kit_provider = func(): return manager.human.kit if manager.human and not manager.is_ffa() else null
	touch.weapon_provider = func(): return manager.human.weapons if manager.human else null
	tactical = TacticalMap.new()
	tactical.bounds = FoundryMap.BOUNDS
	tactical.manager = manager
	tactical.world = manager.world
	tactical.finger_up.connect(touch.let_go)
	ui.add_child(tactical)
	map_view = MapViewer.new()
	map_view.manager = manager
	map_view.hud = match_hud
	map_view.blocked = func(): return tactical.visible or buy_menu.visible or pause.visible \
		or manager.phase == MatchManager.Phase.MATCH_END
	map_view.finger_up.connect(touch.let_go)
	ui.add_child(map_view)
	ability_input = AbilityInput.new()
	ability_input.player = manager.human
	ability_input.world = manager.world
	ability_input.tactical = tactical
	add_child(ability_input)
	buy_menu = BuyMenu.new()
	buy_menu.manager = manager
	ui.add_child(buy_menu)
	end_actions = _build_end_actions()
	ui.add_child(end_actions)
	pause = _build_pause()
	ui.add_child(pause)

	touch.menu_pressed.connect(_open_pause)
	touch.tapped.connect(_on_world_tap)
	manager.round_started.connect(func(_r):
		if manager.human_stats and manager.human_stats.alive:
			_open_buy())
	PerfGovernor.attach(self, get_viewport(), manager.map.sun)
	EffectsPool.warm_up.call_deferred(manager.human.camera if manager.human else null)
	if Net.online:
		Net.register_match(manager)
	else:
		_open_buy.call_deferred()


func _process(_dt: float) -> void:
	if manager.phase == MatchManager.Phase.MATCH_END:
		_show_results()
		return
	if manager.human == null:
		return
	var hs := manager.human_stats
	var can_use := false
	if hs.alive and manager.phase == MatchManager.Phase.COMBAT:
		if hs.has_spike and FoundryMap.plant_site_at(manager.human.global_position) != "":
			can_use = true
		elif manager.spike.state == Spike.State.PLANTED and hs.team != manager.attacking_team() \
				and manager.human.global_position.distance_to(manager.spike.global_position) < 2.2:
			can_use = true
		elif manager.orb_near(manager.human) >= 0:
			can_use = true     # ultimate orb
	# Dead: the buttons go away (only menu, scoreboard and NEXT stay) and quick chat is off.
	# A Shifa revive flips this back and every button returns.
	touch.dead = not hs.alive
	touch.set_shown("use", can_use)
	touch.set_shown("buy", manager.human_can_buy())
	if not hs.alive:
		PlayerInput.comms_open = false
		PlayerInput.comms_send = false
	if PlayerInput.comms_send:
		PlayerInput.comms_send = false
		_send_comm()
	var gun: WeaponState = manager.human.weapons.slots[0]
	touch.set_shown("drop", hs.alive and gun != null and manager.human.weapons.current == 0 and manager.can_drop())
	if PlayerInput.consume_drop():
		manager.request_drop()
	if PlayerInput.consume_buy() and manager.human_can_buy():
		if buy_menu.visible:
			buy_menu.visible = false
		else:
			_open_buy()
	# Hide the touch controls while a menu needs taps.
	var menu_open := buy_menu.visible or pause.visible or tactical.visible or map_view.visible
	touch.visible = Settings.use_touch_ui() and not menu_open
	if menu_open:
		PlayerInput.fire_held = false


## The comms wheel was let go: send the chosen comm. Aimed pings go where the crosshair points
## (an enemy right under it makes a tap an ENEMY SPOTTED ping on that enemy).
func _send_comm() -> void:
	var hs := manager.human_stats
	if manager.is_ffa() or hs == null:
		return
	var pick := Comms.pick(PlayerInput.comms_dir)
	PlayerInput.comms_dir = Vector2.ZERO
	var id: String = Comms.LOOK.id if pick == -1 else str(Comms.WHEEL[pick].id)
	var at := str(Comms.info(id).get("at", ""))
	var h := manager.human
	var pos := h.global_position
	if at == "aim" or pick == -1:
		var eye := h.eye_position()
		var dir := h.aim_direction()
		var hit := h.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(eye, eye + dir * Comms.RANGE, 1))
		pos = hit.position if not hit.is_empty() else eye + dir * 30.0
		# An enemy right under the crosshair, in plain sight: ping them.
		var best: Node3D = null
		var best_dot := 0.995
		for b in manager.enemies_of(hs.team):
			if not b.health.alive or b.get("intangible") == true:
				continue
			var chest: Vector3 = b.global_position + Vector3(0, 1.2, 0)
			var dot := dir.dot((chest - eye).normalized())
			if dot > best_dot and eye.distance_to(chest) < Comms.RANGE:
				var block := h.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, chest, 1))
				if block.is_empty():
					best = b
					best_dot = dot
		if best and (pick == -1 or id == "enemy"):
			id = "enemy"
			pos = best.global_position
	if pos.y < 0.0:
		pos.y = 0.0
	manager.request_comm(id, pos)


## Match over: no game controls or menus, only the results and the way out.
## The buttons appear after the MVP moment (which a tap skips).
func _show_results() -> void:
	touch.visible = false
	buy_menu.visible = false
	tactical.visible = false
	map_view.close()
	PlayerInput.fire_held = false
	PlayerInput.release_mouse()
	end_actions.visible = not is_instance_valid(match_hud.ceremony)


## Where the results button goes: the host takes the whole room back to the lobby, an offline
## player goes back to the main screen, and a friend can only leave (the host moves the room).
func leave_results() -> void:
	if Net.is_host():
		Net.return_to_lobby()
		return
	Net.leave()
	LoadingScreen.go(get_tree(), "res://scenes/main.tscn")


func _build_end_actions() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	var col := VBoxContainer.new()
	col.anchor_left = 0.0
	col.anchor_right = 1.0
	col.anchor_top = 0.795
	col.anchor_bottom = 0.985
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)
	var client := Net.online and not Net.is_host()
	var b := Button.new()
	b.name = "LeaveResults"
	b.text = "LEAVE ROOM" if client else "BACK TO LOBBY"
	b.custom_minimum_size = Vector2(460, 78)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 30)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.28, 0.3, 0.36) if client else Color(0.93, 0.27, 0.3)
	sb.set_corner_radius_all(10)
	var sbp := sb.duplicate() as StyleBoxFlat
	sbp.bg_color = sb.bg_color.darkened(0.25)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sbp)
	b.pressed.connect(leave_results)
	col.add_child(b)
	var note := Label.new()
	if client:
		note.text = "Waiting for the host to take everyone back to the lobby..."
	elif Net.is_host():
		note.text = "Brings everyone in the room back with you"
	note.visible = note.text != ""
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 17)
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	col.add_child(note)
	return root


func _open_buy() -> void:
	if manager.human_can_buy():
		touch.reset_touches()
		buy_menu.open()


## Phone call, notification shade, app switch: the fingers are gone without a "lifted" event, so let go of everything.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		PlayerInput.reset()
		if touch:
			touch.reset_touches()


## Android Back (see Back): a full-screen map closes first...
func back_first() -> bool:
	if map_view.visible:
		map_view.close()
		return true
	if tactical.visible:
		tactical.cancel()
		return true
	return false


## ...then any open menu, and with nothing open it pauses.
func on_back() -> void:
	if manager.phase != MatchManager.Phase.MATCH_END:
		_open_pause()


func _open_pause() -> void:
	touch.reset_touches()
	PlayerInput.release_mouse()
	pause.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_P:
		pause.visible = not pause.visible
	# Desktop: G while looking at a dropped gun picks it up.
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_G and manager and manager.human:
		_on_world_tap(manager.human.aim_screen_point())


## Tap on the world: pick up the gun under your finger.
func _on_world_tap(screen_pos: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam and manager:
		manager.request_tap_pickup(cam.project_ray_origin(screen_pos), cam.project_ray_normal(screen_pos))


func _build_pause() -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.75)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)
	var title := Label.new()
	title.text = "PAUSED  (the match keeps running)"
	title.add_theme_font_size_override("font_size", 26)
	col.add_child(title)
	var buttons := [["RESUME", func(): root.visible = false]]
	if Net.is_host():
		buttons.append(["BACK TO LOBBY (everyone)", func(): Net.return_to_lobby()])
	buttons.append(["LEAVE MATCH" if Net.online else "QUIT TO MENU", func():
		Net.leave()
		LoadingScreen.go(get_tree(), "res://scenes/main.tscn")])
	for spec in buttons:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(460, 66)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(spec[1])
		if spec[0] == "RESUME":
			b.add_to_group("go_back")
		col.add_child(b)
	var set_b := Button.new()
	set_b.text = "SETTINGS"
	set_b.custom_minimum_size = Vector2(460, 66)
	set_b.add_theme_font_size_override("font_size", 24)
	set_b.pressed.connect(func(): SettingsScreen.open(root))
	col.add_child(set_b)
	return root
