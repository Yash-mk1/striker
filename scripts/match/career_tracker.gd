class_name CareerTracker
extends Node
## Watches a match for the player on this phone (kills per gun, headshots, hits, multi-kills) and, when the
## match ends, adds it to the Career record. Added by the match scene; bots-only matches have no tracker.

var manager: MatchManager
var result: Dictionary = {}            # what Career.record_match returned (XP, levels, achievements) once recorded
var weapons := {}                       # gun name -> [kills, headshot kills]
var hits := 0
var head_hits := 0
var triples := 0
var aces := 0
var knife_kills := 0
var _round_kills := 0
var _started_ms := 0

signal recorded(result: Dictionary)


static func attach(m: MatchManager) -> CareerTracker:
	var t := CareerTracker.new()
	t.name = "CareerTracker"
	t.manager = m
	m.add_child(t)
	return t


func _ready() -> void:
	_started_ms = Time.get_ticks_msec()
	Events.kill.connect(_on_kill)
	Events.player_hit_confirmed.connect(_on_hit)
	manager.round_started.connect(func(_n): _round_kills = 0)
	manager.match_ended.connect(_on_match_ended)


func _me() -> CombatantStats:
	return manager.human_stats if is_instance_valid(manager) else null


func _on_hit(info: Dictionary) -> void:
	hits += 1
	if str(info.get("zone", "")) == "head" or bool(info.get("headshot", false)):
		head_hits += 1


func _on_kill(info: Dictionary) -> void:
	var me := _me()
	if me == null:
		return
	if info.has("attacker_id"):
		if int(info.attacker_id) != me.id:
			return
	elif str(info.get("attacker", "")) != me.display_name:
		return
	if int(info.get("victim_team", -2)) == me.team and not manager.is_ffa():
		return   # (no credit for a teammate)
	var w := str(info.get("weapon", ""))
	var row: Array = weapons.get(w, [0, 0])
	row[0] += 1
	if info.get("headshot", false):
		row[1] += 1
	weapons[w] = row
	if w == "Combat Knife":
		knife_kills += 1
	if manager.is_ffa():
		return
	_round_kills += 1
	if _round_kills == 3:
		triples += 1
	if _round_kills == 5:
		aces += 1


## Your numbers from the match-end summary (the host's, so every phone agrees).
func summary_for_me(info: Dictionary) -> Dictionary:
	var me := _me()
	var out := {"mode": manager.mode_id, "map": manager.map_id, "agent": me.agent_id if me else "", "ffa": manager.is_ffa(),
		"rounds": int(info.get("rounds", 0)), "kills": me.kills if me else 0, "deaths": me.deaths if me else 0,
		"assists": me.assists if me else 0, "score": me.score if me else 0, "damage": 0, "first_bloods": 0,
		"plants": 0, "defuses": 0, "seconds": (Time.get_ticks_msec() - _started_ms) / 1000}
	for row in info.get("rows", []):
		if me and int(row.get("id", -1)) == me.id:
			for k in ["kills", "deaths", "assists", "score", "damage", "first_bloods", "plants", "defuses"]:
				out[k] = int(row.get(k, out[k]))
			if str(row.get("agent", "")) != "":
				out["agent"] = row.agent
	var team := me.team if me else 0
	if manager.is_ffa():
		var place := 1
		if manager.has_method("ranking"):
			place = (manager as DeathmatchManager).ranking().find(me) + 1
		out["place"] = place
		out["result"] = "W" if place == 1 else "L"
		out["rounds_won"] = 0
		out["score_text"] = "#%d" % place
	else:
		var w := int(info.get("winner_team", -1))
		out["result"] = "D" if w < 0 else ("W" if w == team else "L")
		var sc: Array = info.get("score", [0, 0])
		out["rounds_won"] = int(sc[team])
		out["score_text"] = "%d-%d" % [int(sc[team]), int(sc[1 - team])]
	var mvp: Dictionary = info.get("mvp", {})
	out["mvp"] = me != null and not mvp.is_empty() and str(mvp.get("name", "")) == me.display_name \
		and int(mvp.get("team", -1)) == me.team and not bool(mvp.get("is_bot", false))
	out["tracker"] = {"weapons": weapons, "hits": hits, "head_hits": head_hits, "triples": triples, "aces": aces,
		"knife_kills": knife_kills}
	return out


func _on_match_ended(info: Dictionary) -> void:
	if not result.is_empty() or _me() == null:
		return
	var mine := summary_for_me(info)
	result = Career.record_match(mine)
	Online.add_match(mine, int(result.xp))
	recorded.emit(result)
