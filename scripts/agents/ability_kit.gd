class_name AbilityKit
extends RefCounted
## Runtime ability state for one combatant: charges, recharge timers, ultimate points.
## Pure data + rules (no scene access), so the host can own it and tests can drive it.

const SLOTS := ["C", "Q", "E", "X"]

var agent: Dictionary
var charges: Dictionary = {"C": 0, "Q": 0, "E": 0}
var recharge_left: Dictionary = {"C": 0.0, "Q": 0.0, "E": 0.0}
var ult_points := 0
var kill_counter := 0          # for kill-based recharges (e.g. Excel)
var unlimited := false         # Training: abilities refill, ultimate always ready
var locked := false            # Deathmatch: no abilities at all


func _init(agent_def: Dictionary) -> void:
	agent = agent_def
	for slot in ["C", "Q", "E"]:
		charges[slot] = int(ability(slot).get("start", 0))


func agent_id() -> String:
	return str(agent.get("id", ""))


func ability(slot: String) -> Dictionary:
	return agent.get("abilities", {}).get(slot, {})


func param(slot: String, key: String, fallback: Variant = 0.0) -> Variant:
	return ability(slot).get("params", {}).get(key, fallback)


func ult_needed() -> int:
	return int(agent.get("ult_points", 8))


func ult_ready() -> bool:
	return not locked and (unlimited or ult_points >= ult_needed())


func can_use(slot: String) -> bool:
	if locked:
		return false
	if slot == "X":
		return ult_ready()
	return int(charges.get(slot, 0)) > 0


func consume(slot: String) -> bool:
	if not can_use(slot):
		return false
	if slot == "X":
		if not unlimited:
			ult_points = 0
		return true
	if unlimited and Settings.infinite_ammo:
		return true      # Training: charges always stay full
	charges[slot] -= 1
	var rc := float(param(slot, "recharge", 0.0))
	if unlimited:
		rc = 2.0
	if rc > 0.0 and recharge_left[slot] <= 0.0:
		recharge_left[slot] = rc
	return true


## Advance recharge timers.
func tick(dt: float) -> void:
	for slot in ["C", "Q", "E"]:
		if recharge_left[slot] > 0.0:
			recharge_left[slot] -= dt
			if recharge_left[slot] <= 0.0:
				recharge_left[slot] = 0.0
				var cap := int(ability(slot).get("max", 1))
				if charges[slot] < cap:
					charges[slot] += 1
					if charges[slot] < cap and (unlimited or float(param(slot, "recharge", 0.0)) > 0.0):
						recharge_left[slot] = 2.0 if unlimited else float(param(slot, "recharge", 0.0))


## Signature ability refills to its free amount every round.
## New round: free charges come back (signatures like Flashorb, Excel, Smokes).
func round_reset() -> void:
	for slot in ["C", "Q", "E"]:
		var start := int(ability(slot).get("start", 0))
		if start > 0:
			charges[slot] = maxi(int(charges[slot]), start)
		recharge_left[slot] = 0.0
	kill_counter = 0
	_kills = {}


## Side switch: back to how the match began (bought charges and ultimate points are gone).
func match_reset() -> void:
	for slot in ["C", "Q", "E"]:
		charges[slot] = int(ability(slot).get("start", 0))
		recharge_left[slot] = 0.0
	ult_points = 0
	kill_counter = 0
	_kills = {}


func max_charges(slot: String) -> int:
	return int(ability(slot).get("max", 1))


func price(slot: String) -> int:
	return int(ability(slot).get("price", 0))


func can_buy(slot: String) -> bool:
	return slot != "X" and price(slot) > 0 and int(charges[slot]) < max_charges(slot)


func add_ult_point(n := 1) -> void:
	ult_points = mini(ult_points + n, ult_needed())


var _kills := {}   # slot -> kills counted toward its next charge


## Kill-based recharge: every N kills gives one charge back
## (Aria's Excel and Blaze's Flashorb: two kills).
func on_kill() -> void:
	kill_counter += 1
	for slot in ["C", "Q", "E"]:
		var need := int(param(slot, "kills_to_reset", 0))
		if need <= 0:
			continue
		if int(charges[slot]) >= max_charges(slot):
			_kills[slot] = 0
			continue
		_kills[slot] = int(_kills.get(slot, 0)) + 1
		if int(_kills[slot]) >= need:
			_kills[slot] = 0
			charges[slot] = mini(int(charges[slot]) + 1, max_charges(slot))


func fill_for_training() -> void:
	unlimited = true
	for slot in ["C", "Q", "E"]:
		charges[slot] = max_charges(slot)
	ult_points = ult_needed()


## Compact network form: [C, Q, E charges, C, Q, E recharge (0.1 s), ult points].
func snapshot() -> Array:
	return [charges.C, charges.Q, charges.E, int(recharge_left.C * 10.0), int(recharge_left.Q * 10.0),
		int(recharge_left.E * 10.0), ult_points]


func apply_snapshot(d: Array) -> void:
	if d.size() < 7:
		return
	charges = {"C": int(d[0]), "Q": int(d[1]), "E": int(d[2])}
	recharge_left = {"C": d[3] / 10.0, "Q": d[4] / 10.0, "E": d[5] / 10.0}
	ult_points = int(d[6])
