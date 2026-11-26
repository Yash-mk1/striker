class_name AbilityKit
extends RefCounted
## Runtime ability state for one combatant: charges, recharge timers, ultimate points.
## Pure data + rules (no scene access), so the host can own it and tests can drive it.

const SLOTS := ["C", "Q", "E", "X"]

var agent: Dictionary
var charges: Dictionary = {"C": 0, "Q": 0, "E": 0}
var recharge_left: Dictionary = {"C": 0.0, "Q": 0.0, "E": 0.0}
var ult_points := 0
var kill_counter := 0          # for kill-based recharges (e.g. Tailwind)
var unlimited := false         # Training: abilities refill, ultimate always ready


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
	return unlimited or ult_points >= ult_needed()


func can_use(slot: String) -> bool:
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
func round_reset() -> void:
	var e := ability("E")
	charges["E"] = maxi(int(charges["E"]), int(e.get("start", 0)))
	kill_counter = 0
	for slot in ["C", "Q", "E"]:
		recharge_left[slot] = 0.0


func max_charges(slot: String) -> int:
	return int(ability(slot).get("max", 1))


func price(slot: String) -> int:
	return int(ability(slot).get("price", 0))


func can_buy(slot: String) -> bool:
	return slot != "X" and price(slot) > 0 and int(charges[slot]) < max_charges(slot)


func add_ult_point(n := 1) -> void:
	ult_points = mini(ult_points + n, ult_needed())


## Kill-based recharge (e.g. Jett's dash: two kills refill it).
func on_kill() -> void:
	var need := int(param("E", "kills_to_reset", 0))
	if need <= 0:
		return
	kill_counter += 1
	if kill_counter >= need:
		kill_counter = 0
		charges["E"] = max_charges("E")


func fill_for_training() -> void:
	unlimited = true
	for slot in ["C", "Q", "E"]:
		charges[slot] = max_charges(slot)
	ult_points = ult_needed()


func snapshot() -> Dictionary:
	return {"c": charges.duplicate(), "r": recharge_left.duplicate(), "u": ult_points}


func apply_snapshot(d: Dictionary) -> void:
	charges = d.get("c", charges)
	recharge_left = d.get("r", recharge_left)
	ult_points = int(d.get("u", ult_points))
