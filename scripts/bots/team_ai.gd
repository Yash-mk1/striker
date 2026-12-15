class_name TeamAI
extends RefCounted
## Coordinates one team's bots each round: site executes and plants on attack,
## site holds, rotations and retakes/defuses on defense.

const BOT_SPIKE_WAIT := 6.0   # s of combat before a bot fetches the Core still lying in spawn

var manager: Node
var team := 0
var rng := RandomNumberGenerator.new()

var target_site := "A"
var exec_time := 20.0         # seconds into the round when attackers hit the site
var _executing := false
var _rotated_to := ""
var _spotted_site := ""
var strategy := "default"     # attack plan this round: default | fast | split | fake
var _fake_site := ""
var _setup: Array = []        # defense: zone per bot this round
var _hold_pick: Array = []    # defense: which hold spot each bot uses
var _shift_t := 20.0          # defense: time until a bot changes position
var _marker_until := {}       # bot id -> seconds (ticks) until it stops holding the human marker

## Defense setups picked at random each round (zone per bot).
const DEFENSE_SETUPS := [
	["A", "B", "mid", "A", "B"],
	["A", "A", "B", "B", "mid"],
	["A", "A", "A", "B", "mid"],
	["B", "B", "B", "A", "mid"],
	["A", "B", "mid", "mid", "B"],
	["A", "B", "A", "B", "B"],
]


func _init(m: Node, t: int) -> void:
	manager = m
	team = t
	rng.randomize()


func on_round_start() -> void:
	target_site = "A" if rng.randf() < 0.5 else "B"
	# A different plan each round so bots don't repeat the same thing.
	var r := rng.randf()
	if r < 0.4:
		strategy = "default"
		exec_time = rng.randf_range(14.0, 32.0)
	elif r < 0.6:
		strategy = "fast"
		exec_time = rng.randf_range(3.0, 8.0)
	elif r < 0.82:
		strategy = "split"
		exec_time = rng.randf_range(16.0, 28.0)
	else:
		strategy = "fake"
		exec_time = rng.randf_range(18.0, 30.0)
	_fake_site = "B" if target_site == "A" else "A"
	_setup = DEFENSE_SETUPS[rng.randi() % DEFENSE_SETUPS.size()].duplicate()
	_hold_pick = []
	for i in 5:
		_hold_pick.append(rng.randi() % 3)
	_shift_t = rng.randf_range(15.0, 25.0)
	_executing = false
	_rotated_to = ""
	_spotted_site = ""
	_marker_until.clear()


func on_enemy_spotted(pos: Vector3) -> void:
	var area := FoundryMap.area_at(pos)
	if area in ["site_a", "a_main", "a_link", "a_link2", "a_link3", "lobby_w"]:
		_spotted_site = "A"
	elif area in ["site_b", "b_main", "b_link", "b_link2", "b_link3", "lobby_e"]:
		_spotted_site = "B"


func bots() -> Array:
	var out := []
	var now := Time.get_ticks_msec() / 1000.0
	for c in manager.team_bodies(team):
		if c is BotCombatant and c.controller == "ai" and c.health.alive:
			if float(_marker_until.get(c.stats.id, 0.0)) > now and c.order.get("tag") == "marker":
				continue   # answering a teammate's marker: the plan leaves this bot alone for a while
			out.append(c)
	return out


## A teammate dropped a marker: the two closest bots (not the Core carrier) go and hold that spot for a while.
## Returns their names for the on-screen acknowledgement.
func on_marker(pos: Vector3, by: String) -> Array:
	var cand: Array = []
	for b in bots():
		if not b.stats.has_spike and b.stats.display_name != by:
			cand.append(b)
	cand.sort_custom(func(a, b): return a.global_position.distance_squared_to(pos) < b.global_position.distance_squared_to(pos))
	var names: Array = []
	var until := Time.get_ticks_msec() / 1000.0 + 25.0
	for b in cand.slice(0, 2):
		b.set_order({"type": "hold", "tag": "marker", "pos": _jitter(pos, 1.8), "look": pos})
		_marker_until[b.stats.id] = until
		names.append(b.stats.display_name)
	return names


## The marker was removed: those bots go back to the team plan.
func clear_marker() -> void:
	_marker_until.clear()


## Called ~3 times per second by MatchManager during combat.
func think(elapsed: float, time_left: float) -> void:
	if not _marker_until.is_empty() and manager.spike.state == Spike.State.PLANTED:
		_marker_until.clear()   # the Core is down: everyone is back on the plan
	var side: int = manager.side_of_team(team)
	if side == MatchRules.Side.ATTACK:
		_think_attack(elapsed, time_left)
	else:
		_think_defend()


func _jitter(p: Vector3, r := 1.2) -> Vector3:
	return p + Vector3(rng.randf_range(-r, r), 0, rng.randf_range(-r, r))


func _think_attack(elapsed: float, time_left: float) -> void:
	var map: FoundryMap = manager.map
	var spike: Spike = manager.spike
	var my_bots := bots()
	if my_bots.is_empty():
		return

	# Post-plant: hold around the planted site.
	if spike.state == Spike.State.PLANTED:
		var holds: Array = FoundryMap.POST_PLANT_HOLDS[spike.site]
		var i := 0
		for b in my_bots:
			var h: Array = holds[i % holds.size()]
			if b.order.get("type") != "hold" or b.order.get("tag") != "post":
				b.set_order({"type": "hold", "tag": "post", "pos": _jitter(map.wp(h[0]), 1.0),
					"look": spike.global_position})
			i += 1
		return

	# Dropped spike: nearest bot picks it up. The one waiting in spawn at the start of a round is left
	# for the players for the first few seconds of combat.
	if spike.state == Spike.State.DROPPED and not (manager.spike_on_start_spot and elapsed < BOT_SPIKE_WAIT):
		var nearest: BotCombatant = null
		var nd := INF
		for b in my_bots:
			var d: float = b.global_position.distance_to(spike.global_position)
			if d < nd:
				nd = d
				nearest = b
		if nearest and nearest.order.get("type") != "pickup":
			nearest.set_order({"type": "pickup", "pos": spike.global_position})

	if not _executing and (elapsed >= exec_time or time_left < 35.0):
		_executing = true

	var stage_site := _fake_site if strategy == "fake" and not _executing else target_site
	var stage := map.wp(FoundryMap.STAGING[stage_site])
	var site_pt := map.wp(FoundryMap.SITE_WAYPOINT[target_site])
	var plant_pt := map.wp(FoundryMap.PLANT_WAYPOINT[target_site])
	var idx := 0
	for b in my_bots:
		if b.order.get("type") == "pickup" and spike.state == Spike.State.DROPPED and not (manager.spike_on_start_spot and elapsed < BOT_SPIKE_WAIT):
			continue
		var carrier: bool = b.stats.has_spike
		if _executing:
			if carrier:
				if b.order.get("type") != "plant":
					b.set_order({"type": "plant", "pos": plant_pt, "look": site_pt})
			elif b.order.get("tag") != "exec":
				var spots: Array = FoundryMap.POST_PLANT_HOLDS[target_site]
				var h: Array = spots[idx % spots.size()]
				var goal := site_pt if idx % 2 == 0 else map.wp(h[0])
				b.set_order({"type": "hold", "tag": "exec", "pos": _jitter(goal, 2.0), "look": plant_pt})
		else:
			# Lurkers go through mid toward the site link; the rest stage in main.
			# Split plans send about half the team through mid; a fake stages at the other site.
			var lurk := (idx == 1 and my_bots.size() >= 4) or (strategy == "split" and idx % 2 == 1)
			if strategy == "fake":
				lurk = false
			var tag := ("lurk" if lurk else "stage") + "_" + stage_site
			if b.order.get("tag") != tag:
				var p := map.wp("a_link_e" if target_site == "A" else "b_link_w") if lurk else stage
				b.set_order({"type": "hold", "tag": tag, "pos": _jitter(p, 2.0),
					"look": map.wp(FoundryMap.SITE_WAYPOINT[stage_site])})
		idx += 1


func _think_defend() -> void:
	var map: FoundryMap = manager.map
	var spike: Spike = manager.spike
	var my_bots := bots()
	if my_bots.is_empty():
		return

	if spike.state == Spike.State.PLANTED:
		# Retake: everyone converges; the closest bot defuses when it sees no enemy.
		var closest: BotCombatant = null
		var cd := INF
		for b in my_bots:
			var d: float = b.global_position.distance_to(spike.global_position)
			if d < cd:
				cd = d
				closest = b
		for b in my_bots:
			if b == closest:
				if b.order.get("type") != "defuse":
					b.set_order({"type": "defuse", "pos": spike.global_position + Vector3(0.7, 0, 0.7),
						"look": spike.global_position})
			elif b.order.get("tag") != "retake":
				b.set_order({"type": "hold", "tag": "retake",
					"pos": _jitter(map.wp(FoundryMap.SITE_WAYPOINT[spike.site]), 3.0),
					"look": spike.global_position})
		return

	# Rotate toward a site where enemies were spotted (keep one player on the other site).
	if _spotted_site != "" and _rotated_to != _spotted_site:
		_rotated_to = _spotted_site
		var other := "B" if _spotted_site == "A" else "A"
		var kept_other := false
		for b in my_bots:
			var tag: String = b.order.get("tag", "")
			if tag.begins_with("hold_" + other + "_") and not kept_other:
				kept_other = true
				continue
			var holds: Array = FoundryMap.DEFENSE_HOLDS[_spotted_site]
			var h: Array = holds[rng.randi() % holds.size()]
			b.set_order({"type": "hold", "tag": "rot_" + _spotted_site, "pos": _jitter(map.wp(h[0]), 1.5),
				"look": Vector3(h[1], 0, h[2])})
		return
	if _rotated_to != "":
		return

	# This round's setup (random each round); spots spread out within a zone.
	var plan: Array = _setup if not _setup.is_empty() else ["A", "B", "mid", "A", "B"]
	var counters := {"A": 0, "B": 0, "mid": 0}
	_shift_t -= 1.0 / 3.0
	var shift_one := _shift_t <= 0.0 and my_bots.size() > 0
	if shift_one:
		_shift_t = rng.randf_range(12.0, 22.0)
		var k := rng.randi() % _hold_pick.size()
		_hold_pick[k] = (int(_hold_pick[k]) + 1 + rng.randi() % 2) % 3
	for i in my_bots.size():
		var b: BotCombatant = my_bots[i]
		var where: String = plan[i % plan.size()]
		var holds: Array = FoundryMap.DEFENSE_HOLDS[where]
		var pick: int = (int(_hold_pick[i % _hold_pick.size()]) if not _hold_pick.is_empty() else 0) + counters[where]
		var h: Array = holds[pick % holds.size()]
		counters[where] += 1
		var tag := "hold_%s_%s" % [where, h[0]]
		if b.order.get("tag") != tag:
			b.set_order({"type": "hold", "tag": tag, "pos": _jitter(map.wp(h[0]), 1.2),
				"look": Vector3(h[1], 0, h[2])})
