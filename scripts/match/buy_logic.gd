class_name BuyLogic
extends RefCounted
## Buying, selling and refunds during the buy phase. Pure functions over CombatantStats,
## so the server can validate every purchase.


## Attempts a purchase. kind: "weapon" | "armor". Returns true on success.
## allow_rebuy: buying the gun you already carry (players only) gets you a fresh one and drops the
## old one at your feet for a teammate, like buying a spare in Valorant. stats.rebought names the slot.
static func buy(stats: CombatantStats, kind: String, item_id: String, allow_rebuy := false) -> bool:
	stats.rebought = ""
	if kind == "weapon":
		var def := GameData.weapon(item_id)
		if def.is_empty() or def.get("slot") == "melee":
			return false
		var price := int(def.get("price", 0))
		var slot: String = def["slot"]
		var current: String = stats.primary if slot == "primary" else stats.sidearm
		if current == item_id:
			if not allow_rebuy or stats.credits < price:
				return false
			stats.credits -= price
			if price > 0:
				stats.buy_refunds.append({"kind": "weapon", "slot": slot, "id": item_id, "price": price, "previous": current})
			stats.rebought = slot
			return true
		# Swapping: the gun bought this round in that slot is sold back first (full refund), so with
		# 5000 credits Raptor (2900) -> Longbow (4700) leaves 300, and back to Raptor leaves 2100.
		# Check before touching anything, so a swap you can't afford changes nothing.
		var refund := refund_available(stats, slot)
		if stats.credits + refund < price:
			return false
		if refund > 0:
			stats.credits += _refund_for_slot(stats, slot)
			current = stats.primary if slot == "primary" else stats.sidearm   # what you had before that buy
		stats.credits -= price
		if slot == "primary":
			stats.primary = item_id
		else:
			stats.sidearm = item_id
		if price > 0:
			stats.buy_refunds.append({"kind": "weapon", "slot": slot, "id": item_id, "price": price, "previous": current})
		return true
	if kind == "ability":
		var kit := stats.kit
		if kit == null or not kit.can_buy(item_id):
			return false
		var p := kit.price(item_id)
		if stats.credits < p:
			return false
		stats.credits -= p
		kit.charges[item_id] += 1
		stats.buy_refunds.append({"kind": "ability", "id": item_id, "price": p})
		return true
	if kind == "armor":
		var types: Dictionary = GameData.armor.get("types", {})
		if not types.has(item_id):
			return false
		var value := int(types[item_id]["value"])
		var price := int(types[item_id]["price"])
		if stats.armor >= value:
			return false
		var refund := armor_refund_available(stats)
		if stats.credits + refund < price:
			return false
		stats.credits += _refund_armor(stats)
		stats.credits -= price
		var previous := stats.armor   # e.g. a light shield kept from last round comes back if you sell
		stats.armor = value
		stats.buy_refunds.append({"kind": "armor", "id": item_id, "price": price, "previous_armor": previous})
		return true
	return false


## Sells an item bought this round (full refund). Returns true on success.
static func sell(stats: CombatantStats, kind: String, slot_or_id: String) -> bool:
	if kind == "weapon":
		var refund := _refund_for_slot(stats, slot_or_id)
		if refund <= 0:
			return false
		stats.credits += refund
		return true
	if kind == "ability":
		for i in range(stats.buy_refunds.size() - 1, -1, -1):
			var e: Dictionary = stats.buy_refunds[i]
			if e.kind == "ability" and e.id == slot_or_id and stats.kit and stats.kit.charges[slot_or_id] > 0:
				stats.buy_refunds.remove_at(i)
				stats.kit.charges[slot_or_id] -= 1
				stats.credits += int(e.price)
				return true
		return false
	if kind == "armor":
		var r := _refund_armor(stats)
		if r <= 0:
			return false
		stats.credits += r
		return true
	return false


## Money you'd get back for the gun bought this round in `slot` (0 if none). Changes nothing.
static func refund_available(stats: CombatantStats, slot: String) -> int:
	for i in range(stats.buy_refunds.size() - 1, -1, -1):
		var e: Dictionary = stats.buy_refunds[i]
		if e.kind == "weapon" and e.slot == slot:
			return int(e.price)
	return 0


## Money you'd get back for the shield bought this round (0 if none). Changes nothing.
static func armor_refund_available(stats: CombatantStats) -> int:
	for i in range(stats.buy_refunds.size() - 1, -1, -1):
		var e: Dictionary = stats.buy_refunds[i]
		if e.kind == "armor":
			return int(e.price)
	return 0


## Can `stats` buy this gun or shield right now, counting the swap refund?
static func can_afford(stats: CombatantStats, kind: String, item_id: String) -> bool:
	if kind == "weapon":
		var def := GameData.weapon(item_id)
		var slot := str(def.get("slot", ""))
		return int(def.get("price", 0)) <= stats.credits + refund_available(stats, slot)
	if kind == "armor":
		var t: Dictionary = GameData.armor.get("types", {}).get(item_id, {})
		return int(t.get("price", 0)) <= stats.credits + armor_refund_available(stats)
	return true


static func _refund_for_slot(stats: CombatantStats, slot: String) -> int:
	for i in range(stats.buy_refunds.size() - 1, -1, -1):
		var e: Dictionary = stats.buy_refunds[i]
		if e.kind == "weapon" and e.slot == slot:
			stats.buy_refunds.remove_at(i)
			if slot == "primary":
				stats.primary = e.previous
			else:
				stats.sidearm = e.previous
			return int(e.price)
	return 0


static func _refund_armor(stats: CombatantStats) -> int:
	for i in range(stats.buy_refunds.size() - 1, -1, -1):
		var e: Dictionary = stats.buy_refunds[i]
		if e.kind == "armor":
			stats.buy_refunds.remove_at(i)
			stats.armor = int(e.previous_armor)
			return int(e.price)
	return 0


## Simple bot buying strategy, team-aware via `team_avg` (average team credits).
## Returns a list of [kind, id] purchases (already applied to stats).
static func bot_buy(stats: CombatantStats, team_avg: int, pistol_round: bool, rng: RandomNumberGenerator) -> Array:
	var bought := []
	if pistol_round:
		var r := rng.randf()
		if r < 0.35 and buy(stats, "armor", "light"):
			bought.append(["armor", "light"])
		elif r < 0.7 and buy(stats, "weapon", "hush"):
			bought.append(["weapon", "hush"])
		elif buy(stats, "weapon", "hammer"):
			bought.append(["weapon", "hammer"])
		return bought
	var pick := rng.randf()
	var rifle := "raptor" if pick < 0.45 else ("kestrel" if pick < 0.8 else ("falcon" if pick < 0.92 else "rhino"))
	var full_buy := stats.credits >= 3900 and team_avg >= 3400
	if stats.primary in ["raptor", "kestrel", "longbow", "rhino"]:
		if stats.armor < 50 and buy(stats, "armor", "heavy"):
			bought.append(["armor", "heavy"])
		return bought
	if full_buy:
		if stats.credits >= 5700 and rng.randf() < 0.15:
			rifle = "longbow"
		if buy(stats, "weapon", rifle):
			bought.append(["weapon", rifle])
		if buy(stats, "armor", "heavy"):
			bought.append(["armor", "heavy"])
		elif buy(stats, "armor", "light"):
			bought.append(["armor", "light"])
	elif stats.credits >= 2400 and team_avg >= 2000:
		# Half buy / force: a cheaper primary and a light shield.
		var h := rng.randf()
		var gun := "wasp" if h < 0.4 else ("falcon" if h < 0.65 else ("heron" if h < 0.85 else "boar"))
		if gun == "falcon" and stats.credits < 2500:
			gun = "wasp"
		if buy(stats, "weapon", gun):
			bought.append(["weapon", gun])
		if buy(stats, "armor", "light"):
			bought.append(["armor", "light"])
	elif stats.credits >= 1300 and team_avg < 2000:
		# Eco: save most. Sometimes a cheap pistol, or a cheap shotgun / SMG when there is plenty to spare.
		var e := rng.randf()
		if stats.credits >= 2200 and e < 0.3:
			var cheap := "boar" if rng.randf() < 0.5 else "hornet"
			if buy(stats, "weapon", cheap):
				bought.append(["weapon", cheap])
		elif e < 0.55 and buy(stats, "weapon", "hammer"):
			bought.append(["weapon", "hammer"])
	return bought



## Bots spend what is left on abilities after weapons and shields.
static func bot_buy_abilities(stats: CombatantStats) -> void:
	if stats.kit == null:
		return
	# Paid abilities in a sensible order (includes bought signatures like Blaze's Flames).
	for slot in ["C", "Q", "E", "C", "Q", "E", "C"]:
		if stats.kit.can_buy(slot) and stats.credits >= stats.kit.price(slot) + 200:
			buy(stats, "ability", slot)
