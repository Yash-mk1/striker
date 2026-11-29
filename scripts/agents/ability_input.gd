class_name AbilityInput
extends Node
## Turns ability button presses into activations for the local player:
## throws/self/aim abilities fire immediately, map abilities open the tactical map,
## Recon Drone darts fire with the FIRE button while flying. Clients ask the host.
##
## Two abilities are held in the hand first:
##  - Flashorb: the button takes the flare out, a left or right swipe throws it curving that way.
##  - Zap Rift: the button takes the rift out, a second tap places it.
## FIRE, switching weapon or (Flashorb) a second tap on its button puts the item away.

var player: Player
var world: AbilityWorld
var tactical: TacticalMap
var holding := ""             # slot whose item is in the hand ("" = nothing)
var _hold_weapon := 0
var _fire_was := false
var _dart_lock := false


func _process(_dt: float) -> void:
	var slot := PlayerInput.consume_ability()
	var swipe := PlayerInput.consume_swipe()
	var put_away := PlayerInput.consume_put_away()
	if player == null or not player.health.alive or player.kit == null:
		release_held()
		_note_rift()
		_note_trap()
		return
	if holding != "" and _must_put_away():
		release_held()
	_fire_was = PlayerInput.fire_held
	var drone_active := player.drone != null and is_instance_valid(player.drone)
	if drone_active:
		if PlayerInput.fire_held and not _dart_lock:
			_dart_lock = true
			slot = "C"
		elif not PlayerInput.fire_held:
			_dart_lock = false
	if slot != "" and not (tactical and tactical.visible):
		_pressed(slot, drone_active)
	if holding != "" and swipe != 0 and PlayerInput.held_kind == "flash":
		var thrown := holding
		release_held()
		_activate(thrown, {"side": float(signi(swipe))})
	elif holding != "" and put_away:
		release_held()
		Sfx.play("equip", -10.0, 1.7)
	_note_rift()
	_note_trap()


## Anything that takes your hands away drops the held item back (no charge is used).
func _must_put_away() -> bool:
	if PlayerInput.held_slot != holding:
		return true       # input was reset (round start, a full-screen menu)
	if not player.status.can_act() or player.interacting or (tactical and tactical.visible):
		return true
	if player.drone != null and is_instance_valid(player.drone):
		return true
	if player.weapons.current != _hold_weapon:
		return true
	if PlayerInput.fire_held and not _fire_was:
		return true
	return PlayerInput.held_kind == "flash" and not player.kit.can_use(holding)


func _hold(slot: String, kind: String) -> void:
	holding = slot
	_hold_weapon = player.weapons.current
	_fire_was = PlayerInput.fire_held
	PlayerInput.held_slot = slot
	PlayerInput.held_kind = kind
	PlayerInput.ads_active = false
	player.weapons.set_held(kind)
	Sfx.play("equip", -8.0, 1.25)


func release_held() -> void:
	if holding == "":
		return
	holding = ""
	PlayerInput.held_slot = ""
	PlayerInput.held_kind = ""
	if player and player.weapons:
		player.weapons.set_held("")


func _deny(text: String) -> void:
	Events.toast.emit(text)
	Sfx.play("dry_fire", -6.0)


func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


func _pressed(slot: String, drone_active: bool) -> void:
	var kit := player.kit
	var ab := kit.ability(slot)
	var title := str(ab.get("name", "That ability"))
	if holding != "" and holding != slot:
		release_held()
	if world and not world.pre_round_allowed(ab):
		_deny("%s can't be used before the round starts" % title)
		return
	var type := str(ab.get("type", ""))
	if type == "rendezvous" and world:
		_pressed_rift(slot, ab)
		return
	# A placed trap can be picked back up even with no charges left.
	var placed: Node3D = world.trap_of(player) if type == "trap" and world else null
	if placed != null:
		if placed.armed:
			_deny("%s has spotted someone: it can't be picked up now" % title)
			return
		var away := placed.global_position.distance_to(player.global_position)
		if away > AbilityWorld.TRAP_PICKUP_RANGE:
			_deny("Walk within %d m of your %s to pick it up (%d m away)" % [int(AbilityWorld.TRAP_PICKUP_RANGE), title, ceili(away)])
			return
	var trap_pickup := placed != null
	if not (slot == "C" and drone_active) and not trap_pickup and not kit.can_use(slot):
		if slot == "X":
			_deny("%s: %d / %d points" % [title, kit.ult_points, kit.ult_needed()])
		else:
			_deny("%s: no charges (buy more in the buy phase)" % title)
		return
	if type == "curveball":
		# On a phone, a second touch on the button is handled when the finger lifts (a swipe
		# from it throws instead). With a keyboard the same key just puts the flare away.
		if holding != slot:
			_hold(slot, "flash")
		elif not Settings.use_touch_ui():
			release_held()
		return
	var targeting := str(ab.get("targeting", ""))
	if targeting in ["map", "map_one"] and not drone_active and tactical:
		var n := 1 if targeting == "map_one" else int(kit.charges.get(slot, 1))
		tactical.player = player
		PlayerInput.reset()   # stop moving/firing while choosing spots
		tactical.open(n, func(points): _activate(slot, {"targets": points}), title,
			str(ab.get("map_hint", "")), type == "total_lock", ab)
		return
	_activate(slot, {})


## Zap Rift: take it out, tap again to place. Once placed, the same button picks it up when you
## stand by it, or teleports you to it from further away.
func _pressed_rift(slot: String, ab: Dictionary) -> void:
	var anchor := world.anchor_of(player)
	if anchor == null:
		if holding == slot:
			release_held()
			_activate(slot, {})
		else:
			_hold(slot, "rift")
		return
	var d := _flat_distance(anchor, player)
	var reach := float(ab.get("params", {}).get("range", 20.0))
	if d > AbilityWorld.ANCHOR_PICKUP_RANGE:
		if d > reach:
			_deny("Rift out of range (%d m, max %d m)" % [int(d), int(reach)])
			return
		if not player.kit.can_use(slot):
			_deny("%s: ready in %d s" % [str(ab.get("name", "")), ceili(float(player.kit.recharge_left.get(slot, 0.0)))])
			return
	_activate(slot, {})


## What the Watcher button will do while one is placed (written on the button).
func _note_trap() -> void:
	var note := ""
	if player and player.health.alive and player.kit and world:
		for slot in ["C", "Q", "E"]:
			if str(player.kit.ability(slot).get("type", "")) != "trap":
				continue
			var placed: Node3D = world.trap_of(player)
			if placed != null and not placed.armed:
				note = "PICK UP" if placed.global_position.distance_to(player.global_position) <= AbilityWorld.TRAP_PICKUP_RANGE else "PLACED"
	PlayerInput.trap_note = note


## What the rift button will do right now (written on the button).
func _note_rift() -> void:
	var note := ""
	if player and player.health.alive and player.kit and world:
		for slot in ["C", "Q", "E"]:
			var ab := player.kit.ability(slot)
			if str(ab.get("type", "")) != "rendezvous":
				continue
			var anchor := world.anchor_of(player)
			if anchor == null:
				note = "PLACE" if holding == slot else "HOLD"
			else:
				var d := _flat_distance(anchor, player)
				if d <= AbilityWorld.ANCHOR_PICKUP_RANGE:
					note = "PICK UP"
				elif d > float(ab.get("params", {}).get("range", 20.0)):
					note = "TOO FAR"
				else:
					note = "TELEPORT"
	PlayerInput.rift_note = note


func _activate(slot: String, extra: Dictionary) -> void:
	var aim := {"origin": player.eye_position(), "dir": player.aim_direction()}
	aim.merge(extra, true)
	if Net.is_client():
		Net.request_ability(slot, aim)
	elif not world.activate(player, slot, aim):
		var ab := player.kit.ability(slot)
		if str(ab.get("type", "")) == "trap" and int(player.kit.charges.get(slot, 0)) <= 0:
			Events.toast.emit("Get closer to your trap to pick it up")
		else:
			Events.toast.emit("Can't use that right now")
		Sfx.play("dry_fire", -6.0)
