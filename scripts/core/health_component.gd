class_name HealthComponent
extends Node
## Health + armor pool. Health and armor are tracked separately; there is no
## automatic regeneration (healing will come from abilities later).

signal damaged(info: Dictionary)
signal died(info: Dictionary)

## Called after every hit as hook.call(out, health_component) (AbilityWorld: Holyfire burn, Leech heal).
static var hit_hooks: Array[Callable] = []
signal changed(health: int, armor: int)

var max_health: int = 100
var health: int = 100
var armor: int = 0
var max_armor: int = 0
var alive: bool = true
var invulnerable := false        # e.g. teleport transit: hits are ignored
var death_guard: Callable        # e.g. Blessing of the Holyfire: called instead of dying; must restore health


func reset(armor_value: int = 0) -> void:
	health = max_health
	armor = armor_value
	max_armor = armor_value
	alive = true
	changed.emit(health, armor)


## info keys: amount, zone, attacker (String), weapon (String), distance
func take_hit(info: Dictionary) -> Dictionary:
	if not alive or invulnerable:
		return {}
	var r := DamageModel.apply(health, armor, int(info.get("amount", 0)), float(GameData.armor.get("absorb_ratio", 1.0)))
	if r.lethal and death_guard.is_valid():
		var guard := death_guard
		death_guard = Callable()
		guard.call(info)
		return {"guarded": true}
	var dealt := (health + armor) - (int(r.health) + int(r.armor))
	health = r.health
	armor = r.armor
	var out := info.duplicate()
	out["dealt"] = dealt
	out.merge(r, true)
	out["headshot"] = info.get("zone", "") == "head"
	damaged.emit(out)
	changed.emit(health, armor)
	if r.lethal:
		alive = false
		died.emit(out)
	for h in hit_hooks:
		if h.is_valid():
			h.call(out, self)
	return out


## Client: apply authoritative values sent by the host for the local player.
func apply_remote(new_health: int, new_armor: int, info: Dictionary) -> void:
	if not alive:
		return
	var out := info.duplicate()
	out["health_dealt"] = health - new_health
	out["armor_dealt"] = armor - new_armor
	# "sync" updates (heals, armour break, Leech) only set the numbers: no hit flash.
	var hurt: bool = (new_health < health or new_armor < armor) and not info.get("sync", false)
	health = new_health
	armor = new_armor
	out["headshot"] = info.get("zone", "") == "head"
	if hurt:
		damaged.emit(out)
	changed.emit(health, armor)
	if health <= 0:
		alive = false
		died.emit(out)

var _heal_accum := 0.0


## Heal by `amount` (fractions accumulate), capped at max health. Returns HP restored.
func heal(amount: float) -> int:
	if not alive:
		return 0
	_heal_accum += amount
	var whole := int(_heal_accum)
	if whole <= 0:
		return 0
	_heal_accum -= whole
	var before := health
	health = mini(health + whole, max_health)
	return health - before
