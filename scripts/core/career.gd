class_name Career
extends RefCounted
## Your record across matches, kept on this phone in user://career.json: totals, per-agent / per-gun / per-map
## stats, the last matches, account XP and level, and achievements. Every finished match with you in it adds to it
## (bot matches and matches with friends alike; each phone keeps its own player's record). Training doesn't count.

const PATH := "user://career.json"
const VERSION := 1
const HISTORY_MAX := 30
const LEVEL_MAX := 100

## Level titles shown with the level (from this level up).
const TITLES := [[1, "Recruit"], [5, "Operator"], [10, "Veteran"], [20, "Elite"], [35, "Specialist"], [50, "Legend"]]

## [id, name, how to get it]
const ACHIEVEMENTS := [
	["first_win", "First Win", "Win a match"],
	["regular", "Regular", "Finish 25 matches"],
	["centurion", "Centurion", "100 kills"],
	["thousand", "Thousand", "1000 kills"],
	["headhunter", "Headhunter", "50 headshot kills"],
	["opener", "Opener", "10 first bloods"],
	["planter", "Planter", "Plant the Core 10 times"],
	["defuser", "Defuser", "Defuse the Core 5 times"],
	["triple", "Triple", "3 kills in one round"],
	["ace", "Ace", "Kill all 5 enemies in one round"],
	["mvp", "Match MVP", "Be the match MVP"],
	["mvp5", "Star Player", "Be the match MVP 5 times"],
	["flawless", "Flawless", "Win a match without losing a round"],
	["dm_win", "Last One Standing", "Win a Deathmatch"],
	["tourist", "Tourist", "Win on every map"],
	["versatile", "Versatile", "Play a match with every agent"],
	["up_close", "Up Close", "Get a knife kill"],
	["boar_rush", "Boar Rush", "10 kills with the Boar"],
]

static var _data: Dictionary = {}
static var _loaded := false
## Tests point this somewhere else so they never touch the real record.
static var path := PATH


static func blank() -> Dictionary:
	return {"version": VERSION, "xp": 0, "matches": 0, "wins": 0, "losses": 0, "draws": 0, "rounds": 0,
		"rounds_won": 0, "kills": 0, "deaths": 0, "assists": 0, "damage": 0, "hits": 0, "head_hits": 0,
		"hs_kills": 0, "first_bloods": 0, "plants": 0, "defuses": 0, "mvps": 0, "aces": 0, "triples": 0,
		"best_kills": 0, "seconds": 0, "agents": {}, "weapons": {}, "maps": {}, "modes": {}, "history": [],
		"achievements": {}}


static func data() -> Dictionary:
	if not _loaded:
		load_file()
	return _data


static func load_file() -> void:
	_loaded = true
	_data = blank()
	if not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		for k in parsed:
			_data[k] = parsed[k]   # keys added in later versions keep their blank default


static func save_file() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data()))


static func reset() -> void:
	_data = blank()
	_loaded = true
	save_file()


# ------------------------------------------------------------------ levels

## XP needed to go from `level` to the next one: 500 at level 1, +100 per level after.
static func xp_for_level(level: int) -> int:
	return 500 + 100 * (level - 1)


## [level, xp into this level, xp needed for the next] for a total.
static func level_info(total_xp: int) -> Array:
	var level := 1
	var left := total_xp
	while level < LEVEL_MAX and left >= xp_for_level(level):
		left -= xp_for_level(level)
		level += 1
	return [level, left, xp_for_level(level)]


static func level() -> int:
	return int(level_info(int(data().xp))[0])


static func title_for(lv: int) -> String:
	var t := "Recruit"
	for pair in TITLES:
		if lv >= int(pair[0]):
			t = pair[1]
	return t


## XP for one match. `m` holds the match's numbers for you (see record_match).
static func xp_for(m: Dictionary) -> int:
	var xp := 100                                       # finishing a match
	if m.ffa:
		xp += 15 * int(m.kills) + (150 if m.result == "W" else 0)
	else:
		xp += 10 * int(m.rounds) + 20 * int(m.kills) + 10 * int(m.assists)
		xp += 30 * (int(m.plants) + int(m.defuses))
		xp += {"W": 200, "D": 80}.get(m.result, 0)
	if m.mvp:
		xp += 50
	return xp


# ------------------------------------------------------------------ recording

## Adds a finished match. `m` (all about you):
## {mode, map, agent, ffa, result "W"/"L"/"D", rounds, rounds_won, kills, deaths, assists, damage, score,
##  first_bloods, plants, defuses, mvp, seconds, place (Deathmatch), tracker {weapons {name: [kills, hs]},
##  hits, head_hits, triples, aces, knife_kills}}.
## Returns {xp, level_before, level_after, achievements: [names newly earned]}.
static func record_match(m: Dictionary) -> Dictionary:
	var d := data()
	var before := level()
	var t: Dictionary = m.get("tracker", {})
	d.matches += 1
	match str(m.result):
		"W": d.wins += 1
		"L": d.losses += 1
		_: d.draws += 1
	d.rounds += int(m.get("rounds", 0))
	d.rounds_won += int(m.get("rounds_won", 0))
	for k in ["kills", "deaths", "assists", "damage", "first_bloods", "plants", "defuses", "seconds"]:
		d[k] += int(m.get(k, 0))
	d.hits += int(t.get("hits", 0))
	d.head_hits += int(t.get("head_hits", 0))
	d.triples += int(t.get("triples", 0))
	d.aces += int(t.get("aces", 0))
	d.best_kills = maxi(int(d.best_kills), int(m.get("kills", 0)))
	if m.get("mvp", false):
		d.mvps += 1
	var won := str(m.result) == "W"
	var ag: Dictionary = d.agents.get(m.agent, {"matches": 0, "wins": 0, "kills": 0, "deaths": 0, "assists": 0, "damage": 0})
	ag.matches += 1
	ag.wins += int(won)
	for k in ["kills", "deaths", "assists", "damage"]:
		ag[k] += int(m.get(k, 0))
	if str(m.agent) != "":
		d.agents[m.agent] = ag
	var mp: Dictionary = d.maps.get(m.map, {"matches": 0, "wins": 0})
	mp.matches += 1
	mp.wins += int(won)
	d.maps[m.map] = mp
	var md: Dictionary = d.modes.get(m.mode, {"matches": 0, "wins": 0})
	md.matches += 1
	md.wins += int(won)
	d.modes[m.mode] = md
	var weapons: Dictionary = t.get("weapons", {})
	for w in weapons:
		var row: Dictionary = d.weapons.get(w, {"kills": 0, "hs": 0})
		row.kills += int(weapons[w][0])
		row.hs += int(weapons[w][1])
		d.weapons[w] = row
		d.hs_kills += int(weapons[w][1])
	var xp := xp_for(m)
	d.xp += xp
	var entry := {"t": int(Time.get_unix_time_from_system()), "mode": m.mode, "map": m.map, "agent": m.agent,
		"result": m.result, "score": m.get("score_text", ""), "k": int(m.kills), "d": int(m.deaths), "a": int(m.assists),
		"dmg": int(m.get("damage", 0)),
		"acs": int(m.get("score", 0)) / int(m.rounds) if int(m.get("rounds", 0)) > 0 and not m.ffa else 0,   # (no rounds in Deathmatch)
		"mvp": bool(m.get("mvp", false)), "xp": xp, "place": int(m.get("place", 0))}
	d.history.push_front(entry)
	while d.history.size() > HISTORY_MAX:
		d.history.pop_back()
	var earned := _check_achievements(m, t)
	save_file()
	return {"xp": xp, "level_before": before, "level_after": level(), "achievements": earned}


static func _check_achievements(m: Dictionary, t: Dictionary) -> Array:
	var d := data()
	var got := []
	var give := func(id: String, cond: bool):
		if cond and not d.achievements.has(id):
			d.achievements[id] = int(Time.get_unix_time_from_system())
			got.append(achievement_name(id))
	var won := str(m.result) == "W"
	give.call("first_win", d.wins >= 1)
	give.call("regular", d.matches >= 25)
	give.call("centurion", d.kills >= 100)
	give.call("thousand", d.kills >= 1000)
	give.call("headhunter", d.hs_kills >= 50)
	give.call("opener", d.first_bloods >= 10)
	give.call("planter", d.plants >= 10)
	give.call("defuser", d.defuses >= 5)
	give.call("triple", d.triples >= 1 or d.aces >= 1)
	give.call("ace", d.aces >= 1)
	give.call("mvp", d.mvps >= 1)
	give.call("mvp5", d.mvps >= 5)
	give.call("flawless", won and not m.ffa and int(m.get("rounds", 0)) > 0 and int(m.get("rounds_won", 0)) == int(m.get("rounds", 0)))
	give.call("dm_win", won and m.ffa)
	var all_maps := true
	for id in MapLayouts.IDS:
		all_maps = all_maps and int(d.maps.get(id, {}).get("wins", 0)) > 0
	give.call("tourist", all_maps)
	var all_agents := true
	for id in GameData.agent_order:
		all_agents = all_agents and d.agents.has(id)
	give.call("versatile", all_agents and GameData.agent_order.size() > 0)
	give.call("up_close", int(t.get("knife_kills", 0)) > 0)
	give.call("boar_rush", int(d.weapons.get("Boar", {}).get("kills", 0)) >= 10)
	return got


static func achievement_name(id: String) -> String:
	for a in ACHIEVEMENTS:
		if a[0] == id:
			return a[1]
	return id


# ------------------------------------------------------------------ handy numbers

static func ratio(a: float, b: float) -> float:
	return a / maxf(b, 1.0)


## Headshot share of your hits, in percent.
static func hs_percent(d: Dictionary) -> float:
	return 100.0 * float(d.get("head_hits", 0)) / maxf(float(d.get("hits", 0)), 1.0)


static func win_percent(d: Dictionary) -> float:
	return 100.0 * float(d.get("wins", 0)) / maxf(float(d.get("matches", 0)), 1.0)
