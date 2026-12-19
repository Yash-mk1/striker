class_name BuyPresets
extends RefCounted
## Quick-buy presets (SAVE / HALF / FULL). The player defines them in Settings -> Buy presets;
## until a tier is defined its quick-buy button just says to set it first.
## A preset: {gun: "" | one of GUNS, side: "" | hush | hammer,
##            shield: none | light | heavy, abil: {C: 0..3, Q: 0..3, E: 0..3}}

const TIERS := ["eco", "half", "full"]
const NAMES := {"eco": "SAVE", "half": "HALF", "full": "FULL"}
const GUNS := ["", "hornet", "boar", "heron", "wasp", "falcon", "kestrel", "raptor", "rhino", "longbow"]
const SIDES := ["", "hush", "hammer"]
const SHIELDS := ["none", "light", "heavy"]
const ABIL_SLOTS := ["C", "Q", "E"]


static func empty() -> Dictionary:
	return {"gun": "", "side": "", "shield": "none", "abil": {"C": 0, "Q": 0, "E": 0}}


## What the buttons in Settings offer as a starting point.
static func suggested(tier: String) -> Dictionary:
	match tier:
		"eco": return {"gun": "", "side": "hush", "shield": "light", "abil": {"C": 0, "Q": 0, "E": 0}}
		"half": return {"gun": "wasp", "side": "", "shield": "light", "abil": {"C": 1, "Q": 1, "E": 0}}
	return {"gun": "raptor", "side": "", "shield": "heavy", "abil": {"C": 1, "Q": 1, "E": 1}}


static func is_set(tier: String) -> bool:
	return Settings.buy_presets.has(tier)


## The stored preset, or empty() when the player hasn't defined one.
static func get_preset(tier: String) -> Dictionary:
	var p: Dictionary = Settings.buy_presets.get(tier, {})
	if p.is_empty():
		return empty()
	var out := empty()
	out.gun = str(p.get("gun", ""))
	out.side = str(p.get("side", ""))
	out.shield = str(p.get("shield", "none"))
	for s in ABIL_SLOTS:
		out.abil[s] = clampi(int(p.get("abil", {}).get(s, 0)), 0, 3)
	return out


static func save(tier: String, preset: Dictionary) -> void:
	var all := Settings.buy_presets.duplicate(true)
	all[tier] = preset
	Settings.buy_presets = all
	Settings.save_settings()


static func set_field(tier: String, key: String, value: Variant, slot := "") -> void:
	var p := get_preset(tier)
	if key == "abil":
		p.abil[slot] = clampi(int(value), 0, 3)
	else:
		p[key] = value
	save(tier, p)


static func clear(tier: String) -> void:
	var all := Settings.buy_presets.duplicate(true)
	all.erase(tier)
	Settings.buy_presets = all
	Settings.save_settings()


## Buys a tier for the human, in the order gun, sidearm, shield, abilities, spending only what
## the credits allow (the host validates every purchase again online). Returns the item names bought.
static func run(manager: MatchManager, tier: String) -> Array:
	var bought: Array = []
	if not is_set(tier) or manager == null or not manager.human_can_buy():
		return bought
	var p := get_preset(tier)
	var st := manager.human_stats
	var credits := st.credits
	var gun := str(p.gun)
	if gun != "" and st.primary != gun:
		var price := int(GameData.weapon(gun).get("price", 0))
		if price <= credits and manager.human_buy("weapon", gun):
			credits -= price
			bought.append(str(GameData.weapon(gun).get("name", gun)))
	var side := str(p.side)
	if side != "" and st.sidearm != side:
		var price2 := int(GameData.weapon(side).get("price", 0))
		if price2 <= credits and manager.human_buy("weapon", side):
			credits -= price2
			bought.append(str(GameData.weapon(side).get("name", side)))
	var sh := str(p.shield)
	if sh != "none":
		var a: Dictionary = GameData.armor.get("types", {}).get(sh, {})
		var pr := int(a.get("price", 0))
		if st.armor < int(a.get("value", 0)) and pr <= credits and manager.human_buy("armor", sh):
			credits -= pr
			bought.append("%s shield" % sh)
	var kit := st.kit
	if kit:
		for s in ABIL_SLOTS:
			var want := mini(int(p.abil[s]), kit.max_charges(s))
			var have := int(kit.charges.get(s, 0))
			for i in maxi(want - have, 0):
				var ap := kit.price(s)
				if kit.can_buy(s) and ap <= credits and manager.human_buy("ability", s):
					credits -= ap
					bought.append(str(kit.ability(s).get("name", s)))
	return bought
