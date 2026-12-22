extends Node3D
## Milestone 1 entry point: practice range with the player, targets, HUD,
## touch controls and the pause menu.

var map: RangeMap
var player: Player
var hud: Hud
var touch: TouchControls
var menu: RangeMenu
var world: AbilityWorld
var tactical: TacticalMap
var ability_input: AbilityInput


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
	player.height_limit = RangeMap.HEIGHT_LIMIT
	map.duel_bot.target = player

	world = AbilityWorld.new()
	world.name = "Abilities"
	world.host = self
	add_child(world)
	set_agent("aria")     # Training always starts as Aria (no agent select on the way in)

	var ui := CanvasLayer.new()
	ui.name = "UI"
	add_child(ui)
	hud = Hud.new()
	hud.player = player
	hud.world = world
	ui.add_child(hud)
	touch = TouchControls.new()
	touch.visible = Settings.use_touch_ui()
	touch.kit_provider = func(): return player.kit
	touch.weapon_provider = func(): return player.weapons
	ui.add_child(touch)
	tactical = TacticalMap.new()
	tactical.bounds = Rect2(-45, -65, 90, 90)
	tactical.areas = [[-45, 45, -65, 25]]
	tactical.world = world
	tactical.finger_up.connect(touch.let_go)
	ui.add_child(tactical)
	tactical.closed.connect(func(): touch.visible = Settings.use_touch_ui())
	var mini := RangeMinimap.new()
	mini.player = player
	mini.world = world
	mini.areas = tactical.areas
	mini.bounds = tactical.bounds
	ui.add_child(mini)
	ability_input = AbilityInput.new()
	ability_input.player = player
	ability_input.world = world
	ability_input.tactical = tactical
	add_child(ability_input)
	menu = RangeMenu.new()
	menu.player = player
	menu.range_ctl = self
	ui.add_child(menu)
	touch.menu_pressed.connect(_open_menu)
	menu.closed.connect(func():
		touch.reset_touches()
		touch.visible = Settings.use_touch_ui())

	set_bots_strafe(true)
	apply_quality()
	EffectsPool.warm_up.call_deferred(player.camera)
	if GameData.start_tutorial:
		GameData.start_tutorial = false
		start_tutorial()
	else:
		Events.toast.emit("Shoot the targets. Tap II for weapons & settings.")


func start_tutorial() -> Tutorial:
	set_bots_strafe(false)
	var t := Tutorial.new()
	t.player = player
	t.world = world
	add_child(t)
	return t


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_TAB:
		if menu.visible:
			menu.close()
		else:
			_open_menu()


func _process(_dt: float) -> void:
	if tactical.visible:
		touch.visible = false


## Training: switch agent any time; every ability is free and refills, ultimate always ready.
func set_agent(id: String) -> void:
	# Everything the last agent had going dies with the switch: devices, zones, walls, held items, the ult.
	if ability_input != null:
		ability_input.release_held()
	if world != null:
		world.clear_all()
	if player.drone != null and is_instance_valid(player.drone):
		player.drone = null
	player.status.clear()
	player.set_agent(id, true)
	# Back to the start of the range with the new agent.
	if map != null and player.spawn_transform != Transform3D():
		player.global_transform = map.player_spawn
		player.velocity = Vector3.ZERO
	Events.toast.emit("Agent: %s (%s)" % [GameData.agent(id).get("name", id), GameData.agent(id).get("role", "")])


# --- Ability host interface (AbilityWorld) -------------------------------------------

func ability_bodies() -> Array:
	var out: Array = [player]
	for b in map.lane_bots + map.strafe_bots:
		out.append(b)
	if map.duel_bot.visible:
		out.append(map.duel_bot)
	return out


func body_by_id(id: int) -> Node3D:
	return player if id == -1 else null


func dead_allies_of(_caster: Node) -> Array:
	return []


func revive_body(_dead: Node3D, _caster: Node3D) -> void:
	pass


func _notification(what: int) -> void:
	# Pause input when the app goes to the background (phone call, app switch).
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		PlayerInput.reset()
		if touch:
			touch.reset_touches()


func back_first() -> bool:
	if tactical.visible:
		tactical.cancel()
		return true
	return false


func on_back() -> void:
	_open_menu()


func _open_menu() -> void:
	touch.reset_touches()
	touch.visible = false   # let the menu receive taps
	menu.open()


func apply_quality() -> void:
	if get_node_or_null("PerfGovernor") == null:
		PerfGovernor.attach(self, get_viewport(), map.sun)
	else:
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
