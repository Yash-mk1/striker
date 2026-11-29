extends Node
## Loads all data-driven game content (weapons, armor, player tuning).
## Autoloaded as `GameData`. Nothing in gameplay code hardcodes these numbers.

const WEAPONS_PATH := "res://data/weapons.json"
const MODES_PATH := "res://data/modes.json"
const AGENTS_PATH := "res://data/agents.json"

var weapons: Dictionary = {}        # id -> weapon definition
var weapon_order: Array[String] = []
var armor: Dictionary = {}
var penetration: Dictionary = {}
var player: Dictionary = {}
var modes: Dictionary = {}
var agents: Dictionary = {}          # id -> agent definition
var agent_order: Array[String] = []
var world_lore := ""
var ult_sources: Dictionary = {}
var bot_difficulty: Dictionary = {}
## Set by the main menu before loading a match scene.
var match_setup: Dictionary = {"mode": "swiftplay", "side": "random", "difficulty": "normal"}
var start_tutorial := false   # Training opens with the guided tutorial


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
	var ad: Variant = load_json(AGENTS_PATH)
	if typeof(ad) == TYPE_DICTIONARY:
		agents.clear()
		agent_order.clear()
		ult_sources = ad.get("ult_sources", {})
		world_lore = str(ad.get("world", ""))
		for a in ad.get("agents", []):
			agents[a["id"]] = a
			agent_order.append(a["id"])
	var md: Variant = load_json(MODES_PATH)
	if typeof(md) == TYPE_DICTIONARY:
		bot_difficulty = md.get("bot_difficulty", {})
		modes.clear()
		for k in md:
			if typeof(md[k]) == TYPE_DICTIONARY and md[k].has("rounds_to_win"):
				modes[k] = md[k]


var _ability_icons := {}

## White 128 px icon for one agent ability (assets/icons/abilities/<agent>_<slot>.png).
func ability_icon(agent_id: String, slot: String) -> Texture2D:
	var key := "%s_%s" % [agent_id, slot]
	if not _ability_icons.has(key):
		var path := "res://assets/icons/abilities/%s.png" % key
		_ability_icons[key] = load(path) if ResourceLoader.exists(path) else null
	return _ability_icons[key]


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
		if weapons[id].get("slot") == slot and not weapons[id].get("hidden", false):
			out.append(weapons[id])
	return out


func armor_value(kind: String) -> int:
	return int(armor.get("types", {}).get(kind, {}).get("value", 0))


func p(key: String, fallback: float = 0.0) -> float:
	return float(player.get(key, fallback))


func mode(id: String) -> Dictionary:
	return modes.get(id, modes.get("standard", {}))


func agent(id: String) -> Dictionary:
	return agents.get(id, agents.get(agent_order[0], {}) if not agent_order.is_empty() else {})


static func color_of(arr: Variant, fallback := Color.WHITE) -> Color:
	if arr is Array and arr.size() >= 3:
		return Color(float(arr[0]), float(arr[1]), float(arr[2]))
	return fallback
