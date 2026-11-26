extends Node
## Loads all data-driven game content (weapons, armor, player tuning).
## Autoloaded as `GameData`. Nothing in gameplay code hardcodes these numbers.

const WEAPONS_PATH := "res://data/weapons.json"

var weapons: Dictionary = {}        # id -> weapon definition
var weapon_order: Array[String] = []
var armor: Dictionary = {}
var penetration: Dictionary = {}
var player: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	var data: Variant = load_json(WEAPONS_PATH)
	if typeof(data) != TYPE_DICTIONARY:
		push_error("GameData: could not parse %s" % WEAPONS_PATH)
		return
	armor = data.get("armor", {})
	penetration = data.get("penetration", {})
	player = data.get("player", {})
	weapons.clear()
	weapon_order.clear()
	for w in data.get("weapons", []):
		weapons[w["id"]] = w
		weapon_order.append(w["id"])


static func load_json(path: String) -> Variant:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


func weapon(id: String) -> Dictionary:
	return weapons.get(id, {})


func weapons_for_slot(slot: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in weapon_order:
		if weapons[id].get("slot") == slot:
			out.append(weapons[id])
	return out


func armor_value(kind: String) -> int:
	return int(armor.get("types", {}).get(kind, {}).get("value", 0))


func p(key: String, fallback: float = 0.0) -> float:
	return float(player.get(key, fallback))
