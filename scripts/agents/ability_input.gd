class_name AbilityInput
extends Node
## Turns ability button presses into activations for the local player:
## throws/self/aim abilities fire immediately, map abilities open the tactical map,
## Owl Drone darts fire with the FIRE button while flying. Clients ask the host.

var player: Player
var world: AbilityWorld
var tactical: TacticalMap
var _dart_lock := false
var _armed := ""                  # "place" ability showing its hologram (Sage wall): press again / FIRE to place
var _holo: WallHologram
var _fire_prev := false


func _process(_dt: float) -> void:
	var slot := PlayerInput.consume_ability()
	slot = _update_armed(slot)
	if player == null or not player.health.alive or player.kit == null:
		return
	var drone_active := player.drone != null and is_instance_valid(player.drone)
	if drone_active:
		if PlayerInput.fire_held and not _dart_lock:
			_dart_lock = true
			slot = "C"
		elif not PlayerInput.fire_held:
			_dart_lock = false
	if slot == "" or (tactical and tactical.visible):
		return
	var kit := player.kit
	var ab0 := kit.ability(slot)
	if world and not world.pre_round_allowed(ab0):
		Events.toast.emit("%s can't be used before the round starts" % ab0.get("name", "That ability"))
		Sfx.play("dry_fire", -6.0)
		return
	# Rendezvous: tell the player straight away when the anchor is too far.
	if str(ab0.get("type", "")) == "rendezvous" and world:
		var anchor := world.anchor_of(player)
		if anchor != null:
			var reach := float(ab0.get("params", {}).get("range", 20.0))
			var d := Vector2(anchor.global_position.x - player.global_position.x, anchor.global_position.z - player.global_position.z).length()
			if d > reach:
				Events.toast.emit("Anchor out of range (%d m, max %d m)" % [int(d), int(reach)])
				Sfx.play("dry_fire", -6.0)
				return
	# A placed trap (or anchor) can be picked back up even with no charges left.
	var trap_pickup := str(ab0.get("type", "")) in ["trap", "rendezvous"] and int(kit.charges.get(slot, 0)) <= 0
	if not (slot == "C" and drone_active) and not trap_pickup and not kit.can_use(slot):
		var ab := kit.ability(slot)
		if slot == "X":
			Events.toast.emit("%s: %d / %d points" % [ab.get("name", "Ultimate"), kit.ult_points, kit.ult_needed()])
		else:
			Events.toast.emit("%s: no charges (buy more in the buy phase)" % ab.get("name", ""))
		Sfx.play("dry_fire", -6.0)
		return
	var targeting := str(kit.ability(slot).get("targeting", ""))
	if targeting == "place" and str(kit.ability(slot).get("type", "")) == "barrier" and not _confirm:
		_arm(slot)
		return
	_confirm = false
	if targeting in ["map", "map_one"] and not drone_active and tactical:
		var n := 1 if targeting == "map_one" else int(kit.charges.get(slot, 1))
		tactical.player = player
		PlayerInput.reset()   # stop moving/firing while choosing spots
		tactical.open(n, func(points): _activate(slot, {"targets": points}), str(kit.ability(slot).get("name", "")))
		return
	_activate(slot, {})


func _activate(slot: String, extra: Dictionary) -> void:
	var aim := {"origin": player.eye_position(), "dir": player.aim_direction()}
	if str(player.kit.ability(slot).get("type", "")) == "curveball":
		aim["side"] = PlayerInput.curve_side   # left/right arrow button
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


# --- Placement hologram (Sage wall) -----------------------------------------------------------
var _confirm := false   # true for the activation that confirms a hologram

func _arm(slot: String) -> void:
	_armed = slot
	var p: Dictionary = player.kit.ability(slot).get("params", {})
	if _holo == null or not is_instance_valid(_holo):
		_holo = WallHologram.new()
		player.get_parent().add_child(_holo)
		_holo.setup(int(p.get("segments", 5)), float(p.get("segment_width", 1.6)), float(p.get("height", 3.0)))
	_holo.visible = true
	Events.toast.emit("%s: press again or FIRE to place" % player.kit.ability(slot).get("name", "Wall"))


func disarm() -> void:
	_armed = ""
	if _holo and is_instance_valid(_holo):
		_holo.visible = false


## Keeps the hologram on the exact spot the wall will take. A second press or FIRE confirms it
## (returns the slot to activate); another ability, a weapon switch or death cancels it.
func _update_armed(pressed: String) -> String:
	var fire_edge := PlayerInput.fire_held and not _fire_prev
	_fire_prev = PlayerInput.fire_held
	if _armed == "":
		return pressed
	if player == null or not player.health.alive or player.kit == null or PlayerInput.switch_slot != -1:
		disarm()
		return pressed
	if pressed != "" and pressed != _armed:
		disarm()
		return pressed
	if pressed == _armed or fire_edge:
		var slot := _armed
		disarm()
		_confirm = true
		if fire_edge:
			PlayerInput.fire_held = false
		return slot
	if world and _holo:
		var p: Dictionary = player.kit.ability(_armed).get("params", {})
		var wp := world.wall_placement(player.global_position, player.aim_direction(), p)
		_holo.place(wp.pos, wp.yaw, wp.snapped)
	return ""
