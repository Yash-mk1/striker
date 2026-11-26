class_name DamageModel
extends RefCounted
## Pure, stateless damage math. Kept free of scene dependencies so the same
## code can run on the authoritative server in Milestone 2 and in unit tests.


## Damage for one bullet hitting `zone` ("head" | "body" | "leg") at `distance` metres.
static func damage_for(def: Dictionary, zone: String, distance: float) -> int:
	var brackets: Array = def.get("damage", [])
	if brackets.is_empty():
		return 0
	var chosen: Dictionary = brackets[brackets.size() - 1]
	for b in brackets:
		if distance <= float(b["range"]):
			chosen = b
			break
	return int(chosen.get(zone, chosen.get("body", 0)))


## Applies damage to an armor + health pool. Armor soaks `absorb_ratio` of each
## hit until it runs out; the rest goes to health. Returns the new values.
static func apply(health: int, armor: int, amount: int, absorb_ratio: float) -> Dictionary:
	var to_armor := mini(armor, int(round(amount * absorb_ratio)))
	var to_health := amount - to_armor
	var new_health := maxi(health - to_health, 0)
	return {
		"health": new_health,
		"armor": armor - to_armor,
		"health_dealt": health - new_health,
		"armor_dealt": to_armor,
		"lethal": new_health <= 0,
	}


## Damage multiplier for a bullet passing through `thickness` metres of wall,
## or -1.0 if the weapon cannot penetrate it.
static func penetration_mult(pen_table: Dictionary, level: String, thickness: float) -> float:
	if not pen_table.has(level):
		return -1.0
	var row: Dictionary = pen_table[level]
	if thickness > float(row["max_thickness"]):
		return -1.0
	return float(row["damage_mult"])
