class_name Crates
extends RefCounted
## Skin crates (lobby > SHOP). A crate holds ONE random skin for ONE gun. It can drop its own rarity and every rarity
## below it (Common: common only ... Legendary: all four), and never something you already own.
## The currency is Core Bits, written CB on screen ("coins" in the code and the save file). They come from playing: every match gives as many
## as XP. Nothing here costs real money.
## The server owns the balance and the skins (Online, server/schema.sql: same prices, odds and skins there). user://crates.json
## is this phone's copy, so the lobby and your guns work without internet.

const PATH := "user://crates.json"
const VERSION := 1
const WELCOME_COINS := 1000

const TIERS := ["common", "rare", "epic", "legendary"]
const RARITY := {
	"common": {"name": "COMMON", "color": Color(0.72, 0.77, 0.84)},
	"rare": {"name": "RARE", "color": Color(0.25, 0.66, 1.0)},
	"epic": {"name": "EPIC", "color": Color(0.76, 0.38, 1.0)},
	"legendary": {"name": "LEGENDARY", "color": Color(1.0, 0.68, 0.2)},
}
## Price in Core Bits (a full match gives roughly 300-800) and the drop chances in percent.
const CRATES := {
	"common": {"price": 400, "odds": {"common": 100}},
	"rare": {"price": 900, "odds": {"rare": 40, "common": 60}},
	"epic": {"price": 1800, "odds": {"epic": 25, "rare": 40, "common": 35}},
	"legendary": {"price": 3500, "odds": {"legendary": 20, "epic": 30, "rare": 30, "common": 20}},
}

static var _d: Dictionary = {}
static var _loaded := false
## Tests point this somewhere else so they never touch the real inventory.
static var path := PATH


static func data() -> Dictionary:
	if not _loaded:
		load_file()
	return _d


static func load_file() -> void:
	_loaded = true
	_d = {"version": VERSION, "coins": WELCOME_COINS, "xp_paid": 0, "opened": 0, "owned": {}}
	if FileAccess.file_exists(path):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
		if parsed is Dictionary:
			for k in parsed:
				_d[k] = parsed[k]
			return
	# First time: whatever you already had on a gun stays yours.
	for gun in Settings.gun_skins:
		var f := str(Settings.gun_skins[gun])
		if GunSkins.FINISHES.has(f) and GunSkins.rarity(f) != "":
			_d.owned[gun] = [f]
	save_file()


static func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_d))


## Your balance. Pays out the XP earned since the last look (a Career reset never takes coins away).
static func coins() -> int:
	var d := data()
	var xp := int(Career.data().xp)
	if xp != int(d.xp_paid):
		d.coins = int(d.coins) + maxi(0, xp - int(d.xp_paid))
		d.xp_paid = xp
		save_file()
	return int(d.coins)


static func owns(gun: String, finish: String) -> bool:
	return GunSkins.rarity(finish) == "" or finish in data().owned.get(gun, [])


static func grant(gun: String, finish: String) -> void:
	var d := data()
	if owns(gun, finish):
		return
	var l: Array = d.owned.get(gun, [])
	l.append(finish)
	d.owned[gun] = l
	save_file()


## The server's word on your balance and skins replaces this phone's.
static func take_server(cb: int, owned: Dictionary, opened: int) -> void:
	var d := data()
	d.coins = cb
	d.xp_paid = int(Career.data().xp)
	d.opened = opened
	d.owned = owned.duplicate(true)
	save_file()


## Every [gun, finish] of a rarity you don't have yet.
static func missing(tier: String) -> Array:
	var out := []
	for f in GunSkins.ORDER:
		if GunSkins.rarity(f) != tier:
			continue
		for g in GunSkins.guns():
			if not owns(g, f):
				out.append([g, f])
	return out


## The chances right now: a rarity you have completed is out, its share goes to the others.
static func odds(crate: String) -> Dictionary:
	var base: Dictionary = CRATES[crate].odds
	var out := {}
	var total := 0.0
	for t in base:
		if not missing(t).is_empty():
			out[t] = float(base[t])
			total += float(base[t])
	for t in out:
		out[t] = out[t] * 100.0 / total
	return out


static func can_open(crate: String) -> bool:
	return coins() >= int(CRATES[crate].price) and not odds(crate).is_empty()


## Pays for a crate and opens it on this phone alone (tests; the shop asks the server, Online.open_crate). Returns {gun, finish, tier}, or {} when you can't. The skin is yours and saved
## before the animation starts, so closing the game half-way loses nothing.
static func open(crate: String, rng: RandomNumberGenerator = null) -> Dictionary:
	if not can_open(crate):
		return {}
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var chance := odds(crate)
	var roll := rng.randf() * 100.0
	var tier: String = chance.keys().back()
	for t in chance:
		roll -= float(chance[t])
		if roll < 0.0:
			tier = t
			break
	var pool := missing(tier)
	var pick: Array = pool[rng.randi() % pool.size()]
	_d.coins = int(_d.coins) - int(CRATES[crate].price)
	_d.opened = int(_d.opened) + 1
	grant(pick[0], pick[1])
	return {"gun": pick[0], "finish": pick[1], "tier": tier}
