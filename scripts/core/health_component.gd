class_name HealthComponent
extends Node
## Health + armor pool. Health and armor are tracked separately; there is no
## automatic regeneration (healing will come from abilities later).

signal damaged(info: Dictionary)
signal died(info: Dictionary)
signal changed(health: int, armor: int)

var max_health: int = 100
var health: int = 100
var armor: int = 0
var max_armor: int = 0
var alive: bool = true


func reset(armor_value: int = 0) -> void:
	health = max_health
	armor = armor_value
	max_armor = armor_value
	alive = true
	changed.emit(health, armor)


## info keys: amount, zone, attacker (String), weapon (String), distance
func take_hit(info: Dictionary) -> Dictionary:
	if not alive:
		return {}
	var r := DamageModel.apply(health, armor, int(info.get("amount", 0)), float(GameData.armor.get("absorb_ratio", 1.0)))
	health = r.health
	armor = r.armor
	var out := info.duplicate()
	out.merge(r, true)
	out["headshot"] = info.get("zone", "") == "head"
	damaged.emit(out)
	changed.emit(health, armor)
	if r.lethal:
		alive = false
		died.emit(out)
	return out
