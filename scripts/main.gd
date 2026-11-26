extends Node3D
## Milestone 1 entry point: practice range with the player, targets, HUD,
## touch controls and the pause menu.

var map: RangeMap
var player: Player
var hud: Hud
var touch: TouchControls
var menu: RangeMenu


func _ready() -> void:
	map = RangeMap.new()
	map.name = "Map"
	add_child(map)
	map.build()

	player = Player.new()
	player.name = "Player"
	add_child(player)
	player.global_transform = map.player_spawn
	player.spawn_transform = map.player_spawn
	map.duel_bot.target = player

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	hud.player = player
	ui.add_child(hud)
	touch = TouchControls.new()
	touch.visible = Settings.use_touch_ui()
	ui.add_child(touch)
	menu = RangeMenu.new()
	menu.player = player
	menu.range_ctl = self
	ui.add_child(menu)
	touch.menu_pressed.connect(_open_menu)
	menu.closed.connect(func(): touch.reset_touches())

	set_bots_strafe(true)
	apply_quality()
	Events.toast.emit("Shoot the targets. Tap II for weapons & settings.")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		if menu.visible:
			menu.close()
		else:
			_open_menu()


func _notification(what: int) -> void:
	# Pause input when the app goes to the background (phone call, app switch).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		PlayerInput.reset()
		if touch:
			touch.reset_touches()


func _open_menu() -> void:
	touch.reset_touches()
	menu.open()


func apply_quality() -> void:
	Settings.apply_quality(get_viewport(), map.sun)


func set_bot_armor(kind: String) -> void:
	for b in map.lane_bots + map.strafe_bots:
		b.set_armor(kind)


func set_bots_strafe(on: bool) -> void:
	for b in map.strafe_bots:
		b.mode = TrainingBot.Mode.STRAFE if on else TrainingBot.Mode.STATIONARY


func set_duel_bot(on: bool) -> void:
	map.duel_bot.shoots_back = on
	map.duel_bot.active = on
	map.duel_bot.visible = on
	if on and map.duel_bot._weapon == null:
		map.duel_bot._weapon = WeaponState.new(GameData.weapon(map.duel_bot.bot_weapon))
