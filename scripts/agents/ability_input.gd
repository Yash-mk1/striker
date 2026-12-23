class_name AbilityInput
extends Node
## Turns ability button presses into activations for the local player:
## throws/self/aim abilities fire immediately, map abilities open the tactical map,
## Recon Drone darts fire with the FIRE button while flying. Clients ask the host.
##
## Two abilities are held in the hand first:
##  - Flashorb: the button takes the flare out, a left or right swipe throws it curving that way.
##  - Zap Rift: the button takes the rift out, a second tap places it.
##  - Stun Grenade and Molotov: the button takes it out, a second tap throws it.
## Before the round starts everything in PRE_HOLD can be taken out too. It stays in the hand and can only be used
## once the round is on (then one tap, or the swipe, uses it).
## Abilities aimed on the map can be set up before the round: the spots are kept, and one tap uses them in the round.
## FIRE, switching weapon or (Flashorb) a second tap on its button puts the item away.

var player: Player
var world: AbilityWorld
var tactical: TacticalMap
var holding := ""             # slot whose item is in the hand ("" = nothing)
var _hold_weapon := 0
var _fire_was := false
var _dart_lock := false
var _wind_slot := ""          # placeable/throwable being taken out: it is used when the raise finishes
var _wind_t := 0.0
const WIND_UP := 0.42
const CAST_LOCK := 0.4     # seconds the gun can't fire after an ability is used
const HELD_KINDS := {"trap": "trap", "throw_smoke": "throw", "stun_grenade": "throw", "molly": "throw",
	"seeker": "seeker", "recon_gun": "throw", "drone": "drone"}


## Abilities you can have ready in your hand before the round, and what you hold ("held" in agents.json wins).
## Not here: what opens the map (see _plan), what works on your own body at once, and what already works before the round.
const PRE_HOLD := {"throw_smoke": "cloud", "stun_grenade": "grenade", "molly": "fire", "curveball": "flash", "fire_wall": "fire",
	"seeker": "seeker", "recon_gun": "recon", "drone": "drone", "teleport_short": "fist", "paranoia": "dread", "aftershock": "charge",
	"flashpoint": "flash_charge", "fault_line": "spike", "rolling_thunder": "quake", "gust": "cloud", "heal": "orb"}
const FROM_HAND := ["throw_smoke", "stun_grenade", "molly", "seeker", "fire_wall", "paranoia", "heal", "gust"]      # the arm follows through
var _pre := false             # the held item was taken out before the round


## What this ability looks like in the hand before the round ("" = can't be held).
static func pre_hold_kind(ab: Dictionary) -> String:
	var type := str(ab.get("type", ""))
	return str(ab.get("held", PRE_HOLD[type])) if PRE_HOLD.has(type) else ""


## Is this one waiting for the round to start?
func _waiting(slot: String) -> bool:
	return world != null and slot != "" and not world.pre_round_allowed(player.kit.ability(slot))


var _plans := {}              # slot -> Array[Vector3]: spots placed before the round
var _was_buy := false


## Map abilities before the round: place the spots now, nothing goes off. Opened again it shows them, to move or remove.
func _plan(slot: String, ab: Dictionary) -> void:
	var one := str(ab.get("targeting", "")) == "map_one"
	_open_map(slot, ab, 1 if one else int(player.kit.charges.get(slot, 1)), _plans.get(slot, []), true)


func _open_map(slot: String, ab: Dictionary, n: int, spots: Array, planning := false) -> void:
	var title := str(ab.get("name", ""))
	tactical.player = player
	PlayerInput.reset()   # stop moving/firing while choosing spots
	var hint := str(ab.get("map_hint", ""))
	tactical.open(n, func(points):
		if planning and world.waiting_for_round():
			_plans[slot] = points
			_note_plans()
			Events.toast.emit("%s placed: tap it when the round starts" % title)
		else:
			_plans.erase(slot)
			_activate(slot, {"targets": points}), title, hint, str(ab.get("type", "")) == "total_lock", ab)
	if planning:
		tactical.plan_mode(world, not spots.is_empty(), func():
			_plans.erase(slot)
			_note_plans())
	tactical.preset(spots)


## In the round: uses the spots placed before it. False = there are none.
func _use_plan(slot: String, ab: Dictionary) -> bool:
	if not _plans.has(slot):
		return false
	var spots: Array = _plans[slot]
	_plans.erase(slot)
	var reach := float(ab.get("params", {}).get("range", INF)) if str(ab.get("type", "")) == "map_smoke" else INF
	var near := spots.filter(func(p): return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() <= reach)
	if near.size() < spots.size():
		# You walked out of range of a spot: check them on the map instead of dropping a smoke somewhere else.
		Events.toast.emit("Too far from a spot you placed: check the map")
		_open_map(slot, ab, 1 if str(ab.get("targeting", "")) == "map_one" else int(player.kit.charges.get(slot, 1)), near)
	else:
		_activate(slot, {"targets": spots})
	return true


## Keeps the plans honest (new round, sold charges, a different agent) and tells the maps and buttons about them.
func _note_plans() -> void:
	var buy := world != null and world.waiting_for_round()
	if buy and not _was_buy:
		_plans.clear()
	_was_buy = buy
	var out := {}
	if player and player.health.alive and player.kit:
		for slot in _plans.keys():
			var ab := player.kit.ability(slot)
			if not player.kit.can_use(slot) or not str(ab.get("targeting", "")) in ["map", "map_one"]:
				_plans.erase(slot)
				continue
			if slot != "X":
				while _plans[slot].size() > int(player.kit.charges.get(slot, 0)):
					_plans[slot].pop_back()
			var list := []
			for p in _plans[slot]:
				list.append({"pos": tactical.landing_of(p, ab, player.global_position) if tactical else p, "radius": float(ab.get("params", {}).get("radius", 0.0))})
			out[slot] = list
	elif not buy:
		_plans.clear()
	PlayerInput.plans = out


var _preview: TelePreview


## Ring where the held teleport (Foresight / Zap Rift) will land, and a marker on each ledge in range.
func _update_preview() -> void:
	var show := false
	if player != null and world != null and player.kit != null and player.health.alive and holding != "":
		var ab := player.kit.ability(holding)
		var type := str(ab.get("type", ""))
		if type == "teleport_short" or type == "trap" or (type == "rendezvous" and world.anchor_of(player) == null):
			var reach := float(ab.get("params", {}).get("range", 20.0 if type != "trap" else AbilityWorld.TRAP_PLACE_RANGE))
			var dest := world.aim_spot(player.eye_position(), player.aim_direction(), reach)
			var col := Color(0.62, 0.3, 1.0) if type == "teleport_short" else (Color(0.4, 1.0, 0.6) if type == "trap" else Color(1.0, 0.8, 0.3))
			var ledges: Array = []
			for top in Perch.tops(get_tree()):
				if Vector2(top.x - player.global_position.x, top.z - player.global_position.z).length() <= reach + AbilityWorld.ANCHOR_RANGE_SLACK:
					ledges.append(top)
			if _preview == null:
				_preview = TelePreview.new()
				add_child(_preview)
			_preview.show_at(dest, col, ledges)
			show = true
	if not show and _preview != null:
		_preview.hide_all()


func _process(_dt: float) -> void:
	_update_preview()
	_note_plans()
	var slot := PlayerInput.consume_ability()
	var swipe := PlayerInput.consume_swipe()
	var put_away := PlayerInput.consume_put_away()
	var recall := PlayerInput.consume_recall()
	if recall != "" and player != null and player.health.alive and player.kit != null and world != null \
			and world.anchor_of(player) != null and not _scoped():
		_activate(recall, {"recall": true})
		Sfx.play("equip", -8.0, 1.1)
	if player == null or not player.health.alive or player.kit == null:
		release_held()
		_note_rift()
		_note_trap()
		return
	if holding != "" and _must_put_away():
		_wind_slot = ""
		release_held()
	if _wind_slot != "":
		_wind_t -= _dt
		if _wind_t <= 0.0:
			var go := _wind_slot
			_wind_slot = ""
			release_held()
			_activate(go, {})
	_fire_was = PlayerInput.fire_held
	var drone_active := player.drone != null and is_instance_valid(player.drone) and not player.drone.has_meta("guided")
	if drone_active:
		if PlayerInput.fire_held and not _dart_lock:
			_dart_lock = true
			slot = "C"
		elif not PlayerInput.fire_held:
			_dart_lock = false
	if slot != "" and not (tactical and tactical.visible):
		_pressed(slot, drone_active)
	PlayerInput.held_wait = holding != "" and _waiting(holding)
	PlayerInput.held_armed = _pre and holding != "" and not PlayerInput.held_wait
	if holding != "" and swipe != 0 and PlayerInput.held_wait:
		_deny_wait(holding)
	elif holding != "" and swipe != 0 and PlayerInput.held_kind == "flash":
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
	if player.weapons.held_kind != PlayerInput.held_kind:
		return true       # new weapons (a purchase) emptied the hand
	if not player.status.can_act() or player.interacting or (tactical and tactical.visible):
		return true
	if player.drone != null and is_instance_valid(player.drone):
		return true
	if player.weapons.current != _hold_weapon:
		return true
	if PlayerInput.fire_held and not _fire_was:
		return true
	return (PlayerInput.held_kind == "flash" or _pre) and not player.kit.can_use(holding)


func _hold(slot: String, kind: String) -> void:
	holding = slot
	_hold_weapon = player.weapons.current
	_fire_was = PlayerInput.fire_held
	PlayerInput.held_slot = slot
	PlayerInput.held_kind = kind
	PlayerInput.ads_active = false
	player.weapons.set_held(kind)
	Sfx.play("equip", -8.0, 1.25)


## thrown: it left the hand, so the arm follows through instead of putting it away.
func release_held(thrown := false) -> void:
	if holding == "":
		return
	holding = ""
	_pre = false
	_wind_slot = ""
	PlayerInput.held_wait = false
	PlayerInput.held_armed = false
	PlayerInput.held_slot = ""
	PlayerInput.held_kind = ""
	if player and player.weapons:
		if thrown:
			player.weapons.throw_held()
		else:
			player.weapons.set_held("")


func _deny(text: String) -> void:
	Events.toast.emit(text)
	Sfx.play("dry_fire", -6.0)


func _deny_wait(slot: String) -> void:
	_deny("%s is ready: use it when the round starts" % str(player.kit.ability(slot).get("name", "")))


func _flat_distance(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()


## Valorant rule: no abilities while aiming down a scope or sight.
func _scoped() -> bool:
	return player != null and player.weapons != null and (player.weapons.ads or PlayerInput.ads_active)


func _pressed(slot: String, drone_active: bool) -> void:
	var kit := player.kit
	var ab := kit.ability(slot)
	var title := str(ab.get("name", "That ability"))
	if _scoped() and not drone_active:
		# The ability still plays; it just takes you out of the scope.
		PlayerInput.ads_active = false
		if player.weapons.ads and player.weapons.has_method("set_ads"):
			player.weapons.set_ads(false)
	if holding != "" and holding != slot:
		release_held()
	if world and not world.pre_round_allowed(ab):
		var in_hand := pre_hold_kind(ab)
		var on_map: bool = str(ab.get("targeting", "")) in ["map", "map_one"] and tactical != null
		if in_hand == "" and not on_map:
			_deny("%s can't be used before the round starts" % title)
		elif holding == slot:
			_deny_wait(slot)
		elif kit.can_use(slot):
			if on_map:
				_plan(slot, ab)
			else:
				_hold(slot, in_hand)
				_pre = true
		elif slot == "X":
			_deny("%s: %d / %d points" % [title, kit.ult_points, kit.ult_needed()])
		else:
			_deny("%s: no charges (buy more in the buy phase)" % title)
		return
	var type := str(ab.get("type", ""))
	# Ultimate weapon already in the bag (Innate Hunter): the ultimate icon just takes it out again.
	if type == "ult_weapon" and player.weapons.ult_weapon_id() == str(ab.get("params", {}).get("weapon", "?")):
		if player.weapons.current != 3:
			player.weapons.equip(3)
		return
	if type == "rendezvous" and world:
		_pressed_rift(slot, ab)
		return
	if type == "teleport_short":
		# Foresight: take it out (a purple ring shows where you will land), tap again to go.
		if holding == slot:
			release_held()
			_activate(slot, {})
		elif kit.can_use(slot):
			_hold(slot, str(ab.get("held", "rift")))
		else:
			_deny("%s: no charges" % title)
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
	if slot == "X" and world and world.ult_busy(player) > 0.0 and type != "ult_weapon":
		_deny("%s is still going: use it again when it ends (%d s)" % [title, ceili(world.ult_busy(player))])
		return
	if not (slot == "C" and drone_active) and not trap_pickup and not kit.can_use(slot):
		if slot == "X":
			_deny("%s: %d / %d points" % [title, kit.ult_points, kit.ult_needed()])
		else:
			_deny("%s: no charges (buy more in the buy phase)" % title)
		return
	if _pre and holding == slot and type != "curveball":
		# Taken out before the round, and the round is on: use it.
		release_held(type in FROM_HAND)
		_activate(slot, {})
		return
	if type == "trap" and not trap_pickup:
		# Watcher, placed like the Zap Rift: take it out (a ring shows where it goes), tap again to set it down.
		if holding == slot:
			release_held()
			_activate(slot, {"place": true})
		else:
			_hold(slot, "trap")
		return
	if type == "stun_grenade" or str(ab.get("held", "")) == "molotov":
		# Stun Grenade, Molotov: take it out (it sits in your hand), tap again to throw it.
		if holding == slot:
			release_held(true)
			_activate(slot, {})
		else:
			_hold(slot, str(ab.get("held", "grenade")))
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
		if not _use_plan(slot, ab):
			_open_map(slot, ab, 1 if targeting == "map_one" else int(kit.charges.get(slot, 1)), [])
		return
	var held_kind: String = str(ab.get("held", HELD_KINDS.get(type, "")))
	if held_kind != "" and not trap_pickup and not (type == "drone" and drone_active):
		# Take it out first (you see it in your hand), then it is placed / thrown.
		if _wind_slot == "":
			_wind_slot = slot
			_wind_t = WIND_UP
			_hold(slot, held_kind)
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
		if d > reach + AbilityWorld.ANCHOR_RANGE_SLACK:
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
				elif d > float(ab.get("params", {}).get("range", 20.0)) + AbilityWorld.ANCHOR_RANGE_SLACK:
					note = "TOO FAR"
				else:
					note = "TELEPORT"
	PlayerInput.rift_note = note


func _activate(slot: String, extra: Dictionary) -> void:
	var aim := {"origin": player.eye_position(), "dir": player.aim_direction()}
	aim.merge(extra, true)
	# Casting takes the hands: no shooting for a moment (Valorant doesn't let you fire mid-cast).
	if player.weapons and "cast_lock" in player.weapons:
		player.weapons.cast_lock = CAST_LOCK
	if Net.is_client():
		Net.request_ability(slot, aim)
	elif not world.activate(player, slot, aim):
		var ab := player.kit.ability(slot)
		if str(ab.get("type", "")) == "trap" and int(player.kit.charges.get(slot, 0)) <= 0:
			Events.toast.emit("Get closer to your trap to pick it up")
		else:
			Events.toast.emit("Can't use that right now")
		Sfx.play("dry_fire", -6.0)
