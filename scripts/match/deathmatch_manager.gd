class_name DeathmatchManager
extends MatchManager
## Free-for-all Deathmatch on the same map, bots and network code as the round modes:
## everybody is their own team, dies and respawns a few seconds later at a spot far from
## the others with a random gun. No spike, buying, barriers or abilities. The match ends at the
## kill target or when time runs out; the player with the most kills wins.

const PRIMARIES := ["wasp", "wasp", "kestrel", "kestrel", "kestrel", "raptor", "raptor", "raptor", "longbow"]
const SPAWN_TRIES := 6

var respawn_at: Dictionary = {}     # combatant id -> seconds until respawn (host / offline)
var dead_clock := 0.0               # how long the local player has been dead
var _hunt_t := 0.0
var _hunt_goal_age: Dictionary = {}
var _killer_id := -1
var _spawn_spots: Array = []


## Everybody gets their own team id (= roster index). Humans first, bots fill up to `total`.
static func build_roster_ffa(humans: Array, total: int, rng_: RandomNumberGenerator) -> Array:
	var names := BOT_NAMES.duplicate()
	for i in range(names.size() - 1, 0, -1):
		var j := rng_.randi_range(0, i)
		var tmp: String = names[i]
		names[i] = names[j]
		names[j] = tmp
	var roster := []
	for h in humans:
		var ag := str(h.get("agent", ""))
		if ag == "" or not GameData.agents.has(ag):
			ag = GameData.agent_order[rng_.randi() % GameData.agent_order.size()]
		roster.append({"name": h.name, "peer": int(h.peer), "is_bot": false, "agent": ag})
	var n := 0
	while roster.size() < maxi(total, humans.size()):
		roster.append({"name": names[n % names.size()], "peer": 0, "is_bot": true,
			"agent": GameData.agent_order[rng_.randi() % GameData.agent_order.size()]})
		n += 1
	for i in roster.size():
		roster[i]["id"] = i
		roster[i]["team"] = i
	return roster


func is_ffa() -> bool:
	return true


func bots_use_abilities() -> bool:
	return false


func respawn_in() -> float:
	if human_stats == null or human_stats.alive:
		return 0.0
	var total := float(mode.get("respawn_time", 3.0))
	if net_mode == "client":
		return maxf(total - dead_clock, 0.0)
	return maxf(float(respawn_at.get(human_stats.id, 0.0)), 0.0)


func setup(cfg: Dictionary) -> void:
	var c := cfg.duplicate()
	if (c.get("roster", []) as Array).is_empty():
		var humans := []
		if c.get("human", true):
			humans.append({"name": c.get("human_name", "You"), "peer": int(c.get("my_peer", 1)), "agent": c.get("agent", "")})
		var r := RandomNumberGenerator.new()
		r.randomize()
		c["roster"] = build_roster_ffa(humans, int(GameData.mode(str(c.get("mode", "deathmatch"))).get("players", 8)), r)
	super.setup(c)


func enemies_of(team: int) -> Array:
	var out := []
	for s in stats:
		if s.team != team:
			out.append(bodies[s.id])
	return out


func report_spotted(_team: int, enemy: Node3D) -> void:
	if "stats" in enemy and enemy.stats:
		spotted_until[enemy.stats.id] = Time.get_ticks_msec() + 1500


func side_of_team(_team: int) -> int:
	return MatchRules.Side.ATTACK


# --- Spawning ------------------------------------------------------------------------------

func _spots() -> Array:
	if _spawn_spots.is_empty():
		for side in FoundryMap.SPAWNS:
			for p in FoundryMap.SPAWNS[side]:
				_spawn_spots.append(Vector3(p[0], 0.05, p[1]))
		for k in FoundryMap.WAYPOINTS:
			if k.contains("plant"):
				continue
			var p: Array = FoundryMap.WAYPOINTS[k]
			_spawn_spots.append(Vector3(p[0], 0.05, p[1]))
	return _spawn_spots


## The candidate (out of a few random ones) that is farthest from every living opponent.
func pick_spawn(s: CombatantStats) -> Transform3D:
	var spots := _spots()
	var best := Vector3.ZERO
	var best_d := -1.0
	for i in SPAWN_TRIES:
		var cand: Vector3 = spots[rng.randi() % spots.size()]
		var d := INF
		for o in stats:
			if o == s or not o.alive:
				continue
			d = minf(d, cand.distance_to(bodies[o.id].global_position))
		if d > best_d:
			best_d = d
			best = cand
	var to_centre := Vector3(-best.x, 0, -best.z)
	if to_centre.length() < 0.5:
		to_centre = Vector3(0, 0, -1)
	return Transform3D(Basis.looking_at(to_centre.normalized(), Vector3.UP), best)


func _random_loadout(s: CombatantStats) -> void:
	s.primary = PRIMARIES[rng.randi() % PRIMARIES.size()]
	s.sidearm = "sidekick"
	s.armor = 0


func start_round() -> void:
	round_no = 1
	_clear_pickups()
	world.clear_all()
	spectating = null
	human_killer = {}
	respawn_at.clear()
	_hunt_goal_age.clear()
	map.set_barriers(false)
	for s in stats:
		s.kit.locked = true
		s.reset_round()
		_random_loadout(s)
	for s in stats:
		var xform := pick_spawn(s)
		bodies[s.id].match_spawn(xform, s.primary, s.sidearm, s.armor)
		s.alive = true
	if human:
		human.camera.current = true
	_set_phase(Phase.COMBAT, float(mode.get("time_limit", 360.0)))
	if net_mode == "host":
		Net.send_round_start(round_no, _spawn_list())
	round_started.emit(round_no)
	announce.emit("DEATHMATCH  —  FIRST TO %d KILLS" % int(mode.get("kill_target", 30)), Color(1, 1, 1))
	Sfx.play("round_start", -2.0)


func _respawn(s: CombatantStats) -> void:
	respawn_at.erase(s.id)
	s.reset_round()
	_random_loadout(s)
	var xform := pick_spawn(s)
	var body: Node3D = bodies[s.id]
	body.match_spawn(xform, s.primary, s.sidearm, s.armor)
	s.alive = true
	_hunt_goal_age.erase(s.id)
	if net_mode == "host" and not s.is_bot and s.peer != my_peer:
		Net.send_revive(s.peer, xform, s.primary, s.sidearm)


func apply_round_start(rn: int, spawns: Array) -> void:
	round_no = rn
	world.clear_all()
	spectating = null
	for e in spawns:
		var s: CombatantStats = stats[int(e[0])]
		s.reset_round()
		s.kit.locked = true
		s.primary = e[3]
		s.sidearm = e[4]
		s.armor = int(e[5])
		var xform := Transform3D(Basis(Vector3.UP, float(e[2])), e[1])
		bodies[s.id].match_spawn(xform, s.primary, s.sidearm, s.armor)
	if human:
		human.camera.current = true
	map.set_barriers(false)
	_set_phase(Phase.COMBAT, float(mode.get("time_limit", 360.0)))
	round_started.emit(rn)


# --- Rules ---------------------------------------------------------------------------------

func _on_body_died(info: Dictionary, victim: CombatantStats) -> void:
	super._on_body_died(info, victim)
	respawn_at[victim.id] = float(mode.get("respawn_time", 3.0))
	var atk_node: Variant = info.get("attacker_node", null)
	if victim == human_stats and atk_node is Node and is_instance_valid(atk_node) and "stats" in atk_node and atk_node.stats:
		_killer_id = atk_node.stats.id


## The leader: most kills, then score, then fewest deaths.
func ranking() -> Array:
	var rows := stats.duplicate()
	rows.sort_custom(func(a, b):
		if a.kills != b.kills:
			return a.kills > b.kills
		if a.score != b.score:
			return a.score > b.score
		return a.deaths < b.deaths)
	return rows


func _pick_mvps() -> Dictionary:
	var top: CombatantStats = ranking()[0]
	return {"mvp": {"name": top.display_name, "team": top.team, "agent": top.agent_id, "kills": top.kills,
		"deaths": top.deaths, "assists": top.assists, "score": top.score, "is_bot": top.is_bot,
		"is_you": human_stats != null and top == human_stats}}


func _end_match() -> void:
	var top: CombatantStats = ranking()[0]
	winner_team = top.team
	_match_over = true
	_set_phase(Phase.MATCH_END, 0.0)
	match_ended.emit(_match_summary())


func _physics_process(dt: float) -> void:
	if net_mode == "client":
		_client_tick(dt)
		return
	if phase == Phase.COMBAT:
		elapsed += dt
		time_left -= dt
		_tick_weapon_pickups()
		for id in respawn_at.keys():
			respawn_at[id] -= dt
			if respawn_at[id] <= 0.0:
				_respawn(stats[int(id)])
		_hunt_t -= dt
		if _hunt_t <= 0.0:
			_hunt_t = 0.4
			_tick_hunt(0.4)
		var target := int(mode.get("kill_target", 30))
		if time_left <= 0.0 or ranking()[0].kills >= target:
			_end_match()
	_update_spectator(dt)
	_sync_remote_hp(dt)
	guard.record(dt)


func _client_tick(dt: float) -> void:
	if phase == Phase.COMBAT:
		time_left -= dt
	_update_spectator(dt)


## Bots in a free-for-all have no plan: they walk toward an opponent or a random spot and
## fight whatever they see on the way.
func _tick_hunt(dt: float) -> void:
	for s in stats:
		if not s.is_bot or not s.alive:
			continue
		var b: Node3D = bodies[s.id]
		if not (b is BotCombatant) or b.controller != "ai" or b.target != null:
			continue
		var age: float = float(_hunt_goal_age.get(s.id, 99.0)) + dt
		_hunt_goal_age[s.id] = age
		if age < 7.0 and str(b.order.get("type", "idle")) == "move" and not b.at_goal(1.8):
			continue
		var goal := Vector3.INF
		if rng.randf() < 0.6:
			var foes := enemies_of(s.team).filter(func(e): return e.health.alive)
			if not foes.is_empty():
				var foe: Node3D = foes[rng.randi() % foes.size()]
				goal = foe.global_position
		if goal == Vector3.INF:
			var spots := _spots()
			goal = spots[rng.randi() % spots.size()]
		_hunt_goal_age[s.id] = 0.0
		b.set_order({"type": "move", "pos": goal, "tag": "hunt"})


func _update_spectator(dt: float) -> void:
	if human == null:
		return
	if human_stats.alive:
		dead_clock = 0.0
		if spec_cam.current:
			human.camera.current = true
		spectating = null
		return
	dead_clock += dt
	_spec_delay -= dt
	if _spec_delay > 0.0 or phase != Phase.COMBAT:
		return
	var pool := []
	for s in stats:
		if s.alive and s != human_stats:
			pool.append(bodies[s.id])
	if pool.is_empty():
		return
	if spectating == null or not is_instance_valid(spectating) or not spectating.health.alive:
		spectating = pool[0]
		if _killer_id >= 0 and stats[_killer_id].alive:
			spectating = bodies[_killer_id]
	if PlayerInput.consume_cycle():
		spectating = pool[(pool.find(spectating) + 1) % pool.size()]
	spec_cam.current = true
	var eye: Vector3 = spectating.call("eye_position")
	var fwd: Vector3 = spectating.global_transform.basis.z
	spec_cam.global_position = eye - fwd * 2.2 + Vector3(0, 0.5, 0)
	spec_cam.look_at(eye + fwd * 6.0, Vector3.UP)
