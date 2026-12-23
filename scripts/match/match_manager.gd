class_name MatchManager
extends Node3D
## Match controller: rounds, buy phase, Spike, kills, economy, side swaps,
## overtime and match end.
## net_mode "offline" / "host": this instance is authoritative and simulates everything.
## net_mode "client": a mirror that only displays snapshots sent by the host (see Net).

signal round_started(round_no: int)
signal round_ended(info: Dictionary)
signal match_ended(info: Dictionary)
signal announce(text: String, color: Color)
signal marker_ack(text: String)   # which bots are answering your marker
signal comm_shown(id: String, by: String)   # a team comm reached this phone (HUD, tests)

enum Phase { BUY, COMBAT, ROUND_END, MATCH_END, WAITING }

const BOT_NAMES := Roster.BOT_NAMES

var net_mode := "offline"            # offline | host | client
var my_peer := 1
var mode_id := "swiftplay"
var mode: Dictionary = {}
var difficulty: Dictionary = {}
var map: FoundryMap
var map_id := "foundry"          # which layout (MapLayouts) this match is played on
var spike: Spike
var stats: Array[CombatantStats] = []
var bodies: Dictionary = {}          # stats.id -> Node3D (Player or BotCombatant)
var human: Player = null
var human_stats: CombatantStats = null

var team0_start := MatchRules.Side.ATTACK
var score := [0, 0]
var round_no := 0
var loss_streak := [0, 0]
var phase: Phase = Phase.BUY
var time_left := 0.0
var elapsed := 0.0
var round_history: Array = []
var winner_team := -1

var plant_progress: Dictionary = {}   # id -> seconds
var defuse_progress := 0.0
var defuser_id := -1
var defused := false
var planted_by_team := -1
var _first_blood := false
var _match_over := false

var ai: Array[TeamAI] = []
var _ai_t := 0.0
var _pickups: Array = []             # [{node, id}]
var spotted_until: Dictionary = {}   # stats.id -> msec time
var comm_pings: Array = []          # this phone: team pings on show [{id, pos, by, until}]
var comm_chat: Array = []           # this phone: the team chat feed [{by, id, until}]
var comm_time := 0.0                # game-time clock the comms expire by (advanced by the HUD)
var spec_cam: Camera3D
var world: AbilityWorld
var _orbs: Array = []                 # [{node, taken}]
const ORB_SPOTS := [Vector3(-7, 0, 6), Vector3(7, 0, -6)]
var spectating: Node3D = null
var human_killer: Dictionary = {}   # who last killed you this round: {name, hp, armor, weapon, headshot}
var _spec_delay := 0.0
var rng := RandomNumberGenerator.new()
var guard := HostGuard.new()        # host checks on friends' phones (movement, floods, lag compensation)
var _last_fire: Dictionary = {}      # host: "peer:weapon" -> msec of the last accepted shot
var _client_pickups: Array = []      # client: visual pickup nodes
var _pickup_sig := ""


## Team list (see Roster). Kept here for older callers.
static func build_roster(humans: Array, team_size: int, rng_: RandomNumberGenerator) -> Array:
	return Roster.build_roster(humans, team_size, rng_)


static func pick_for_composition(taken: Array, rng_: RandomNumberGenerator) -> String:
	return Roster.pick_for_composition(taken, rng_)


static func role_counts(team_agents: Array) -> Dictionary:
	return Roster.role_counts(team_agents)


## cfg: {mode, difficulty, side | team0_start, roster?, net?, my_peer?, human?, human_name?, agent?, overrides?}
func setup(cfg: Dictionary) -> void:
	guard.m = self
	rng.randomize()
	net_mode = cfg.get("net", "offline")
	my_peer = int(cfg.get("my_peer", 1))
	mode_id = cfg.get("mode", "swiftplay")
	mode = GameData.mode(mode_id).duplicate(true)
	for k in cfg.get("overrides", {}):
		mode[k] = cfg["overrides"][k]
	difficulty = GameData.bot_difficulty.get(cfg.get("difficulty", "normal"), {})
	if cfg.has("team0_start"):
		team0_start = int(cfg.team0_start)
	else:
		match str(cfg.get("side", "random")):
			"attack": team0_start = MatchRules.Side.ATTACK
			"defend": team0_start = MatchRules.Side.DEFEND
			_: team0_start = MatchRules.Side.ATTACK if rng.randf() < 0.5 else MatchRules.Side.DEFEND

	map_id = MapLayouts.resolve(str(cfg.get("map", "foundry")))
	FoundryMap.use(map_id)
	map = FoundryMap.new()
	map.name = "Map"
	add_child(map)
	map.build()

	spike = Spike.new()
	spike.name = "Spike"
	add_child(spike)
	spike.visible = false

	spec_cam = Camera3D.new()
	spec_cam.fov = 70
	add_child(spec_cam)

	world = AbilityWorld.new()
	world.name = "Abilities"
	world.host = self
	world.authority = net_mode != "client"
	add_child(world)
	if net_mode == "host":
		world.effect_spawned.connect(func(spec): Net.broadcast_effect(spec))
		world.effect_event.connect(func(id, ev, data): Net.broadcast_effect_event(id, ev, data))

	var team_size := int(mode.get("team_size", 5))
	var roster: Array = cfg.get("roster", [])
	if roster.is_empty():
		var humans := []
		if cfg.get("human", true):
			humans.append({"name": cfg.get("human_name", "You"), "team": 0, "peer": my_peer, "agent": cfg.get("agent", "")})
		Roster.agent_pool = cfg.get("agents", [])
		roster = build_roster(humans, team_size, rng)
		Roster.agent_pool = []
	var my_team := 0
	for e in roster:
		if int(e.peer) == my_peer:
			my_team = int(e.team)
	for e in roster:
		var s := CombatantStats.new()
		s.id = int(e.id)
		s.team = int(e.team)
		s.peer = int(e.peer)
		s.is_bot = bool(e.is_bot)
		s.display_name = e.name
		s.credits = int(mode.economy.start)
		s.agent_id = str(e.get("agent", GameData.agent_order[0]))
		s.kit = AbilityKit.new(GameData.agent(s.agent_id))
		stats.append(s)
		var body: Node3D
		if s.peer == my_peer and not s.is_bot:
			human = Player.new()
			human.name = "Player"
			human.match_mode = true
			human.display_name = s.display_name
			add_child(human)
			human.team = s.team
			human.stats = s
			human_stats = s
			human.set_agent(s.agent_id)
			human.kit = s.kit
			body = human
		else:
			var b := BotCombatant.new()
			b.name = "Body_%d" % s.id
			if net_mode == "client":
				b.controller = "puppet"
			elif not s.is_bot:
				b.controller = "remote"
			add_child(b)
			b.manager = self
			b.difficulty = difficulty
			b.assign_stats(s, s.team == my_team)
			body = b
		bodies[s.id] = body
		if net_mode != "client":
			body.health.died.connect(_on_body_died.bind(s))
			body.health.damaged.connect(_on_body_damaged.bind(s))
			if net_mode == "host" and not s.is_bot and s.peer != my_peer:
				var st := s
				body.health.damaged.connect(func(info):
					# Looks the phone up each time: a friend who rejoins comes back with a new peer id.
					if st.is_bot or st.peer == 0:
						return
					Net.send_damage(st.peer, body.health.health, body.health.armor, info)
					_hp_sent[st.id] = [int(body.health.health), int(body.health.armor)])
	ai = [TeamAI.new(self, 0), TeamAI.new(self, 1)]
	if net_mode == "offline":
		start_round()
	else:
		# Host waits for every phone to load the map; clients wait for the host.
		_set_phase(Phase.WAITING, 0.0)
		announce.emit("WAITING FOR PLAYERS...", Color(1, 1, 1))


# --- Queries ------------------------------------------------------------------------

func side_of_team(team: int) -> int:
	return MatchRules.side_for(mode, team, round_no, team0_start)


func attacking_team() -> int:
	return 0 if side_of_team(0) == MatchRules.Side.ATTACK else 1


func combat_allowed() -> bool:
	return phase == Phase.COMBAT


func team_bodies(team: int) -> Array:
	var out := []
	for s in stats:
		if s.team == team:
			out.append(bodies[s.id])
	return out


func enemies_of(team: int) -> Array:
	return team_bodies(1 - team)


func alive_count(team: int) -> int:
	var n := 0
	for s in stats:
		if s.team == team and s.alive:
			n += 1
	return n


func report_spotted(team: int, enemy: Node3D) -> void:
	if "stats" in enemy and enemy.stats:
		spotted_until[enemy.stats.id] = Time.get_ticks_msec() + 1500
	ai[team].on_enemy_spotted(enemy.global_position)


func is_spotted(s: CombatantStats) -> bool:
	if spotted_until.get(s.id, 0) > Time.get_ticks_msec():
		return true
	return net_mode != "client" and bodies[s.id].status.has("revealed")


## Team of the local player (for tags, colours and reveal markers).
func viewer_team() -> int:
	return human_stats.team if human_stats else 0


# --- Ability host interface (used by AbilityWorld) -----------------------------------

## Buy phase: only "pre_round" abilities (Highglide, Watcher, Zap Rift) may be used; the rest can be readied (AbilityInput).
func abilities_locked() -> bool:
	return phase == Phase.BUY


func ability_bodies() -> Array:
	return bodies.values()


func body_by_id(id: int) -> Node3D:
	return bodies.get(id)


func dead_allies_of(caster: Node) -> Array:
	var out := []
	for s in stats:
		if s.team == caster.team and not s.alive:
			out.append(bodies[s.id])
	return out


## Resurrection: the fallen teammate stands up where they fell with everything back: full health,
## the shield they bought, their guns (full ammo), and the ability charges and ultimate points they had.
func revive_body(dead: Node3D, caster: Node3D) -> void:
	var s: CombatantStats = dead.stats
	if s == null or s.alive:
		return
	s.alive = true
	s.primary = s.death_primary
	s.sidearm = s.death_sidearm
	s.armor = s.death_armor
	for i in range(_pickups.size() - 1, -1, -1):
		var p: Dictionary = _pickups[i]
		if p.id == s.primary and is_instance_valid(p.node) and p.node.global_position.distance_to(dead.global_position) < 3.0:
			p.node.queue_free()
			_pickups.remove_at(i)
	var yaw: float = dead.global_rotation.y + (PI if dead is BotCombatant else 0.0)
	var xform := Transform3D(Basis(Vector3.UP, yaw), Vector3(dead.global_position.x, 0.05, dead.global_position.z))
	dead.match_spawn(xform, s.primary, s.sidearm, s.armor)
	if net_mode == "host" and not s.is_bot and s.peer != my_peer:
		Net.send_revive(s.peer, xform, s.primary, s.sidearm)
		Net.send_damage(s.peer, dead.health.health, dead.health.armor, {"sync": true})   # their shield too
	announce.emit("%s RESURRECTED %s" % [caster.display_name.to_upper(), s.display_name.to_upper()], Color(0.5, 0.9, 1.0))


func _spawn_orbs() -> void:
	for o in _orbs:
		if is_instance_valid(o.node):
			o.node.queue_free()
	_orbs.clear()
	orb_progress.clear()
	for p in ORB_SPOTS:
		var n := ult_orb_node()
		add_child(n)
		n.global_position = p
		_orbs.append({"node": n, "taken": false})


const ORB_CAPTURE := 1.0     # s of holding USE at an ultimate orb (can't shoot meanwhile, like Valorant)
const ORB_REACH := 1.6       # m from the orb
var orb_progress: Dictionary = {}   # combatant id -> s spent capturing an orb


## The ultimate orb: a floating golden core inside two turning rings, with a glow on the floor.
static func ult_orb_node() -> Node3D:
	var root := Node3D.new()
	root.name = "UltOrb"
	var hover := Node3D.new()
	hover.name = "Hover"
	hover.position = Vector3(0, 1.0, 0)
	root.add_child(hover)
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	sm.radial_segments = 16
	sm.rings = 8
	core.mesh = sm
	core.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.86, 0.4))
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hover.add_child(core)
	var shell := MeshInstance3D.new()
	var sh := SphereMesh.new()
	sh.radius = 0.26
	sh.height = 0.52
	sh.radial_segments = 18
	sh.rings = 9
	shell.mesh = sh
	shell.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.7, 0.25), 0.22, true)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hover.add_child(shell)
	for k in 2:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.33 + k * 0.07
		tm.outer_radius = 0.36 + k * 0.07
		tm.rings = 28             # the defaults make 4,000 triangles per ring
		tm.ring_segments = 5
		ring.mesh = tm
		ring.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.8, 0.35), 0.85, true)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.name = "Ring%d" % k
		ring.rotation_degrees = Vector3(60 if k == 0 else -50, 0, 30 * k)
		hover.add_child(ring)
	Vfx.emitter(hover, {"tex": Vfx.tex("spark"), "amount": 12, "life": 0.9, "size": Vector2(0.05, 0.05), "shape": "sphere",
		"radius": 0.3, "vel": Vector2(0.05, 0.25), "scale": Vector2(0.6, 1.2),
		"colors": Vfx.ramp([[0.0, Color(1.0, 0.9, 0.5, 0.0)], [0.3, Color(1.0, 0.85, 0.45, 1.0)], [1.0, Color(1.0, 0.6, 0.2, 0.0)]])})
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.75, 0.35)
	glow.light_energy = 1.3
	glow.omni_range = 3.0
	hover.add_child(glow)
	var pad := MeshInstance3D.new()
	var pm := TorusMesh.new()
	pm.inner_radius = ORB_REACH - 0.08
	pm.outer_radius = ORB_REACH
	pm.rings = 40
	pm.ring_segments = 4
	pad.mesh = pm
	pad.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.8, 0.35), 0.35, true)
	pad.position = Vector3(0, 0.03, 0)
	root.add_child(pad)
	return root


## The untaken orb this body is standing at, or -1.
func orb_near(body: Node3D) -> int:
	for i in _orbs.size():
		var o: Dictionary = _orbs[i]
		if o.taken or not is_instance_valid(o.node) or not (o.node as Node3D).visible:
			continue
		var n: Node3D = o.node
		if Vector2(body.global_position.x - n.global_position.x, body.global_position.z - n.global_position.z).length() <= ORB_REACH:
			return i
	return -1


## Hold USE at an orb for a second: your hands are busy (no shooting, so you're exposed) and walking off,
## dying or letting go starts it over. Bots stop to take one when nobody is in their sights.
func _try_orb(s: CombatantStats, body: Node3D, wants: bool, dt: float) -> bool:
	var i := orb_near(body)
	var bot_wants: bool = s.is_bot and body is BotCombatant and body.controller == "ai" and body.get("target") == null
	if i < 0 or not (wants or bot_wants):
		orb_progress.erase(s.id)
		body.set("taking_orb", false)
		return false
	orb_progress[s.id] = float(orb_progress.get(s.id, 0.0)) + dt
	body.interacting = true
	body.set("taking_orb", true)
	if float(orb_progress[s.id]) >= ORB_CAPTURE:
		orb_progress.erase(s.id)
		body.interacting = false
		body.set("taking_orb", false)
		_orbs[i].taken = true
		(_orbs[i].node as Node3D).visible = false
		s.kit.add_ult_point(int(GameData.ult_sources.get("orb", 1)))
		Sfx.play_at("spike_defuse", body.global_position, -2.0, 1.5)
		if body == human:
			_ult_toast("orb")
	return true


## The local player's "+1 ultimate point" note (orb, death, plant, defuse).
func _ult_toast(why: String) -> void:
	if human_stats == null:
		return
	var k := human_stats.kit
	Events.toast.emit("ULTIMATE +1 (%s)  %d / %d" % [why, k.ult_points, k.ult_needed()])


## Ultimate orbs turn and bob (taking one is done in _tick_interactions, with planting and defusing).
func _tick_orbs() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for o in _orbs:
		if o.taken or not is_instance_valid(o.node):
			continue
		var hover := (o.node as Node3D).get_node_or_null("Hover") as Node3D
		if hover:
			hover.rotation.y = t * 1.6
			hover.position.y = 1.0 + sin(t * 2.2) * 0.07


# --- Round flow ---------------------------------------------------------------------

func start_round() -> void:
	round_no += 1
	_clear_pickups()
	spike.reset()
	plant_progress.clear()
	defuse_progress = 0.0
	defuser_id = -1
	defused = false
	planted_by_team = -1
	_first_blood = false
	spotted_until.clear()
	spectating = null
	human_killer = {}

	var half_start := MatchRules.is_half_start(mode, round_no)
	var ot := MatchRules.is_overtime(mode, round_no)
	var switched := MatchRules.is_switch_round(mode, round_no)
	if switched:
		loss_streak = [0, 0]   # the new half starts with a clean economy too
	world.clear_all()
	_spawn_orbs()
	for s in stats:
		if switched:
			s.kit.match_reset()
			s.death_primary = ""
			s.death_sidearm = "sidekick"
		else:
			s.kit.round_reset()
		bodies[s.id].status.clear()
		if half_start:
			s.credits = int(mode.economy.start)
			s.reset_loadout()
		elif ot:
			s.credits = int(mode.economy.get("overtime_credits", 5000))
		if not s.alive:
			s.reset_loadout()
		s.reset_round()

	# Bots buy (team-aware).
	for t in 2:
		var total := 0
		var n := 0
		for s in stats:
			if s.team == t:
				total += s.credits
				n += 1
		var avg := total / maxi(n, 1)
		for s in stats:
			if s.team == t and s.is_bot:
				BuyLogic.bot_buy(s, avg, half_start, rng)
				BuyLogic.bot_buy_abilities(s)
	if mode.get("fixed_loadout", false):
		_blitz_loadout()

	# Spawn everyone.
	var counters := [0, 0]
	for s in stats:
		var side := side_of_team(s.team)
		var side_name := "attack" if side == MatchRules.Side.ATTACK else "defend"
		var xform := map.spawn_transform(side_name, counters[s.team])
		counters[s.team] += 1
		var body: Node3D = bodies[s.id]
		body.match_spawn(xform, s.primary, s.sidearm, s.armor)

	# The Core lies on the floor just in front of the attackers' spawn, so any player on the team can
	# walk over it and take it. A team of only bots just hands it to one of them.
	var atk := attacking_team()
	var candidates := []
	var team_has_human := false
	for s in stats:
		if s.team == atk:
			candidates.append(s)
			team_has_human = team_has_human or not s.is_bot
	if team_has_human:
		spike.drop_at(spike_start_spot())
		spike_on_start_spot = true
		if human_stats and human_stats.team == atk:
			Events.toast.emit("The Core is on the floor in front of you: walk over it to carry it")
	else:
		var carrier: CombatantStats = candidates[rng.randi() % candidates.size()]
		carrier.has_spike = true
		spike.set_carried(bodies[carrier.id])
		spike_on_start_spot = false

	map.set_barriers(true)
	for a in ai:
		a.on_round_start()
	if human:
		human.camera.current = true
	_set_phase(Phase.BUY, float(mode.get("buy_time", 30.0)))
	if net_mode == "host":
		Net.send_round_start(round_no, _spawn_list())
	round_started.emit(round_no)   # every phone writes its own heading (match_hud.gd)


## Blitz: no shop. Every round everybody gets the same random gun, light shields and every ability
## charge full (the ultimate still has to be earned).
const BLITZ_GUNS := ["wasp", "hornet", "boar", "falcon", "kestrel", "raptor", "rhino", "heron", "longbow"]
var blitz_gun := ""

func _blitz_loadout() -> void:
	var pool: Array = mode.get("gun_pool", BLITZ_GUNS)
	blitz_gun = str(pool[rng.randi() % pool.size()])
	for s in stats:
		s.primary = blitz_gun
		s.sidearm = "sidekick"
		s.armor = int(mode.get("loadout_armor", 25))
		s.credits = 0
		s.buy_refunds.clear()
		for slot in ["C", "Q", "E"]:
			s.kit.charges[slot] = s.kit.max_charges(slot)
	var gname := str(GameData.weapon(blitz_gun).get("name", blitz_gun))
	announce.emit("BLITZ  —  EVERYONE HAS %s" % gname.to_upper(), Color(1, 0.85, 0.35))


## Where the Core waits at the start of a round: on the floor in front of the attacking team.
func spike_start_spot() -> Vector3:
	var side := "attack"
	var xf := map.spawn_transform(side, 2)
	return xf.origin - xf.basis.z * SPIKE_START_AHEAD


const SPIKE_START_AHEAD := 3.5   # m in front of the middle spawn spot
var spike_on_start_spot := false  # nobody has picked it up yet this round (bots leave it to you for a few s)


func _set_phase(p: Phase, duration: float) -> void:
	phase = p
	time_left = duration
	if p == Phase.COMBAT:
		elapsed = 0.0


func _begin_combat() -> void:
	map.set_barriers(false)
	_set_phase(Phase.COMBAT, float(mode.get("round_time", 100.0)))
	Sfx.play("round_start", -2.0)


func _process(_dt: float) -> void:
	_update_pickup_hints()


var _hp_sync_t := 0.0
var _hp_sent: Dictionary = {}   # stats id -> [health, armor] last sent to that friend's phone


## Host: friends' phones only learn their health from the host. Damage is sent right away; anything
## else that changes it (heals over time, armour break) is pushed here a few times a second.
func _sync_remote_hp(dt: float) -> void:
	if net_mode != "host":
		return
	_hp_sync_t -= dt
	if _hp_sync_t > 0.0:
		return
	_hp_sync_t = 0.2
	for s in stats:
		if s.is_bot or s.peer == my_peer:
			continue
		var b: Node3D = bodies[s.id]
		var now := [int(b.health.health), int(b.health.armor)]
		if b.health.alive and _hp_sent.get(s.id, now) != now:
			Net.send_damage(s.peer, now[0], now[1], {"sync": true})
		_hp_sent[s.id] = now


func _physics_process(dt: float) -> void:
	if net_mode == "client":
		_client_tick(dt)
		return
	match phase:
		Phase.BUY:
			time_left -= dt
			_tick_spike_pickup(true)
			_tick_weapon_pickups()       # guns dropped for a teammate while shopping
			for s in stats:
				s.kit.tick(dt)   # only abilities usable before the round can be recharging here
			if time_left <= 0.0:
				_begin_combat()
		Phase.COMBAT:
			elapsed += dt
			if spike.state != Spike.State.PLANTED:
				time_left -= dt
			_tick_spike_pickup()
			_tick_weapon_pickups()
			_tick_orbs()
			for s in stats:
				s.kit.tick(dt)
			_tick_interactions(dt)
			if spike.state == Spike.State.PLANTED:
				spike.tick_planted(dt)
				if spike.time_left <= 0.0:
					_detonate()
			_ai_t -= dt
			if _ai_t <= 0.0:
				_ai_t = 0.3
				for t in 2:
					ai[t].think(elapsed, time_left)
			_evaluate()
		Phase.ROUND_END:
			time_left -= dt
			_tick_spike_visual(dt)
			if time_left <= 0.0:
				if _match_over:
					_set_phase(Phase.MATCH_END, 0.0)
					match_ended.emit(_match_summary())
				else:
					start_round()
		Phase.MATCH_END:
			pass
	_update_spectator(dt)
	_sync_remote_hp(dt)
	guard.record(dt)


func _tick_spike_visual(dt: float) -> void:
	if spike.state == Spike.State.PLANTED:
		spike.tick_planted(dt)


# --- Spike & pickups -------------------------------------------------------------------

func _tick_spike_pickup(humans_only := false) -> void:
	if spike.state != Spike.State.DROPPED:
		return
	var atk := attacking_team()
	for s in stats:
		if s.team != atk or not s.alive or (humans_only and s.is_bot):
			continue
		var body: Node3D = bodies[s.id]
		if body.global_position.distance_to(spike.global_position) < 1.4:
			s.has_spike = true
			spike_on_start_spot = false
			spike.set_carried(body)
			if body == human:
				announce.emit("YOU HAVE THE CORE — hold USE on a site to plant", Color(1, 0.8, 0.3))
			Sfx.play_at("equip", body.global_position, 0.0)
			return


func _tick_weapon_pickups() -> void:
	for i in range(_pickups.size() - 1, -1, -1):
		var p: Dictionary = _pickups[i]
		var node: Node3D = p.node
		for s in stats:
			if not s.alive:
				continue
			var body: Node3D = bodies[s.id]
			if int(p.get("by", -1)) == s.id:
				# You just threw it down: it only comes back by itself once you have walked away from it.
				if body.global_position.distance_to(node.global_position) < 3.6:
					continue
				p.erase("by")
			var has_primary: bool = body.loadout().primary != ""
			if has_primary or body.global_position.distance_to(node.global_position) > 1.4:
				continue
			s.primary = p.id
			if body == human:
				_take_gun(p)
			else:
				body.give_primary(p.id, p.get("ammo", []))
				if not s.is_bot:
					Net.send_loadout(s.peer, _loadout_msg(s, body, "pickup", p.get("ammo", [])))
			node.queue_free()
			_pickups.remove_at(i)
			break


const TAP_PICKUP_RANGE := 4.5     # m from the player to a dropped gun
const TAP_PICKUP_RAY := 0.9       # m from the tap ray to the gun


## Index of the dropped gun the ray points at (within reach of `from`), or -1.
static func pick_target(guns: Array, from: Vector3, origin: Vector3, dir: Vector3) -> int:
	var best := -1
	var best_d := TAP_PICKUP_RAY
	for i in guns.size():
		var p: Vector3 = guns[i]
		if Vector2(p.x - from.x, p.z - from.z).length() > TAP_PICKUP_RANGE:
			continue
		var t := (p - origin).dot(dir)
		if t < 0.0:
			continue
		var d := (origin + dir * t).distance_to(p + Vector3(0, 0.05, 0))
		if d < best_d:
			best_d = d
			best = i
	return best


## Tap on a dropped gun to pick it up (host side). Swaps with your current primary.
func tap_pickup(body: Node3D, origin: Vector3, dir: Vector3) -> bool:
	var s: CombatantStats = null
	for st in stats:
		if bodies.get(st.id) == body:
			s = st
	if s == null or not s.alive:
		return false
	var positions: Array = []
	for p in _pickups:
		positions.append((p.node as Node3D).global_position)
	var i := pick_target(positions, body.global_position, origin, dir.normalized())
	if i < 0:
		return false
	var p: Dictionary = _pickups[i]
	var at: Vector3 = (p.node as Node3D).global_position
	(p.node as Node3D).queue_free()
	_pickups.remove_at(i)
	var old_ammo: Array = body.primary_ammo() if body.has_method("primary_ammo") else []
	var old: String = body.drop_primary() if body.has_method("drop_primary") else ""
	s.primary = p.id
	if body == human:
		_take_gun(p)
	else:
		body.give_primary(p.id, p.get("ammo", []))
		if not s.is_bot:
			Net.send_loadout(s.peer, _loadout_msg(s, body, "pickup", p.get("ammo", [])))
	_spawn_pickup(old, at)
	if old != "":
		_pickups[-1].ammo = old_ammo
	return true


func _take_gun(p: Dictionary) -> void:
	human.weapons.give(p.id)
	human.weapons.slots[0].load_with(p.get("ammo", []))
	human.weapons.equip(0, true)
	Events.toast.emit("Picked up %s" % GameData.weapon(p.id).get("name", ""))


# --- Dropping your gun ------------------------------------------------------------------------

const DROP_AHEAD := 3.1      # m in front of you


## May guns be dropped right now? (Never in Deathmatch or Blitz: the gun belongs to the mode.)
func can_drop() -> bool:
	return phase in [Phase.BUY, Phase.COMBAT] and not is_blitz()


## The local player threw their gun down (DROP button, H).
func request_drop() -> void:
	if human == null or not human.health.alive or not can_drop():
		return
	if human.weapons.slots[0] == null:
		Events.toast.emit("No main gun to drop")
		return
	if Net.online and not Net.is_host():
		Net.request_drop(human.primary_ammo())
		return
	drop_gun(human_stats, human, human.primary_ammo())


func remote_drop(peer: int, ammo: Array) -> void:
	var s := stats_for_peer(peer)
	if s == null or not s.alive or not guard.rate_ok(peer, "drop", 250):
		return
	drop_gun(s, bodies[s.id], ammo)


## Host: the main gun lands in front of its owner, with the bullets that were in it, free for anyone to take.
func drop_gun(s: CombatantStats, body: Node3D, ammo: Array) -> bool:
	if not can_drop() or not s.alive or body.loadout().primary == "":
		return false
	var id: String = body.drop_primary()
	s.primary = ""
	# A gun you gave away can't be sold back any more.
	for i in range(s.buy_refunds.size() - 1, -1, -1):
		var e: Dictionary = s.buy_refunds[i]
		if e.kind == "weapon" and e.get("slot", "") == "primary":
			s.buy_refunds.remove_at(i)
	var fwd := -body.global_transform.basis.z * (-1.0 if body is BotCombatant else 1.0)     # bot models face +Z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var from := body.global_position + Vector3(0, 0.6, 0)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + fwd * (DROP_AHEAD + 0.3), Ballistics.MASK_WORLD))
	var far := DROP_AHEAD if hit.is_empty() else maxf(from.distance_to(hit.position) - 0.3, 0.2)
	_spawn_pickup(id, body.global_position + fwd * far)
	var p: Dictionary = _pickups[-1]
	p["by"] = s.id
	p["ammo"] = ammo
	var m := (p.node as Node3D).get_child(0) as Node3D
	m.position = -fwd * far + Vector3(0, 1.1, 0)
	var spin := m.rotation.y
	m.rotation.y = spin - 2.4
	var tw := m.create_tween()
	tw.tween_method(func(k: float):
		m.position = Vector3(-fwd.x * far * (1.0 - k), 1.1 * (1.0 - k * k) + 0.35 * sin(k * PI), -fwd.z * far * (1.0 - k))
		m.rotation.y = spin - 2.4 * (1.0 - k), 0.0, 1.0, 0.38)
	Sfx.play_at("equip", body.global_position, -2.0, 0.8)
	if not s.is_bot and s.peer != my_peer and net_mode == "host":
		Net.send_loadout(s.peer, _loadout_msg(s, body, "drop"))
	return true


## Local player tapped the screen: pick up the gun under the tap (host or client).
func request_tap_pickup(origin: Vector3, dir: Vector3) -> void:
	if human == null or not human.health.alive:
		return
	if Net.online and not Net.is_host():
		var positions: Array = []
		for n in _client_pickups:
			if is_instance_valid(n):
				positions.append((n as Node3D).global_position)
		if pick_target(positions, human.global_position, origin, dir.normalized()) >= 0:
			Net.request_pickup(origin, dir)
		return
	tap_pickup(human, origin, dir)


func remote_pickup(peer: int, origin: Vector3, dir: Vector3) -> void:
	var s := stats_for_peer(peer)
	if s == null or not guard.rate_ok(peer, "pickup", 250):
		return
	var body: Node3D = bodies[s.id]
	# The ray must start at the player's head (no picking up from across the map).
	if origin.distance_to(body.global_position + Vector3(0, 1.5, 0)) > 1.5:
		return
	tap_pickup(body, origin, dir)


## "TAP TO PICK UP" over dropped guns near the local player.
func _update_pickup_hints() -> void:
	if human == null:
		return
	var nodes: Array = []
	for p in _pickups:
		nodes.append(p.node)
	nodes.append_array(_client_pickups)
	for n in nodes:
		if not is_instance_valid(n):
			continue
		var lbl := (n as Node3D).get_node_or_null("Hint") as Label3D
		if lbl:
			var d := Vector2((n as Node3D).global_position.x - human.global_position.x, (n as Node3D).global_position.z - human.global_position.z).length()
			lbl.visible = human.health.alive and d <= TAP_PICKUP_RANGE


static func _add_pickup_hint(holder: Node3D, weapon_id: String) -> void:
	var lbl := Label3D.new()
	lbl.name = "Hint"
	lbl.text = "%s\nTAP TO PICK UP" % str(GameData.weapon(weapon_id).get("name", weapon_id)).to_upper()
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.no_depth_test = true
	lbl.ignore_occlusion_culling = true
	lbl.font_size = 28
	lbl.pixel_size = 0.0028
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.92, 0.55)
	lbl.position = Vector3(0, 0.45, 0)
	lbl.visible = false
	holder.add_child(lbl)


func _spawn_pickup(weapon_id: String, pos: Vector3) -> void:
	if weapon_id == "":
		return
	var m := ModelFactory.weapon_for(GameData.weapon(weapon_id))
	var holder := Node3D.new()
	holder.add_child(m)
	m.rotation = Vector3(0, rng.randf() * TAU, PI * 0.5)
	add_child(holder)
	holder.global_position = Vector3(pos.x, 0.08, pos.z)
	_add_pickup_hint(holder, weapon_id)
	_pickups.append({"node": holder, "id": weapon_id})


func _clear_pickups() -> void:
	for p in _pickups:
		if is_instance_valid(p.node):
			p.node.queue_free()
	_pickups.clear()


func _tick_interactions(dt: float) -> void:
	var atk := attacking_team()
	var plant_time := float(mode.get("plant_time", 4.0))
	var defuse_time := float(mode.get("defuse_time", 7.0))
	var checkpoint := float(mode.get("defuse_checkpoint", 0.5)) * defuse_time
	var defuser_active := false
	for s in stats:
		var body: Node3D = bodies[s.id]
		if not s.alive:
			body.interacting = false
			continue
		var wants: bool = body.wants_interact
		# Planting
		if s.team == atk and s.has_spike and spike.state == Spike.State.CARRIED:
			var site := FoundryMap.plant_site_at(body.global_position)
			if wants and site != "" and body.on_floor():
				plant_progress[s.id] = plant_progress.get(s.id, 0.0) + dt
				body.interacting = true
				if plant_progress[s.id] >= plant_time:
					_plant(s, body, site)
			else:
				plant_progress[s.id] = 0.0
				if not _try_orb(s, body, wants, dt):
					body.interacting = false
			continue
		# Defusing
		if s.team != atk and spike.state == Spike.State.PLANTED:
			var near := body.global_position.distance_to(spike.global_position) < 1.9
			if wants and near and (defuser_id == -1 or defuser_id == s.id):
				if defuser_id == -1:
					_spike_tap()
				defuser_id = s.id
				defuser_active = true
				body.interacting = true
				defuse_progress += dt
				if defuse_progress >= defuse_time:
					_defuse(s)
			elif not _try_orb(s, body, wants, dt):
				body.interacting = false
			continue
		if not _try_orb(s, body, wants, dt):
			body.interacting = false
	if spike.state == Spike.State.PLANTED and not defuser_active and defuser_id != -1:
		# Interrupted: keep progress only past the half-way checkpoint.
		defuse_progress = checkpoint if defuse_progress >= checkpoint else 0.0
		defuser_id = -1


## Someone starts defusing: the Core chirps, loud enough to hear across the site (Valorant's spike tap),
## every time a defuse starts, a fake tap included.
func _spike_tap() -> void:
	Sfx.play_at("spike_tap", spike.global_position + Vector3(0, 0.3, 0), 6.0)


func _plant(s: CombatantStats, body: Node3D, site: String) -> void:
	s.has_spike = false
	s.kit.add_ult_point(int(GameData.ult_sources.get("plant", 1)))
	if s == human_stats:
		_ult_toast("plant")
	s.plants += 1
	s.score += 100
	planted_by_team = s.team
	body.interacting = false
	plant_progress.clear()
	spike.plant_at(body.global_position, site, float(mode.get("spike_timer", 45.0)))
	announce.emit("CORE PLANTED  —  %s SITE" % site, Color(1, 0.4, 0.3))
	Events.toast.emit("%s planted the Core" % s.display_name)


func _defuse(s: CombatantStats) -> void:
	defused = true
	s.kit.add_ult_point(int(GameData.ult_sources.get("defuse", 1)))
	if s == human_stats:
		_ult_toast("defuse")
	s.defuses += 1
	s.score += 100
	bodies[s.id].interacting = false
	spike.defuse()
	announce.emit("CORE DEFUSED", Color(0.4, 0.9, 1.0))


func _detonate() -> void:
	spike.detonate()
	var radius := float(mode.get("detonation_radius", 14.0))
	for s in stats:
		if not s.alive:
			continue
		var body: Node3D = bodies[s.id]
		if body.global_position.distance_to(spike.global_position) <= radius:
			body.health.take_hit({"amount": 999, "zone": "body", "attacker": "Core", "weapon": "Detonation"})


# --- Damage, kills, assists -------------------------------------------------------------

func _on_body_damaged(info: Dictionary, victim: CombatantStats) -> void:
	var atk_node: Variant = info.get("attacker_node", null)
	if not (atk_node is Node) or not is_instance_valid(atk_node) or not ("stats" in atk_node):
		return
	var a: CombatantStats = atk_node.stats
	if a == null or a.team == victim.team:
		return
	var dealt := int(info.get("health_dealt", 0)) + int(info.get("armor_dealt", 0))
	a.damage_to[victim.id] = a.damage_to.get(victim.id, 0) + dealt
	a.damage_total += dealt
	a.score += dealt


func _on_body_died(info: Dictionary, victim: CombatantStats) -> void:
	victim.alive = false
	victim.deaths += 1
	var body: Node3D = bodies[victim.id]
	var killer: CombatantStats = null
	var atk_node: Variant = info.get("attacker_node", null)
	if atk_node is Node and is_instance_valid(atk_node) and "stats" in atk_node:
		killer = atk_node.stats
	if victim == human_stats and killer and killer != victim and atk_node is Node and is_instance_valid(atk_node):
		# Tell the dead player who got them and how much health they have left.
		var kb: Variant = atk_node
		human_killer = {"name": str(kb.get("display_name") if kb.get("display_name") != null else "Enemy"),
			"hp": int(kb.health.health) if kb.get("health") != null else 0,
			"weapon": str(info.get("weapon", "")), "headshot": bool(info.get("headshot", false))}
	victim.kit.add_ult_point(int(GameData.ult_sources.get("death", 1)))
	if victim == human_stats and not is_ffa():
		_ult_toast("death")
	victim.death_primary = victim.primary if body.loadout().primary == "" else body.loadout().primary
	victim.death_sidearm = body.loadout().sidearm
	victim.death_armor = victim.armor
	if killer and killer.team != victim.team:
		killer.kit.add_ult_point(int(GameData.ult_sources.get("kill", 1)))
		killer.kit.on_kill()
		killer.kills += 1
		killer.round_kills += 1
		killer.score += 150
		if not _first_blood:
			_first_blood = true
			killer.first_bloods += 1
		for s in stats:
			if s.team == killer.team and s != killer and s.damage_to.get(victim.id, 0) > 0:
				s.assists += 1
				s.score += 50
	# Drops
	if victim.has_spike:
		victim.has_spike = false
		spike.drop_at(body.global_position)
		plant_progress.erase(victim.id)
	var primary: String = body.drop_primary() if body.has_method("drop_primary") else ""
	_spawn_pickup(primary, body.global_position + Vector3(0.4, 0, 0.2))
	victim.reset_loadout()

	Events.kill.emit({
		"attacker": killer.display_name if killer else str(info.get("attacker", "?")),
		"victim": victim.display_name, "weapon": info.get("weapon", ""),
		"headshot": info.get("headshot", false), "penetrated": info.get("penetrated", false),
		"victim_is_player": body == human,
		"attacker_team": killer.team if killer else -1, "victim_team": victim.team,
		"attacker_id": killer.id if killer else -1,
	})
	if body == human:
		_spec_delay = 2.0


func _evaluate() -> void:
	var atk := attacking_team()
	var res := MatchRules.evaluate_round({
		"attackers_alive": alive_count(atk),
		"defenders_alive": alive_count(1 - atk),
		"time_left": time_left,
		"planted": spike.state == Spike.State.PLANTED or spike.state == Spike.State.DETONATED,
		"spike_time_left": spike.time_left if spike.state != Spike.State.DETONATED else 0.0,
		"defused": defused,
	})
	if res.is_empty():
		return
	_end_round(res)


func _end_round(res: Dictionary) -> void:
	var atk := attacking_team()
	var win_team := atk if res.winner_side == MatchRules.Side.ATTACK else 1 - atk
	score[win_team] += 1
	loss_streak[win_team] = 0
	loss_streak[1 - win_team] += 1

	for s in stats:
		var body: Node3D = bodies[s.id]
		body.interacting = false
		if s.alive:
			var lo: Dictionary = body.loadout()
			s.primary = lo.primary
			s.sidearm = lo.sidearm
			s.armor = body.health.armor
		var income := MatchRules.round_income(mode, s.team == win_team, loss_streak[s.team], s.round_kills,
			planted_by_team == s.team)
		s.credits = MatchRules.cap_credits(mode, s.credits + income)

	var info := {
		"round": round_no, "winner_team": win_team, "reason": res.reason,
		"winner_side": res.winner_side, "score": score.duplicate(),
	}
	round_history.append(info)
	var w := MatchRules.match_winner(mode, score, round_no)
	if w != -1:
		_match_over = true
		winner_team = w
	_set_phase(Phase.ROUND_END, float(mode.get("match_end_time" if _match_over else "round_end_time", 7.0)))
	round_ended.emit(info)   # every phone writes its own WON / LOST banner (match_hud.gd)
	Sfx.play("round_win" if win_team == viewer_team() else "round_lose", -1.0)


## Free-for-all modes override these.
func is_ffa() -> bool:
	return false


func bots_use_abilities() -> bool:
	return true


## Seconds until the local player respawns (0 outside Deathmatch).
func respawn_in() -> float:
	return 0.0


func _match_summary() -> Dictionary:
	var rows := []
	for s in stats:
		rows.append({"name": s.display_name, "team": s.team, "kills": s.kills, "deaths": s.deaths,
			"assists": s.assists, "score": s.score, "is_bot": s.is_bot, "id": s.id, "agent": s.agent_id,
			"damage": s.damage_total, "first_bloods": s.first_bloods, "plants": s.plants, "defuses": s.defuses})
	var out := {"winner_team": winner_team, "score": score.duplicate(), "rounds": round_no, "rows": rows, "ffa": is_ffa()}
	var mvps := _pick_mvps()
	out.merge(mvps)
	return out


## Match MVP = best performer on the winning side (best overall on a draw); TEAM MVP = best on the
## other side. Ranked by score, then kills, then fewest deaths. Free-for-all: just the top player.
func _pick_mvps() -> Dictionary:
	var best := func(team: int) -> Dictionary:
		var top: CombatantStats = null
		for s in stats:
			if team >= 0 and s.team != team:
				continue
			if top == null or s.score > top.score or (s.score == top.score and (s.kills > top.kills or (s.kills == top.kills and s.deaths < top.deaths))):
				top = s
		if top == null:
			return {}
		return {"name": top.display_name, "team": top.team, "agent": top.agent_id, "kills": top.kills,
			"deaths": top.deaths, "assists": top.assists, "score": top.score, "is_bot": top.is_bot,
			"is_you": human_stats != null and top == human_stats}
	var out := {}
	if mode.get("free_for_all", false) or winner_team < 0:
		out["mvp"] = best.call(-1)
		return out
	out["mvp"] = best.call(winner_team)
	out["team_mvp"] = best.call(1 - winner_team)
	return out


# --- Human buying -------------------------------------------------------------------------

func human_can_buy() -> bool:
	return human != null and can_shop() and human_stats.alive


## Blitz has no shop (everyone is handed the same loadout every round).
func is_blitz() -> bool:
	return bool(mode.get("fixed_loadout", false))


## The shop is open in the buy phase, except in Blitz.
func can_shop() -> bool:
	return phase == Phase.BUY and not is_blitz()


func human_buy(kind: String, item_id: String) -> bool:
	if not human_can_buy():
		return false
	if net_mode == "client":
		Net.request_buy(kind, item_id, false)
		return true
	if not BuyLogic.buy(human_stats, kind, item_id, true):
		return false
	_drop_spare(human_stats, human, item_id)
	_apply_human_loadout()
	Sfx.play("buy", -4.0)
	return true


## After buying a spare of the gun you carry, the old one goes on the floor in front of you.
func _drop_spare(s: CombatantStats, body: Node3D, item_id: String) -> void:
	if s.rebought == "" or body == null:
		return
	s.rebought = ""
	var fwd := -body.global_transform.basis.z
	if body is BotCombatant:
		fwd = -fwd     # bot models face +Z
	fwd.y = 0.0
	_spawn_pickup(item_id, body.global_position + fwd.normalized() * 1.0)


func human_sell(kind: String, slot_or_id: String) -> bool:
	if not human_can_buy():
		return false
	if net_mode == "client":
		Net.request_buy(kind, slot_or_id, true)
		return true
	if not BuyLogic.sell(human_stats, kind, slot_or_id):
		return false
	_apply_human_loadout()
	return true


func _apply_human_loadout() -> void:
	human.weapons.set_loadout(human_stats.primary, human_stats.sidearm, true)
	human.health.armor = human_stats.armor
	human.health.max_armor = human_stats.armor
	human.health.changed.emit(human.health.health, human.health.armor)


# --- Spectating ------------------------------------------------------------------------------

func _update_spectator(dt: float) -> void:
	if human == null:
		return
	if human_stats.alive or phase == Phase.BUY:
		if spec_cam.current:
			human.camera.current = true
		spectating = null
		return
	_spec_delay -= dt
	if _spec_delay > 0.0:
		return
	var mates := []
	for s in stats:
		if s.team == human_stats.team and s.alive and s != human_stats:
			mates.append(bodies[s.id])
	if mates.is_empty():
		return
	if spectating == null or not spectating.health.alive or not (spectating in mates):
		spectating = mates[0]
	if PlayerInput.consume_cycle():
		spectating = mates[(mates.find(spectating) + 1) % mates.size()]
	spec_cam.current = true
	var eye: Vector3 = spectating.call("eye_position")
	var fwd: Vector3 = spectating.global_transform.basis.z
	spec_cam.global_position = eye - fwd * 2.2 + Vector3(0, 0.5, 0)
	spec_cam.look_at(eye + fwd * 6.0, Vector3.UP)



# =============================================================================
# Networking (see Net autoload)
# =============================================================================

func stats_for_peer(peer: int) -> CombatantStats:
	for s in stats:
		if s.peer == peer and not s.is_bot:
			return s
	return null


func _spawn_list() -> Array:
	var out := []
	for s in stats:
		var b: Node3D = bodies[s.id]
		var yaw: float = b.global_rotation.y + (PI if b is BotCombatant else 0.0)
		out.append([s.id, b.global_position, yaw, s.primary, s.sidearm, s.armor, s.credits, s.has_spike])
	return out


func _loadout_msg(s: CombatantStats, body: Node3D, reason: String, ammo: Array = []) -> Dictionary:
	var lo: Dictionary = body.loadout()
	return {"primary": lo.primary, "sidearm": lo.sidearm, "armor": int(body.health.armor), "credits": s.credits,
		"refunds": s.buy_refunds.duplicate(true), "reason": reason, "ammo": ammo}


# --- Host side -------------------------------------------------------------------------------

func net_state() -> Dictionary:
	# Stats packed flat (8 ints per player) to keep the snapshot under one Wi-Fi packet.
	var st := PackedInt32Array()
	var spotted := []
	var interacting := []
	for s in stats:
		st.append_array([s.id, int(s.alive), int(s.has_spike), s.kills, s.deaths, s.assists, s.score, s.credits])
		if is_spotted(s):
			spotted.append(s.id)
		if bodies[s.id].interacting:
			interacting.append(s.id)
	var pk := []
	for p in _pickups:
		if is_instance_valid(p.node):
			pk.append([p.node.global_position.x, p.node.global_position.z, p.id])
	return {
		"ph": phase, "t": time_left, "sc": score, "rn": round_no, "mo": _match_over,
		"sp": [spike.state, spike.global_position.x, spike.global_position.z, spike.site, spike.time_left],
		"pp": plant_progress.duplicate(), "di": defuser_id, "dp": defuse_progress,
		"st": st, "spot": spotted, "it": interacting, "pk": pk,
		"kits": _kit_snapshots(), "orbs": _orbs.map(func(o): return o.taken), "op": orb_progress.duplicate(),
	}


func _kit_snapshots() -> Dictionary:
	var out := {}
	for s in stats:
		if not s.is_bot:
			out[s.id] = s.kit.snapshot()
	return out


## A friend used an ability: the host validates it with their kit and runs it.
func remote_ability(peer: int, slot: String, aim: Dictionary) -> void:
	var s := stats_for_peer(peer)
	# The buy phase is let through too: AbilityWorld only allows the "before the round" abilities then.
	if s == null or not s.alive or not (phase == Phase.COMBAT or phase == Phase.BUY) or not guard.rate_ok(peer, "ability", 150):
		return
	var body: BotCombatant = bodies[s.id]
	var origin: Vector3 = aim.get("origin", body.eye_position())
	if origin.distance_to(body.eye_position()) > 3.0:
		aim["origin"] = body.eye_position()
	world.activate(body, slot, aim)


## You dropped (or removed) your team's marker on the big map.
func request_marker(pos: Vector3, clear: bool) -> void:
	if human_stats == null or is_ffa():
		return
	if net_mode == "client":
		Net.send_marker(pos, clear)
	else:
		place_marker(human_stats.team, pos, human_stats.display_name, clear, my_peer)


# --- Team comms (ping / quick-chat wheel) ------------------------------------------------------------

## You used the comms wheel. Shown on your screen at once; the host passes it to your team.
func request_comm(id: String, pos: Vector3) -> void:
	if human_stats == null or is_ffa() or Comms.info(id).is_empty():
		return
	show_comm(id, pos, human_stats.display_name)
	if net_mode == "client":
		Net.send_comm(id, pos)
	else:
		place_comm(human_stats.team, id, pos, human_stats.display_name, my_peer)


## A friend's comm reaches the host.
func remote_comm(peer: int, id: String, pos: Vector3) -> void:
	var s := stats_for_peer(peer)
	if s == null or is_ffa() or Comms.info(id).is_empty() or not guard.rate_ok(peer, "comm", 350):
		return
	place_comm(s.team, id, pos, s.display_name, peer)


## Host / offline: hand a comm to the rest of the team, and let the bots answer it.
func place_comm(team: int, id: String, pos: Vector3, by: String, from_peer: int) -> void:
	if net_mode == "client":
		return
	for s in stats:
		if s.team == team and not s.is_bot and s.peer != my_peer and s.peer != from_peer and net_mode == "host":
			Net.send_comm_to(s.peer, id, pos, by)
	if human_stats != null and human_stats.team == team and from_peer != my_peer:
		show_comm(id, pos, by)
	match id:
		"help":
			# The two closest bots come to you, and say so.
			for n in ai[team].on_marker(pos, by):
				place_comm(team, "ok", pos, str(n), -1)
		"enemy":
			# A pinged enemy is spotted for the team (minimap) and the bots look that way.
			var best: Node3D = null
			for b in team_bodies(1 - team) if not is_ffa() else []:
				if b.health.alive and b.global_position.distance_to(pos) < 4.0:
					best = b
			if best:
				report_spotted(team, best)
			else:
				ai[team].on_enemy_spotted(pos)


## This phone: show a teammate's comm (ping in the world + minimap, line in the chat feed, a sound).
func show_comm(id: String, pos: Vector3, by: String) -> void:
	var now := comm_time
	if Comms.is_ping(id):
		comm_pings.append({"id": id, "pos": pos, "by": by, "until": now + Comms.PING_LIFE})
		while comm_pings.size() > Comms.MAX_PINGS:
			comm_pings.pop_front()
	comm_chat.append({"by": by, "id": id, "pos": pos, "until": now + Comms.CHAT_LIFE})
	while comm_chat.size() > 5:
		comm_chat.pop_front()
	Sfx.play("comm_enemy" if id == "enemy" else ("comm_ping" if Comms.is_ping(id) else "comm_chat"), -4.0)
	comm_shown.emit(id, by)


## Advance the comms clock and drop the comms that have run out (called by the HUD each frame).
func expire_comms(dt: float) -> void:
	comm_time += dt
	var now := comm_time
	comm_pings = comm_pings.filter(func(p): return float(p.until) > now)
	comm_chat = comm_chat.filter(func(c): return float(c.until) > now)


## Host / offline: a player's team marker. Human teammates are sent it; the closest bots go and hold it.
func place_marker(team: int, pos: Vector3, by: String, clear: bool, from_peer: int) -> void:
	if net_mode == "client" or is_ffa():
		return
	pos.x = clampf(pos.x, FoundryMap.BOUNDS.position.x, FoundryMap.BOUNDS.end.x)
	pos.z = clampf(pos.z, FoundryMap.BOUNDS.position.y, FoundryMap.BOUNDS.end.y)
	if human_stats != null and human_stats.team == team and from_peer != my_peer:
		show_marker(pos, clear, round_no, by)
	for s in stats:
		if s.team == team and not s.is_bot and s.peer != my_peer and s.peer != from_peer and net_mode == "host":
			Net.send_marker_to(s.peer, pos, clear, round_no, by)
	if clear:
		ai[team].clear_marker()
		return
	var names: Array = ai[team].on_marker(pos, by)
	if not names.is_empty() and human_stats != null and human_stats.team == team:
		marker_ack.emit("%s: moving to %s" % [", ".join(names), FoundryMap.place_name(pos)])


## A client's request reaches the host.
func remote_marker(peer: int, pos: Vector3, clear: bool) -> void:
	var s := stats_for_peer(peer)
	if s == null or not guard.rate_ok(peer, "marker", 300):
		return
	place_marker(s.team, pos, s.display_name, clear, peer)


## Show a teammate's marker on this phone.
func show_marker(pos: Vector3, clear: bool, rn: int, by: String) -> void:
	if clear:
		MapMarker.clear()
	else:
		MapMarker.place(pos, rn, by)


## Client: spawn the visual twin of a host effect.
func apply_effect(spec: Dictionary) -> void:
	world.spawn_remote(spec)
	if spec.get("kind") == "drone" and human_stats and int(spec.get("caster", -1)) == human_stats.id:
		human.drone = world.effects.get(int(spec.id))


const STANCE_CROUCH := 1
const STANCE_RUN := 2


func net_bodies() -> Array:
	var out := []
	for s in stats:
		var b: Node3D = bodies[s.id]
		var yaw: float = b.global_rotation.y + (PI if b is Player else 0.0)
		var crouch: bool = b.crouched if b is Player else b.crouching
		# [id, pos, yaw, stance bits, gun, hidden in transit, blind time left in 0.1 s]
		# (stance bits share one number so the snapshot doesn't grow: crouched, running)
		var stance := (STANCE_CROUCH if crouch else 0) | (STANCE_RUN if b.is_running() and not b.intangible else 0)
		out.append([s.id, b.global_position, yaw, stance, b.current_weapon_id(), b.intangible,
			int(ceil(b.status.time_left("blind") * 10.0))])
	return out


func apply_remote_input(peer: int, d: Dictionary) -> void:
	var s := stats_for_peer(peer)
	if s == null:
		return
	var b: BotCombatant = bodies[s.id]
	if b.controller != "remote" or not s.alive:
		return
	var pos: Vector3 = d.get("p", b.global_position)
	if not guard.move_ok(peer, b, pos):
		return
	b.net_target(pos, float(d.get("y", 0.0)), bool(d.get("c", false)), str(d.get("w", "")))
	b.velocity = d.get("v", Vector3.ZERO)
	b.set_net_aim(float(d.get("y", 0.0)), float(d.get("pt", 0.0)))
	b.wants_interact = bool(d.get("i", false))
	b.net_on_floor = bool(d.get("f", true))
	var dm: Variant = d.get("dm", Vector2.ZERO)
	b.drone_move = (dm as Vector2).limit_length(1.0) if dm is Vector2 else Vector2.ZERO


## Validates and resolves a client's shot on the host. Returns hit-confirm info for the shooter.
func remote_fire(peer: int, weapon_id: String, origin: Vector3, dir: Vector3) -> Dictionary:
	var s := stats_for_peer(peer)
	if s == null or not s.alive or phase != Phase.COMBAT:
		return {}
	var body: BotCombatant = bodies[s.id]
	if body.interacting or not body.status.can_act() or body.intangible:
		return {}
	var lo: Dictionary = body.loadout()
	var ult_id: String = body.ult_weapon_id()
	if not (weapon_id in [lo.primary, lo.sidearm, "knife"] or (ult_id != "" and weapon_id == ult_id)):
		return {}
	var def := GameData.weapon(weapon_id)
	if abilities_locked() and (def.has("ammo_from_kit") or str(def.get("category", "")) == "Ultimate"):
		return {}       # in the hand before the round, but not to be fired yet
	var key := "%d:%s" % [peer, weapon_id]
	var now := Time.get_ticks_msec()
	var min_gap := 1000.0 / maxf(float(def.get("fire_rate", 1.0)), 0.01) * 0.7
	if now - int(_last_fire.get(key, 0)) < min_gap:
		return {}
	_last_fire[key] = now
	if def.has("ammo_from_kit"):
		# Leech: each bullet spends a kit charge; no charges, no shot.
		if s.kit == null or not s.kit.consume(str(def.ammo_from_kit)):
			return {}
		if int(s.kit.charges.get(str(def.ammo_from_kit), 0)) <= 0:
			body.weapons[2] = body._stash_ult
			body._stash_ult = null
	if origin.distance_to(body.eye_position()) > 3.0:
		origin = body.eye_position()
	var melee: bool = def.get("slot") == "melee"
	var reach := float(def.get("melee_range", 2.2)) if melee else 250.0
	var space := get_world_3d().direct_space_state
	# Lag compensation: check the shot against where everyone was on the shooter's screen.
	# A shotgun's pellets are traced here from the same aim direction the shooter's phone used.
	var shots: Array = guard.with_rewind(s.id, Net.rewind_ms(peer), func():
		if melee:
			return [Ballistics.trace(space, origin, dir.normalized(), reach, "none", GameData.penetration,
				body.hitbox_rids(), s.team)]
		return Ballistics.trace_shot(space, origin, dir.normalized(), reach, def, GameData.penetration,
			body.hitbox_rids(), s.team))
	var res: Dictionary = shots[0]
	if melee:
		Net.broadcast_fx(origin, res.position, "shot_knife", peer)
		show_remote_shot(origin, res.position, "shot_knife")
	else:
		Net.broadcast_fx(origin, res.position, "shot_" + str(def.get("sound", "rifle")), peer)
		Sfx.play_at("shot_" + str(def.get("sound", "rifle")), origin, 0.0)
		Effects.tracer(self, origin + dir * 0.6, res.position)
		for r in shots:
			if r.hitbox == null:
				AbilityWorld.damage_wall(r, DamageModel.damage_for(def, "body", r.distance))
	var best := {}
	for g in Ballistics.group_hits(def, shots):
		var ent: Object = g.entity
		if ent == null or not ("health" in ent) or not ent.health.alive:
			continue
		var out: Dictionary = ent.health.take_hit({
			"amount": int(g.amount), "zone": g.zone, "attacker": s.display_name, "attacker_node": body,
			"weapon": def.get("name", ""), "distance": g.res.distance, "from": origin,
			"penetrated": bool(g.penetrated),
		})
		if out.is_empty():
			continue
		if best.is_empty() or out.get("lethal", false):
			best = {"zone": g.zone, "lethal": out.get("lethal", false), "amount": int(g.amount), "gun": str(def.get("id", ""))}
	return best


func remote_buy(peer: int, kind: String, item_id: String, sell: bool) -> void:
	var s := stats_for_peer(peer)
	if s == null or not can_shop() or not s.alive or not guard.rate_ok(peer, "buy", 60):
		return
	var ok := BuyLogic.sell(s, kind, item_id) if sell else BuyLogic.buy(s, kind, item_id, true)
	var body: BotCombatant = bodies[s.id]
	if ok:
		_drop_spare(s, body, item_id)
		body.set_loadout(s.primary, s.sidearm, s.armor, true)
	Net.send_loadout(peer, _loadout_msg(s, body, "buy"))


## A client disconnected mid-match: a bot takes over their player.
func on_peer_left(peer: int) -> void:
	var s := stats_for_peer(peer)
	if s == null:
		return
	s.is_bot = true
	s.peer = 0
	s.left_name = s.display_name
	s.display_name += " (bot)"
	var b: BotCombatant = bodies[s.id]
	b.controller = "ai"
	b.display_name = s.display_name
	announce.emit("%s left — a bot takes over" % s.display_name.replace(" (bot)", ""), Color(1, 0.85, 0.4))


## Host: the slot a friend who dropped out left behind (a bot plays it meanwhile), found by their name.
func left_slot_for(player_name: String) -> CombatantStats:
	if phase == Phase.MATCH_END:
		return null
	for s in stats:
		if s.is_bot and s.left_name != "" and s.left_name.to_lower() == player_name.to_lower():
			return s
	return null


## Host: the match as a rejoining phone must build it — everyone as they are now, with their slot handed back.
func rejoin_roster(peer: int, sid: int) -> Array:
	var out := []
	for s in stats:
		var mine := s.id == sid
		out.append({"id": s.id, "team": s.team, "peer": peer if mine else s.peer, "is_bot": false if mine else s.is_bot,
			"name": s.left_name if mine else s.display_name, "agent": s.agent_id})
	return out


## Host: a friend who dropped out is back. The bot gives them their slot as it is right now: team, agent,
## score, money, guns, health, ability charges and ultimate points.
func on_peer_rejoined(peer: int, sid: int) -> void:
	if sid < 0 or sid >= stats.size():
		return
	var s: CombatantStats = stats[sid]
	if not s.is_bot or s.left_name == "":
		return
	s.is_bot = false
	s.peer = peer
	s.display_name = s.left_name
	s.left_name = ""
	var b: BotCombatant = bodies[s.id]
	b.controller = "remote"
	b.display_name = s.display_name
	b.set_meta("move_free_until", Time.get_ticks_msec() + 2000)   # their first position report is accepted as is
	guard.last_move.erase(peer)
	announce.emit("%s is back" % s.display_name, Color(0.55, 1.0, 0.7))
	Net.send_rejoin_state(peer, rejoin_state(s))


func rejoin_state(s: CombatantStats) -> Dictionary:
	var b: Node3D = bodies[s.id]
	var lo: Dictionary = b.loadout()
	return {"rn": round_no, "ph": phase, "t": time_left, "hist": round_history.duplicate(true),
		"alive": s.alive and b.health.alive, "hp": int(b.health.health), "armor": int(b.health.armor),
		"pos": b.global_position, "yaw": b.global_rotation.y + PI, "pri": str(lo.primary), "sec": str(lo.sidearm),
		"credits": s.credits}


# --- Client side ------------------------------------------------------------------------------

## Client: we rejoined a match in progress. Pick up at the current round, where our slot stands.
func apply_rejoin(d: Dictionary) -> void:
	if human == null:
		return
	round_no = int(d.rn)
	round_history = d.get("hist", [])
	if not is_ffa():
		_spawn_orbs()
	phase = int(d.ph) as Phase
	time_left = float(d.t)
	map.set_barriers(phase == Phase.BUY)
	human_stats.credits = int(d.credits)
	human_stats.primary = str(d.pri)
	human_stats.sidearm = str(d.sec)
	if bool(d.alive):
		human_stats.alive = true
		human.match_spawn(Transform3D(Basis(Vector3.UP, float(d.yaw)), d.pos), str(d.pri), str(d.sec), int(d.armor))
		human.health.apply_remote(int(d.hp), int(d.armor), {"sync": true})
	else:
		# Dead this round: watch your team until the next one.
		human_stats.alive = false
		human.health.apply_remote(0, 0, {"sync": true})
	human.camera.current = bool(d.alive)
	announce.emit("BACK IN THE MATCH", Color(0.55, 1.0, 0.7))
	if phase == Phase.BUY and bool(d.alive):
		round_started.emit(round_no)     # opens the shop, as at a round start


func local_input() -> Dictionary:
	var h := human
	return {"p": h.global_position, "y": h.global_rotation.y + PI, "c": h.crouched, "w": h.current_weapon_id(),
		"v": h.velocity, "i": h.wants_interact, "f": h.is_on_floor(), "pt": deg_to_rad(h.head.rotation_degrees.x),
		"dm": PlayerInput.move if h.drone != null and is_instance_valid(h.drone) else Vector2.ZERO}


func _client_tick(dt: float) -> void:
	if spike.state == Spike.State.PLANTED:
		spike.tick_planted(dt)
	if phase == Phase.COMBAT and spike.state != Spike.State.PLANTED:
		time_left -= dt
	elif phase == Phase.BUY or phase == Phase.ROUND_END:
		time_left -= dt
	_update_spectator(dt)


func apply_round_start(rn: int, spawns: Array) -> void:
	round_no = rn
	world.clear_all()
	_spawn_orbs()
	spike.reset()
	plant_progress.clear()
	defuser_id = -1
	defuse_progress = 0.0
	spectating = null
	for e in spawns:
		var s: CombatantStats = stats[int(e[0])]
		s.reset_round()
		s.primary = e[3]
		s.sidearm = e[4]
		s.armor = int(e[5])
		s.credits = int(e[6])
		s.has_spike = bool(e[7])
		var xform := Transform3D(Basis(Vector3.UP, float(e[2])), e[1])
		bodies[s.id].match_spawn(xform, s.primary, s.sidearm, s.armor)
	if human:
		human.camera.current = true
	map.set_barriers(true)
	_set_phase(Phase.BUY, float(mode.get("buy_time", 30.0)))
	round_started.emit(rn)


func apply_state(d: Dictionary) -> void:
	if phase == Phase.MATCH_END:
		return
	var new_phase: int = int(d.ph)
	if new_phase != phase and new_phase != Phase.WAITING:
		phase = new_phase as Phase
		# Spawn barriers exist only during the buy phase.
		map.set_barriers(phase == Phase.BUY)
		if phase == Phase.COMBAT:
			Sfx.play("round_start", -2.0)
	time_left = float(d.t)
	score = d.sc
	_match_over = bool(d.mo)
	plant_progress = d.pp
	if defuser_id == -1 and int(d.di) != -1:
		_spike_tap()          # a friend's phone hears the tap too
	defuser_id = int(d.di)
	defuse_progress = float(d.dp)
	var flat: PackedInt32Array = d.st
	for i in range(0, flat.size() - 7, 8):
		var row := flat.slice(i, i + 8)
		var s: CombatantStats = stats[int(row[0])]
		s.alive = bool(row[1])
		s.has_spike = bool(row[2])
		s.kills = int(row[3])
		s.deaths = int(row[4])
		s.assists = int(row[5])
		s.score = int(row[6])
		s.credits = int(row[7])
		var b: Node3D = bodies[s.id]
		if b is BotCombatant and not s.alive and b.health.alive:
			b.net_kill()
		elif b is BotCombatant and s.alive and not b.health.alive:
			b.net_revive()
	if human_stats and d.get("kits", {}).has(human_stats.id):
		human_stats.kit.apply_snapshot(d.kits[human_stats.id])
	orb_progress = d.get("op", {})
	var orb_flags: Array = d.get("orbs", [])
	for i in mini(orb_flags.size(), _orbs.size()):
		_orbs[i].node.visible = not bool(orb_flags[i])
	var now := Time.get_ticks_msec()
	spotted_until.clear()
	for id in d.spot:
		spotted_until[int(id)] = now + 400
	if human:
		human.interacting = d.it.has(human_stats.id)
		human.taking_orb = orb_progress.has(human_stats.id) or orb_progress.has(str(human_stats.id))
	_apply_spike_state(d.sp)
	_apply_pickups(d.pk)


func _apply_spike_state(sp: Array) -> void:
	var st: int = int(sp[0])
	var pos := Vector3(float(sp[1]), 0.0, float(sp[2]))
	if st != spike.state:
		match st:
			Spike.State.CARRIED: spike.set_carried(null)
			Spike.State.DROPPED: spike.drop_at(pos)
			Spike.State.PLANTED: spike.plant_at(pos, str(sp[3]), float(sp[4]))
			Spike.State.DEFUSED: spike.defuse()
			Spike.State.DETONATED: spike.detonate()
	elif st == Spike.State.DROPPED and spike.global_position.distance_to(pos) > 0.5:
		spike.drop_at(pos)
	if st == Spike.State.PLANTED:
		spike.time_left = float(sp[4])


func _apply_pickups(pk: Array) -> void:
	var sig := str(pk)
	if sig == _pickup_sig:
		return
	_pickup_sig = sig
	for n in _client_pickups:
		if is_instance_valid(n):
			n.queue_free()
	_client_pickups.clear()
	for e in pk:
		if str(e[2]) == DeathmatchManager.HEAL_ORB:
			var orb := DeathmatchManager.orb_node()
			add_child(orb)
			orb.global_position = Vector3(float(e[0]), 0.0, float(e[1]))
			_client_pickups.append(orb)
			continue
		var m := ModelFactory.weapon_for(GameData.weapon(str(e[2])))
		var holder := Node3D.new()
		holder.add_child(m)
		m.rotation = Vector3(0, 0.7, PI * 0.5)
		add_child(holder)
		holder.global_position = Vector3(float(e[0]), 0.08, float(e[1]))
		_add_pickup_hint(holder, str(e[2]))
		_client_pickups.append(holder)


func apply_bodies(data: Array) -> void:
	for e in data:
		var id := int(e[0])
		if human_stats and id == human_stats.id:
			continue
		var b: Node3D = bodies.get(id)
		if b is BotCombatant:
			b.net_running = (int(e[3]) & STANCE_RUN) != 0
			b.net_target(e[1], float(e[2]), (int(e[3]) & STANCE_CROUCH) != 0, str(e[4]))
			if e.size() > 6:
				var blind_left := int(e[6]) / 10.0
				if blind_left > 0.0:
					b.status.apply("blind", blind_left)
				elif b.status.has("blind"):
					b.status.effects.erase("blind")
			var hidden: bool = e.size() > 5 and bool(e[5])
			if hidden != b.intangible:
				b.set_intangible(hidden)
				if not hidden:
					b.global_position = e[1]   # appear at the teleport destination right away


func apply_round_end(info: Dictionary) -> void:
	score = info.score
	round_history.append(info)
	_set_phase(Phase.ROUND_END, float(mode.get("round_end_time", 7.0)))
	round_ended.emit(info)
	var won: bool = int(info.winner_team) == (human_stats.team if human_stats else 0)
	Sfx.play("round_win" if won else "round_lose", -1.0)


func apply_match_end(info: Dictionary) -> void:
	winner_team = int(info.winner_team)
	_match_over = true
	_set_phase(Phase.MATCH_END, 0.0)
	match_ended.emit(info)


func show_remote_shot(from: Vector3, to: Vector3, sound: String) -> void:
	Sfx.play_at(sound, from, 0.0)
	var knife := sound == "shot_knife"
	if not knife:
		Effects.tracer(self, from, to)
	# Whoever stands at the muzzle fired it: show the recoil on that body.
	var who: BotCombatant = null
	var near := 1.4
	for t in 2:
		for b in team_bodies(t):
			if b is BotCombatant:
				var d := (b as Node3D).global_position.distance_to(from - Vector3(0, 1.3, 0))
				if d < near:
					near = d
					who = b
	if who:
		if knife:
			who.show_slash()
		else:
			who.show_recoil()


func apply_damage(hp: int, armor: int, info: Dictionary) -> void:
	if human:
		human.health.apply_remote(hp, armor, info)
		if info.get("refill", false):
			DeathmatchManager.refill_ammo(human)      # Deathmatch heal orb picked up on the host
			Events.toast.emit("+ HEALTH  +  SHIELD  +  AMMO")


func apply_hit_confirm(info: Dictionary) -> void:
	Events.player_hit_confirmed.emit(info)
	Sfx.play("hit_head" if info.get("zone") == "head" else "hit_body", -3.0)
	if info.get("lethal", false) and human:
		human.weapons.kill_feedback(str(info.get("gun", "")))


func apply_loadout(d: Dictionary) -> void:
	if human == null:
		return
	human_stats.primary = d.primary
	human_stats.sidearm = d.sidearm
	human_stats.armor = int(d.armor)
	human_stats.credits = int(d.credits)
	human_stats.buy_refunds = d.refunds
	if d.reason == "pickup":
		_take_gun({"id": d.primary, "ammo": d.get("ammo", [])})
	elif d.reason == "drop":
		human.weapons.drop_primary()
		Sfx.play("equip", -4.0)
	else:
		_apply_human_loadout()
		Sfx.play("buy", -4.0)
