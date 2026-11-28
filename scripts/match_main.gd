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
	touch = TouchControls.new()
	touch.visible = Settings.use_touch_ui()
	ui.add_child(touch)
	touch.set_shown("score", true)
	touch.kit_provider = func(): return manager.human.kit if manager.human and not manager.is_ffa() else null
	touch.weapon_provider = func(): return manager.human.weapons if manager.human else null
	tactical = TacticalMap.new()
	tactical.bounds = FoundryMap.BOUNDS
	tactical.areas = FoundryMap.AREAS.values()
	ui.add_child(tactical)
	map_view = MapViewer.new()
	map_view.manager = manager
	map_view.hud = match_hud
	map_view.blocked = func(): return tactical.visible or buy_menu.visible or pause.visible
	ui.add_child(map_view)
	ability_input = AbilityInput.new()
	ability_input.player = manager.human
	ability_input.world = manager.world
	ability_input.tactical = tactical
	add_child(ability_input)
	buy_menu = BuyMenu.new()
	buy_menu.manager = manager
	ui.add_child(buy_menu)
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
	touch.set_shown("use", can_use)
	touch.set_shown("buy", manager.human_can_buy())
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


func _open_buy() -> void:
	if manager.human_can_buy():
		touch.reset_touches()
		buy_menu.open()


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
		get_tree().change_scene_to_file("res://scenes/main.tscn")])
	for spec in buttons:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(460, 66)
		b.add_theme_font_size_override("font_size", 24)
		b.pressed.connect(spec[1])
		col.add_child(b)
	var set_b := Button.new()
	set_b.text = "SETTINGS"
	set_b.custom_minimum_size = Vector2(460, 66)
	set_b.add_theme_font_size_override("font_size", 24)
	set_b.pressed.connect(func(): SettingsScreen.open(root))
	col.add_child(set_b)
	return root
