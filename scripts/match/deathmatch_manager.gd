class_name DeathmatchManager
extends MatchManager
## Free-for-all Deathmatch on the same map, bots and network code as the round modes, played the
## Valorant way:
##  - everybody is their own team and respawns a few seconds after dying, at a random spot that is
##    tucked away (a corridor or room corner, never the open middle) and out of every enemy's sight;
##  - each life starts with 50 shield and a random gun, and the shop is open (every gun free) until
##    you fire your first shot;
##  - nobody drops a gun: a kill leaves a green orb that heals whoever walks over it to 100 health
##    and refills the ammo of every gun they carry
##    and 50 shield. No spike, barriers or abilities. The match ends at the kill target or when time
##    runs out; the player with the most kills wins.

const PRIMARIES := ["wasp", "wasp", "hornet", "boar", "falcon", "kestrel", "kestrel", "kestrel", "raptor", "raptor", "raptor", "rhino", "heron", "longbow"]
const SPAWN_TRIES := 12
const SPAWN_ARMOR := 50
const HEAL_ORB := "heal_orb"        # pickup id of the orb a kill leaves behind
const ORB_LIFE := 20.0              # s before an orb nobody took fades away
const ORB_RANGE := 1.5              # m to walk over it
const MIN_ENEMY_DIST := 10.0        # m: never spawn closer than this to someone alive
const COVER_RAYS := 16
const COVER_REACH := 7.0            # m: walls closer than this count as cover
const COVER_NEED := 9               # of COVER_RAYS blocked: the spot is enclosed (a room, a corridor)

var shop_open: Dictionary = {}      # combatant id -> true until their first shot of this life
var chosen: Dictionary = {}         # combatant id -> [primary, sidearm] last picked in the shop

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
		var spots := covered_spots()
		if spots.size() < 8:
			# The map's collision isn't in the physics world yet (first frame): plain waypoints for now,
			# the covered list is worked out on the next spawn.
			return _plain_spots()
		_spawn_spots = spots
	return _spawn_spots


func _plain_spots() -> Array:
	var plain := []
	for k in FoundryMap.WAYPOINTS:
		if not k.contains("plant"):
			var w: Array = FoundryMap.WAYPOINTS[k]
			var p := Vector3(w[0], 0.05, w[1])
			plain.append([p, Vector3(-p.x, 0, -p.z).normalized() if Vector2(p.x, p.z).length() > 0.5 else Vector3.FORWARD])
	return plain


## Candidate spawn spots: the map's waypoints and points around them, kept only where the floor is
## open, the spot is reachable, and walls close it in on most sides. Each entry: [position, facing].
func covered_spots() -> Array:
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state if map and map.is_inside_tree() else null
	# The round modes' spawn barriers are never there in Deathmatch: they don't count as cover.
	_exclude.clear()
	for b in map.barrier_bodies:
		if is_instance_valid(b) and b is CollisionObject3D:
			_exclude.append((b as CollisionObject3D).get_rid())
	var seeds: Array = []
	for k in FoundryMap.WAYPOINTS:
		if not k.contains("plant"):
			var w: Array = FoundryMap.WAYPOINTS[k]
			seeds.append(Vector3(w[0], 0.05, w[1]))
	for side in FoundryMap.SPAWNS:
		for w in FoundryMap.SPAWNS[side]:
			seeds.append(Vector3(w[0], 0.05, w[1]))
	if space == null:
		return []
	var out := []
	var loose := []
	for sd in seeds:
		for ring in [0.0, 3.0, 5.5]:
			var n := 1 if ring == 0.0 else 8
			for i in n:
				var p: Vector3 = sd + Vector3.FORWARD.rotated(Vector3.UP, TAU * i / n) * ring
				if not _floor_free(space, p) or (ring > 0.0 and not _clear(space, sd, p)):
					continue
				var c := _cover(space, p)
				var entry := [p, c.open]
				if c.blocked >= COVER_NEED:
					out.append(entry)
				elif c.blocked >= COVER_NEED - 3:
					loose.append(entry)
	if out.size() < 16:
		out.append_array(loose)   # a map with few corners: take the next best
	return out


var _exclude: Array[RID] = []


func _ray(from: Vector3, to: Vector3) -> PhysicsRayQueryParameters3D:
	var q := PhysicsRayQueryParameters3D.create(from, to, Ballistics.MASK_WORLD)
	q.exclude = _exclude
	return q


## The floor here is at ground level (not a roof or a box top) and a body fits.
func _floor_free(space: PhysicsDirectSpaceState3D, p: Vector3) -> bool:
	var hit := space.intersect_ray(_ray(Vector3(p.x, 3.0, p.z), Vector3(p.x, -1.0, p.z)))
	if hit.is_empty() or hit.position.y > 0.3:
		return false
	var shape := SphereShape3D.new()
	shape.radius = 0.5
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.collision_mask = Ballistics.MASK_WORLD
	q.exclude = _exclude
	for h in [0.7, 1.4]:
		q.transform = Transform3D(Basis.IDENTITY, Vector3(p.x, h, p.z))
		if not space.intersect_shape(q, 1).is_empty():
			return false
	return true


func _clear(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> bool:
	return space.intersect_ray(_ray(Vector3(a.x, 1.0, a.z), Vector3(b.x, 1.0, b.z))).is_empty()


## How closed in a spot is: rays all round at chest height; `open` is the longest free direction
## (where you face when you spawn, so you never stare at a wall).
func _cover(space: PhysicsDirectSpaceState3D, p: Vector3) -> Dictionary:
	var blocked := 0
	var open := Vector3.FORWARD
	var longest := -1.0
	for i in COVER_RAYS:
		var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / COVER_RAYS)
		var from := Vector3(p.x, 1.2, p.z)
		var hit := space.intersect_ray(_ray(from, from + d * 30.0))
		var dist := 30.0 if hit.is_empty() else from.distance_to(hit.position)
		if dist < COVER_REACH:
			blocked += 1
		if dist > longest:
			longest = dist
			open = d
	return {"blocked": blocked, "open": open}


## A random covered spot that no living opponent can see and none is near. If every try is seen or
## crowded, the one farthest from them.
func pick_spawn(s: CombatantStats) -> Transform3D:
	var spots := _spots()
	var space: PhysicsDirectSpaceState3D = map.get_world_3d().direct_space_state if map and map.is_inside_tree() else null
	var fallback: Array = []
	var fallback_d := -1.0
	var chosen: Array = []
	for i in SPAWN_TRIES:
		var cand: Array = spots[rng.randi() % spots.size()]
		var pos: Vector3 = cand[0]
		var d := INF
		var seen := false
		for o in stats:
			if o == s or not o.alive:
				continue
			var ob: Node3D = bodies[o.id]
			d = minf(d, pos.distance_to(ob.global_position))
			if space and not seen and pos.distance_to(ob.global_position) < 45.0:
				var eye := ob.global_position + Vector3(0, 1.5, 0)
				seen = space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, pos + Vector3(0, 1.5, 0),
					Ballistics.MASK_WORLD)).is_empty()
		if not seen and d >= MIN_ENEMY_DIST:
			chosen = cand
			break
		if d > fallback_d:
			fallback_d = d
			fallback = cand
	if chosen.is_empty():
		chosen = fallback
	var at: Vector3 = chosen[0]
	var face: Vector3 = chosen[1]
	return Transform3D(Basis.looking_at(face, Vector3.UP), at)


## Bots get a random gun each life; a player keeps the guns they last picked in the shop.
func _random_loadout(s: CombatantStats) -> void:
	s.primary = PRIMARIES[rng.randi() % PRIMARIES.size()]
	s.sidearm = "sidekick"
	if chosen.has(s.id):
		s.primary = str(chosen[s.id][0]) if str(chosen[s.id][0]) != "" else s.primary
		s.sidearm = str(chosen[s.id][1])
	s.armor = SPAWN_ARMOR
	s.credits = FREE_CREDITS      # the shop is free in Deathmatch
	s.buy_refunds.clear()
	shop_open[s.id] = true


const FREE_CREDITS := 99999


func start_round() -> void:
	round_no = 1
	_clear_pickups()
	world.clear_all()
	spectating = null
	human_killer = {}
	respawn_at.clear()
	_spots()     # work out the covered spawn spots while the barriers can still be told apart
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
		shop_open[s.id] = true
		s.credits = FREE_CREDITS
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


# --- Shop (free, until your first shot) ----------------------------------------------------

func human_can_buy() -> bool:
	return human != null and human_stats.alive and phase == Phase.COMBAT and bool(shop_open.get(human_stats.id, false))


func human_buy(kind: String, item_id: String) -> bool:
	if kind != "weapon" or not super.human_buy(kind, item_id):
		return false
	chosen[human_stats.id] = [human_stats.primary, human_stats.sidearm]
	return true


func remote_buy(peer: int, kind: String, item_id: String, sell: bool) -> void:
	var s := stats_for_peer(peer)
	if s == null or not s.alive or kind != "weapon" or not bool(shop_open.get(s.id, false)) \
			or not guard.rate_ok(peer, "buy", 60):
		return
	var ok := BuyLogic.sell(s, kind, item_id) if sell else BuyLogic.buy(s, kind, item_id)
	var body: BotCombatant = bodies[s.id]
	if ok:
		body.set_loadout(s.primary, s.sidearm, int(body.health.armor))
		chosen[s.id] = [s.primary, s.sidearm]
	Net.send_loadout(peer, _loadout_msg(s, body, "buy"))


func remote_fire(peer: int, weapon_id: String, origin: Vector3, dir: Vector3) -> Dictionary:
	var s := stats_for_peer(peer)
	if s != null:
		shop_open[s.id] = false
	return super.remote_fire(peer, weapon_id, origin, dir)


var _human_was_alive := true


## The local player's first shot of a life closes their shop; a new life opens it again.
func _track_shop() -> void:
	if human == null:
		return
	var id := human_stats.id
	if human_stats.alive and not _human_was_alive:
		shop_open[id] = true
	_human_was_alive = human_stats.alive
	if human_stats.alive and bool(shop_open.get(id, false)) and PlayerInput.fire_held:
		shop_open[id] = false


# --- Heal orbs (no gun drops in Deathmatch) --------------------------------------------------

func _spawn_pickup(weapon_id: String, pos: Vector3) -> void:
	if weapon_id != HEAL_ORB:
		return     # nobody drops their gun
	var holder := orb_node()
	add_child(holder)
	holder.global_position = Vector3(pos.x, 0.0, pos.z)
	_pickups.append({"node": holder, "id": HEAL_ORB, "until": elapsed + ORB_LIFE})


func can_drop() -> bool:
	return false


func tap_pickup(_body: Node3D, _origin: Vector3, _dir: Vector3) -> bool:
	return false


func _tick_weapon_pickups() -> void:
	for i in range(_pickups.size() - 1, -1, -1):
		var p: Dictionary = _pickups[i]
		var node: Node3D = p.node
		if elapsed > float(p.get("until", INF)) or not is_instance_valid(node):
			if is_instance_valid(node):
				node.queue_free()
			_pickups.remove_at(i)
			continue
		for s in stats:
			if not s.alive:
				continue
			var body: Node3D = bodies[s.id]
			var hc: HealthComponent = body.health
			if hc.health >= hc.max_health and hc.armor >= SPAWN_ARMOR and ammo_full(body):
				continue   # already full: leave it for someone who needs it
			if Vector2(body.global_position.x - node.global_position.x, body.global_position.z - node.global_position.z).length() > ORB_RANGE:
				continue
			heal_full(body)
			refill_ammo(body)
			if not s.is_bot and s.peer != my_peer and net_mode == "host":
				# The friend's phone owns its ammo: the "refill" flag tells it to top up too.
				Net.send_damage(s.peer, hc.health, hc.armor, {"sync": true, "refill": true})
			if body == human:
				Events.toast.emit("+ HEALTH  +  SHIELD  +  AMMO")
			Sfx.play_at("spike_defuse", node.global_position, -4.0, 1.8)
			node.queue_free()
			_pickups.remove_at(i)
			break


## What a heal orb does: full health and 50 shield.
static func heal_full(body: Node) -> void:
	var hc: HealthComponent = body.health
	hc.health = hc.max_health
	hc.max_armor = maxi(int(hc.max_armor), SPAWN_ARMOR)
	hc.armor = maxi(int(hc.armor), SPAWN_ARMOR)
	hc.changed.emit(hc.health, hc.armor)


## Orb ammo: every gun the body carries gets a full magazine and full reserve (ultimate guns untouched).
static func refill_ammo(body: Node) -> void:
	for ws in _guns_of(body):
		ws.refill()


## True when every gun the body carries already has a full magazine and reserve.
static func ammo_full(body: Node) -> bool:
	for ws in _guns_of(body):
		if ws.ammo < int(ws.def.get("mag", 0)) or ws.reserve < int(ws.def.get("reserve", 0)):
			return false
	return true


static func _guns_of(body: Node) -> Array:
	var out := []
	var w: Variant = body.get("weapons")
	var list: Array = []
	if w is Array:
		list = w                          # bots: [primary, sidearm, ultimate]
	elif w is Object and w.get("slots") is Array:
		list = w.slots                    # players: WeaponController
	for ws in list:
		if ws is WeaponState and not ws.is_melee() and str(ws.def.get("slot", "")) != "ult" and not ws.def.has("ammo_from_kit"):
			out.append(ws)
	return out


## The orb a kill leaves: a glowing green ball with a white cross, bobbing and turning.
static func orb_node() -> Node3D:
	var holder := Node3D.new()
	holder.name = "HealOrb"
	var spin := Node3D.new()
	spin.name = "Spin"
	spin.position = Vector3(0, 0.75, 0)
	holder.add_child(spin)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.2
	sm.height = 0.4
	core.mesh = sm
	core.material_override = AbilityWorld.mat_unshaded(Color(0.25, 1.0, 0.45), 0.55)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spin.add_child(core)
	var shell := MeshInstance3D.new()
	var sh := SphereMesh.new()
	sh.radius = 0.3
	sh.height = 0.6
	shell.mesh = sh
	shell.material_override = AbilityWorld.mat_unshaded(Color(0.3, 1.0, 0.5), 0.18)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spin.add_child(shell)
	var white := AbilityWorld.mat_unshaded(Color(1, 1, 1), 0.95)
	for size in [Vector3(0.24, 0.07, 0.07), Vector3(0.07, 0.24, 0.07)]:
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		bar.mesh = bm
		bar.material_override = white
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		spin.add_child(bar)
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.3, 1.0, 0.5)
	glow.light_energy = 1.2
	glow.omni_range = 2.5
	glow.position = Vector3(0, 0.75, 0)
	holder.add_child(glow)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.38
	tm.outer_radius = 0.44
	ring.mesh = tm
	ring.material_override = AbilityWorld.mat_unshaded(Color(0.3, 1.0, 0.5), 0.6)
	ring.position = Vector3(0, 0.03, 0)
	holder.add_child(ring)
	holder.ready.connect(func():
		var tw := spin.create_tween().set_loops()
		tw.tween_property(spin, "position:y", 0.9, 0.8).set_trans(Tween.TRANS_SINE)
		tw.tween_property(spin, "position:y", 0.75, 0.8).set_trans(Tween.TRANS_SINE)
		var tr := spin.create_tween().set_loops()
		tr.tween_property(spin, "rotation:y", TAU, 2.4).from(0.0))
	return holder


# --- Rules ---------------------------------------------------------------------------------

func _on_body_died(info: Dictionary, victim: CombatantStats) -> void:
	var at: Vector3 = (bodies[victim.id] as Node3D).global_position
	super._on_body_died(info, victim)
	shop_open[victim.id] = false
	_spawn_pickup(HEAL_ORB, at)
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
	_track_shop()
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
	_track_shop()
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
			goal = spots[rng.randi() % spots.size()][0]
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
