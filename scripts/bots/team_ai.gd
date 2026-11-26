class_name TeamAI
extends RefCounted
## Coordinates one team's bots each round: site executes and plants on attack,
## site holds, rotations and retakes/defuses on defense.

var manager: Node
var team := 0
var rng := RandomNumberGenerator.new()

var target_site := "A"
var exec_time := 20.0         # seconds into the round when attackers hit the site
var _executing := false
var _rotated_to := ""
var _spotted_site := ""


func _init(m: Node, t: int) -> void:
	manager = m
	team = t
	rng.randomize()


func on_round_start() -> void:
	target_site = "A" if rng.randf() < 0.5 else "B"
	exec_time = rng.randf_range(12.0, 30.0)
	_executing = false
	_rotated_to = ""
	_spotted_site = ""


func on_enemy_spotted(pos: Vector3) -> void:
	var area := FoundryMap.area_at(pos)
	if area in ["site_a", "a_main", "a_link", "lobby_w"]:
		_spotted_site = "A"
	elif area in ["site_b", "b_main", "b_link", "lobby_e"]:
		_spotted_site = "B"


func bots() -> Array:
	var out := []
	for c in manager.team_bodies(team):
		if c is BotCombatant and c.controller == "ai" and c.health.alive:
			out.append(c)
	return out


## Called ~3 times per second by MatchManager during combat.
func think(elapsed: float, time_left: float) -> void:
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

	# Dropped spike: nearest bot picks it up.
	if spike.state == Spike.State.DROPPED:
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

	var stage := map.wp(FoundryMap.STAGING[target_site])
	var site_pt := map.wp(FoundryMap.SITE_WAYPOINT[target_site])
	var plant_pt := map.wp(FoundryMap.PLANT_WAYPOINT[target_site])
	var idx := 0
	for b in my_bots:
		if b.order.get("type") == "pickup" and spike.state == Spike.State.DROPPED:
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
			# One lurker goes through mid toward the site link; the rest stage in main.
			var lurk := idx == 1 and my_bots.size() >= 4
			var tag := "lurk" if lurk else "stage"
			if b.order.get("tag") != tag:
				var p := map.wp("a_link_e" if target_site == "A" else "b_link_w") if lurk else stage
				b.set_order({"type": "hold", "tag": tag, "pos": _jitter(p, 1.5), "look": site_pt})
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
			if tag == "hold_" + other and not kept_other:
				kept_other = true
				continue
			var holds: Array = FoundryMap.DEFENSE_HOLDS[_spotted_site]
			var h: Array = holds[rng.randi() % holds.size()]
			b.set_order({"type": "hold", "tag": "rot_" + _spotted_site, "pos": _jitter(map.wp(h[0]), 1.5),
				"look": Vector3(h[1], 0, h[2])})
		return
	if _rotated_to != "":
		return

	# Default setup: 2 A, 1 mid, 2 B.
	var plan := ["A", "B", "mid", "A", "B"]
	var counters := {"A": 0, "B": 0, "mid": 0}
	for i in my_bots.size():
		var b: BotCombatant = my_bots[i]
		var where: String = plan[i % plan.size()]
		var holds: Array = FoundryMap.DEFENSE_HOLDS[where]
		var h: Array = holds[counters[where] % holds.size()]
		counters[where] += 1
		if b.order.get("tag") != "hold_" + where:
			b.set_order({"type": "hold", "tag": "hold_" + where, "pos": _jitter(map.wp(h[0]), 0.8),
				"look": Vector3(h[1], 0, h[2])})
