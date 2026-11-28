class_name Roster
extends RefCounted
## Who plays in a match: humans on their chosen team, bots filling the rest with sensible agents.
## Every peer builds the match from the same list, so ids match everywhere.

const BOT_NAMES := ["Nova", "Rook", "Vesper", "Kite", "Juno", "Bolt", "Sable", "Echo", "Drift", "Quill",
	"Ember", "Talon", "Mira", "Onyx", "Pike", "Wren", "Atlas", "Cinder", "Lumen", "Torque"]


## Full team list: humans first on their chosen team, the rest filled with bots.
## Every peer builds the match from this same list, so ids match everywhere.
static func build_roster(humans: Array, team_size: int, rng_: RandomNumberGenerator) -> Array:
	var names := BOT_NAMES.duplicate()
	for i in range(names.size() - 1, 0, -1):
		var j := rng_.randi_range(0, i)
		var tmp: String = names[i]
		names[i] = names[j]
		names[j] = tmp
	var roster := []
	var name_i := 0
	for t in 2:
		var team_humans := humans.filter(func(h): return int(h.team) == t)
		var taken := []
		for h in team_humans:
			var hag := str(h.get("agent", ""))
			if hag != "" and GameData.agents.has(hag):
				taken.append(hag)
		# Players who chose "random" and the bots fill whatever roles the team is missing.
		for i in team_size:
			if i < team_humans.size():
				var ag := str(team_humans[i].get("agent", ""))
				if ag == "" or not GameData.agents.has(ag):
					ag = pick_for_composition(taken, rng_)
					taken.append(ag)
				roster.append({"name": team_humans[i].name, "team": t, "peer": int(team_humans[i].peer), "is_bot": false, "agent": ag})
			else:
				var ag2 := pick_for_composition(taken, rng_)
				taken.append(ag2)
				roster.append({"name": names[name_i % names.size()], "team": t, "peer": 0, "is_bot": true, "agent": ag2})
				name_i += 1
	for i in roster.size():
		roster[i]["id"] = i
	return roster


## Unique agents per team while possible; repeats only once every agent is taken.
static var agent_pool: Array = []   # optional: limit bot agent picks (tests, custom rooms)


## Bots think about team composition: they take the role the team has fewest of
## (e.g. two duelists + a controller -> the bots take a sentinel and an initiator).
## Ties go to the classic order controller > initiator > sentinel > duelist, so a lone
## player always gets a smoker, info and an anchor around them.
const ROLE_PRIORITY := ["Control", "Recon", "Anchor", "Assault"]


static func role_counts(team_agents: Array) -> Dictionary:
	var counts := {}
	for r in ROLE_PRIORITY:
		counts[r] = 0
	for a in team_agents:
		var r := str(GameData.agent(str(a)).get("role", ""))
		if counts.has(r):
			counts[r] += 1
	return counts


static func pick_for_composition(taken: Array, rng_: RandomNumberGenerator) -> String:
	var pool: Array = agent_pool if not agent_pool.is_empty() else GameData.agent_order
	var counts := role_counts(taken)
	var roles := ROLE_PRIORITY.duplicate()
	roles.sort_custom(func(a, b):
		if counts[a] != counts[b]:
			return counts[a] < counts[b]
		return ROLE_PRIORITY.find(a) < ROLE_PRIORITY.find(b))
	for r in roles:
		var free := pool.filter(func(a): return not taken.has(a) and str(GameData.agent(str(a)).get("role", "")) == r)
		if not free.is_empty():
			return free[rng_.randi() % free.size()]
	return _pick_agent(taken, rng_)


static func _pick_agent(taken: Array, rng_: RandomNumberGenerator) -> String:
	var pool: Array = agent_pool if not agent_pool.is_empty() else GameData.agent_order
	var free := pool.filter(func(a): return not taken.has(a))
	if free.is_empty():
		free = pool.duplicate()
	return free[rng_.randi() % free.size()]
