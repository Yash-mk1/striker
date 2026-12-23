extends Node
## Local multiplayer: one phone hosts (listen server), friends on the same
## Wi-Fi or hotspot join with a 4-letter room code (found by LAN broadcast) or by IP.
## The host is authoritative for the match; clients send input, shots and buy
## requests and receive snapshots. Autoloaded as `Net`, so every RPC lives at
## the same node path (/root/Net) on all peers.

signal lobby_changed
signal rooms_changed
signal join_failed(reason: String)
signal session_ended(reason: String)

const GAME_PORT := 24556
const DISCOVERY_PORT := 24557
const MAX_CLIENTS := 9
const PROTOCOL := 8
const TEAM_SIZE := 5
const STATE_RATE := 0.1      # match state snapshot interval (s)
const BODY_RATE := 0.05      # body transform snapshot interval (s)
const INPUT_RATE := 0.033    # client input interval (s)

var online := false
var hosting := false
var room_code := ""
var players: Dictionary = {}          # peer id -> {name, team}
var settings := {"mode": "swiftplay", "difficulty": "normal", "side": "random", "map": "random"}
var rooms: Dictionary = {}            # code -> {ip, name, n, open, seen}
var cur_match: Node = null                # current MatchManager (set by the match scene)
var match_overrides: Dictionary = {}      # optional rule overrides (used by tests)
var last_end_reason := ""                 # shown by the lobby after being sent back
var last_host_ip := ""                    # client: the host we last joined (REJOIN tries it again)
var dropped_from_match := false           # client: our connection to a match in progress was lost
var in_match := false

var _ready_peers: Dictionary = {}
var _match_cfg: Dictionary = {}       # host: the setup the current match started with
var _rejoin_pending: Dictionary = {}  # host: peer -> the match slot (stats id) they are rejoining
var _ready_deadline := 0
var _udp_tx: PacketPeerUDP
var _udp_rx: PacketPeerUDP
var _bcast_t := 0.0
var _pending_code := ""
var _pending_deadline := 0
var _state_t := 0.0
var _ping_t := 0.0
var rtt: Dictionary = {}          # host: peer -> round-trip time (ms)
var my_ping := 0                  # client: my round-trip time to the host (ms)
var _body_t := 0.0
var _input_t := 0.0


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func(): _fail("Could not connect to the host."))
	multiplayer.server_disconnected.connect(func(): _end_session("The host left the game."))
	Events.kill.connect(_on_local_kill)


func is_host() -> bool:
	return online and hosting


func is_client() -> bool:
	return online and not hosting


func my_peer() -> int:
	return multiplayer.get_unique_id() if online else 1


# --- Hosting -------------------------------------------------------------------------

func host_room() -> Error:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(GAME_PORT, MAX_CLIENTS)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	online = true
	hosting = true
	in_match = false
	room_code = _make_code()
	players = {1: {"name": Settings.player_name, "team": 0, "agent": "", "level": Career.level()}}
	_udp_tx = PacketPeerUDP.new()
	_udp_tx.set_broadcast_enabled(true)
	lobby_changed.emit()
	return OK


## Tailscale gives every device a 100.64.0.0/10 address that works from anywhere.
static func is_tailscale(ip: String) -> bool:
	var parts := ip.split(".")
	return parts.size() == 4 and parts[0] == "100" and int(parts[1]) >= 64 and int(parts[1]) <= 127


func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a)
	return out


func _broadcast_room() -> void:
	if _udp_tx == null:
		return
	var msg := JSON.stringify({"g": "strikefive", "v": PROTOCOL, "code": room_code,
		"name": players.get(1, {}).get("name", "Host"), "n": players.size(), "open": not in_match})
	var targets := ["255.255.255.255"]
	for a in local_addresses():
		var parts := a.split(".")
		targets.append("%s.%s.%s.255" % [parts[0], parts[1], parts[2]])
	for t in targets:
		_udp_tx.set_dest_address(t, DISCOVERY_PORT)
		_udp_tx.put_packet(msg.to_utf8_buffer())


func set_team(peer: int, team: int) -> void:
	if not is_host() or not players.has(peer) or in_match:
		return
	var count := 0
	for p in players:
		if players[p].team == team and p != peer:
			count += 1
	if count >= TEAM_SIZE:
		return
	players[peer].team = team
	clear_clashing_agent(peer)
	_push_lobby()


## Moving to a team that already has your agent: you go back to "random" and pick again.
func clear_clashing_agent(peer: int) -> void:
	var ag: String = players[peer].get("agent", "")
	if ag != "" and agent_taken_by(ag, int(players[peer].team), peer) != 0:
		players[peer]["agent"] = ""


## Peer on `team` (other than `except_peer`) who already picked `agent_id`, or 0.
func agent_taken_by(agent_id: String, team: int, except_peer: int) -> int:
	for p in players:
		if int(p) != except_peer and int(players[p].team) == team and players[p].get("agent", "") == agent_id:
			return int(p)
	return 0


func set_setting(key: String, value: String) -> void:
	if not is_host():
		return
	settings[key] = value
	_push_lobby()


func _push_lobby() -> void:
	lobby_changed.emit()
	if is_host():
		_rpc_lobby.rpc(players, settings, room_code)


func start_match() -> void:
	if not is_host() or in_match:
		return
	var humans := []
	for p in players:
		humans.append({"name": players[p].name, "team": players[p].team, "peer": p, "agent": players[p].get("agent", "")})
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var team0_start := MatchRules.Side.ATTACK
	match settings.side:
		"attack": team0_start = MatchRules.Side.ATTACK
		"defend": team0_start = MatchRules.Side.DEFEND
		_: team0_start = MatchRules.Side.ATTACK if rng.randf() < 0.5 else MatchRules.Side.DEFEND
	var cfg := {
		"mode": settings.mode, "difficulty": settings.difficulty, "team0_start": team0_start,
		"map": MapLayouts.resolve(str(settings.get("map", "random")), rng),
		"roster": DeathmatchManager.build_roster_ffa(humans, int(GameData.mode("deathmatch").get("players", 8)), rng) \
			if GameData.mode(str(settings.mode)).get("free_for_all", false) else MatchManager.build_roster(humans, TEAM_SIZE, rng),
		"overrides": match_overrides,
	}
	_ready_peers = {1: true}
	_ready_deadline = Time.get_ticks_msec() + 20000
	_match_cfg = cfg.duplicate(true)
	_rejoin_pending.clear()
	_rpc_start.rpc(cfg)
	_begin_match(cfg)


func _begin_match(cfg: Dictionary) -> void:
	in_match = true
	dropped_from_match = false
	var setup := cfg.duplicate(true)
	setup["net"] = "host" if hosting else "client"
	setup["my_peer"] = my_peer()
	GameData.match_setup = setup
	LoadingScreen.go(get_tree(), "res://scenes/match.tscn")


## Host: end the match and bring everyone back to the room (same players, same code).
func return_to_lobby() -> void:
	if not is_host():
		return
	in_match = false
	cur_match = null
	_rpc_to_lobby.rpc()
	LoadingScreen.go(get_tree(), "res://scenes/lobby.tscn")
	_push_lobby.call_deferred()


## Called by the match scene once its MatchManager exists.
func register_match(m: Node) -> void:
	cur_match = m
	_state_t = 0.0
	_body_t = 0.0
	if is_client():
		_rpc_ready.rpc_id(1)
	elif is_host():
		m.announce.connect(func(t, c): _rpc_announce.rpc(t, c))
		m.round_ended.connect(func(info): _rpc_round_end.rpc(info))
		m.match_ended.connect(func(info): _rpc_match_end.rpc(info))
		_check_all_ready()


func _check_all_ready() -> void:
	if not is_host() or cur_match == null or cur_match.phase != MatchManager.Phase.WAITING:
		return
	for p in players:
		if not _ready_peers.has(p):
			if Time.get_ticks_msec() < _ready_deadline:
				return
	cur_match.start_round()


# --- Joining ------------------------------------------------------------------------------

func start_discovery() -> void:
	if _udp_rx:
		return
	_udp_rx = PacketPeerUDP.new()
	if _udp_rx.bind(DISCOVERY_PORT, "*") != OK:
		_udp_rx = null


func stop_discovery() -> void:
	if _udp_rx:
		_udp_rx.close()
	_udp_rx = null
	rooms.clear()


func join_code(code: String) -> void:
	code = code.strip_edges().to_upper()
	if rooms.has(code):
		join_ip(rooms[code].ip)
		return
	start_discovery()
	_pending_code = code
	_pending_deadline = Time.get_ticks_msec() + 10000


func join_ip(ip: String) -> void:
	_pending_code = ""
	leave()
	last_host_ip = ip.strip_edges()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip.strip_edges(), GAME_PORT) != OK:
		_fail("Invalid address.")
		return
	multiplayer.multiplayer_peer = peer
	online = true
	hosting = false
	in_match = false


func leave() -> void:
	if multiplayer.multiplayer_peer and not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer):
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	online = false
	hosting = false
	in_match = false
	players.clear()
	room_code = ""
	cur_match = null
	if _udp_tx:
		_udp_tx.close()
		_udp_tx = null


func _fail(reason: String) -> void:
	last_end_reason = reason
	leave()
	join_failed.emit(reason)


func _end_session(reason: String) -> void:
	var was_match := in_match
	dropped_from_match = was_match and not hosting and last_host_ip != ""
	last_end_reason = reason
	leave()
	session_ended.emit(reason)
	if was_match:
		Events.toast.emit(reason)
		LoadingScreen.go(get_tree(), "res://scenes/lobby.tscn")


# --- Connection events -------------------------------------------------------------------------

func _on_connected() -> void:
	_rpc_hello.rpc_id(1, Settings.player_name, PROTOCOL)
	_rpc_level.rpc_id(1, Career.level())   # shown next to your name in the room


func _on_peer_connected(_id: int) -> void:
	pass   # wait for hello


func _on_peer_disconnected(id: int) -> void:
	if not is_host():
		return
	players.erase(id)
	_ready_peers.erase(id)
	_rejoin_pending.erase(id)
	if in_match and cur_match:
		cur_match.on_peer_left(id)
		_check_all_ready()
	else:
		_push_lobby()


# --- Per-frame -------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if _udp_rx:
		while _udp_rx.get_available_packet_count() > 0:
			var data := _udp_rx.get_packet().get_string_from_utf8()
			var ip := _udp_rx.get_packet_ip()
			var msg: Variant = JSON.parse_string(data)
			if typeof(msg) == TYPE_DICTIONARY and msg.get("g") == "strikefive" and int(msg.get("v", 0)) == PROTOCOL:
				rooms[msg.code] = {"ip": ip, "name": msg.get("name", "?"), "n": int(msg.get("n", 1)),
					"open": msg.get("open", true), "seen": Time.get_ticks_msec()}
				rooms_changed.emit()
		var now := Time.get_ticks_msec()
		for c in rooms.keys():
			if now - int(rooms[c].seen) > 4000:
				rooms.erase(c)
				rooms_changed.emit()
		if _pending_code != "":
			if rooms.has(_pending_code):
				join_ip(rooms[_pending_code].ip)
			elif now > _pending_deadline:
				_pending_code = ""
				join_failed.emit("Room not found. Check the code, or join by IP.")
	if is_host():
		_bcast_t -= dt
		if _bcast_t <= 0.0:
			_bcast_t = 1.0
			_broadcast_room()
		_ping_t -= dt
		if _ping_t <= 0.0 and players.size() > 1:
			_ping_t = 1.0
			_rpc_ping.rpc(Time.get_ticks_msec())
		if in_match and cur_match and cur_match.phase == MatchManager.Phase.WAITING:
			_check_all_ready()


func _physics_process(dt: float) -> void:
	if not online or cur_match == null or not is_instance_valid(cur_match):
		return
	if is_host():
		if cur_match.phase == MatchManager.Phase.WAITING:
			return
		_body_t -= dt
		if _body_t <= 0.0:
			_body_t = BODY_RATE
			_rpc_bodies.rpc(cur_match.net_bodies(), cur_match.world.moving_effects())
		_state_t -= dt
		if _state_t <= 0.0:
			_state_t = STATE_RATE
			_rpc_state.rpc(cur_match.net_state())
	else:
		_input_t -= dt
		if _input_t <= 0.0 and cur_match.human:
			_input_t = INPUT_RATE
			_rpc_input.rpc_id(1, cur_match.local_input())


# --- Helpers called by gameplay code ------------------------------------------------------

func send_fire(weapon_id: String, origin: Vector3, dir: Vector3) -> void:
	_rpc_fire.rpc_id(1, weapon_id, origin, dir)


func request_buy(kind: String, item_id: String, sell: bool) -> void:
	_rpc_buy.rpc_id(1, kind, item_id, sell)


func request_pickup(origin: Vector3, dir: Vector3) -> void:
	_rpc_pickup.rpc_id(1, origin, dir)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pickup(origin: Vector3, dir: Vector3) -> void:
	if is_host() and cur_match:
		cur_match.remote_pickup(_sender(), origin, dir)


func request_drop(ammo: Array) -> void:
	_rpc_drop.rpc_id(1, ammo)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_drop(ammo: Array) -> void:
	if is_host() and cur_match:
		cur_match.remote_drop(_sender(), ammo)


func request_ability(slot: String, aim: Dictionary) -> void:
	_rpc_ability.rpc_id(1, slot, aim)


func broadcast_effect(spec: Dictionary) -> void:
	if is_host() and in_match:
		_rpc_effect.rpc(spec)


func broadcast_effect_event(id: int, event: String, data: Variant) -> void:
	if is_host() and in_match:
		_rpc_effect_event.rpc(id, event, data)


func _human_peer_ok(peer: int) -> bool:
	return is_host() and peer != 1 and players.has(peer)


func send_status(peer: int, effect: String, dur: float, mag: float) -> void:
	if _human_peer_ok(peer):
		_rpc_status.rpc_id(peer, effect, dur, mag)


func send_impulse(peer: int, kind: String, vec: Vector3, dur: float) -> void:
	if _human_peer_ok(peer):
		_rpc_impulse.rpc_id(peer, kind, vec, dur)


func send_ult_weapon(peer: int, id: String) -> void:
	if _human_peer_ok(peer):
		_rpc_ult_weapon.rpc_id(peer, id)


func send_revive(peer: int, xform: Transform3D, primary: String, sidearm: String) -> void:
	if _human_peer_ok(peer):
		_rpc_revive.rpc_id(peer, xform, primary, sidearm)


func pick_agent(agent_id: String) -> void:
	if is_host():
		_apply_agent_pick(1, agent_id)
	elif online:
		_rpc_pick_agent.rpc_id(1, agent_id)


func _apply_agent_pick(peer: int, agent_id: String) -> void:
	if not players.has(peer) or not GameData.agents.has(agent_id) or in_match:
		return
	var team: int = players[peer].team
	for p in players:
		if p != peer and players[p].team == team and players[p].get("agent", "") == agent_id:
			return   # already taken on this team
	players[peer]["agent"] = agent_id
	_push_lobby()


## Host: show a shot (tracer + sound) on every client except `except_peer`.
## Host: an ability sound only the host's code makes (a dash, a heal, a teleport...): every phone plays it.
func broadcast_sound(sound: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	if is_host():
		_rpc_sound.rpc(sound, pos, volume_db, pitch)


@rpc("authority", "call_remote", "unreliable")
func _rpc_sound(sound: String, pos: Vector3, volume_db: float, pitch: float) -> void:
	if cur_match:
		Sfx.play_at(sound, pos, volume_db, pitch)


func broadcast_fx(from: Vector3, to: Vector3, sound: String, except_peer: int = 0) -> void:
	if not is_host():
		return
	for p in multiplayer.get_peers():
		if p != except_peer:
			_rpc_fx.rpc_id(p, from, to, sound)


func send_damage(peer: int, health: int, armor: int, info: Dictionary) -> void:
	if is_host() and peer != 1 and players.has(peer):
		_rpc_damage.rpc_id(peer, health, armor, _clean(info))


func send_loadout(peer: int, data: Dictionary) -> void:
	if is_host() and peer != 1 and players.has(peer):
		_rpc_loadout.rpc_id(peer, data)


func send_round_start(round_no: int, spawns: Array) -> void:
	if is_host():
		_rpc_round_start.rpc(round_no, spawns)


func _on_local_kill(info: Dictionary) -> void:
	if is_host() and in_match:
		_rpc_kill.rpc(_clean(info))


## Strips non-serializable values (nodes) from event dictionaries.
static func _clean(info: Dictionary) -> Dictionary:
	var out := {}
	for k in info:
		var v: Variant = info[k]
		if typeof(v) in [TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID]:
			continue
		out[k] = v
	return out


static func _make_code() -> String:
	var letters := "ABCDEFGHJKLMNPQRSTUVWXYZ"
	var s := ""
	for i in 4:
		s += letters[randi() % letters.length()]
	return s


func _sender() -> int:
	return multiplayer.get_remote_sender_id()


# --- RPCs: lobby -----------------------------------------------------------------------------

@rpc("any_peer", "call_remote", "reliable")
func _rpc_hello(player_name: String, protocol: int) -> void:
	if not is_host():
		return
	var id := _sender()
	if protocol != PROTOCOL:
		_rpc_rejected.rpc_id(id, "Different game version. Update the app on both phones.")
		return
	if in_match:
		_try_rejoin(id, player_name.substr(0, 16))
		return
	if players.size() >= TEAM_SIZE * 2:
		_rpc_rejected.rpc_id(id, "The room is full.")
		return
	var counts := [0, 0]
	for p in players:
		counts[players[p].team] += 1
	var team := 0 if counts[0] <= counts[1] else 1
	players[id] = {"name": player_name.substr(0, 16), "team": team, "agent": ""}
	_push_lobby()


## Your account level to the room (the host just updates its own entry).
func send_level() -> void:
	if is_host():
		if players.has(1):
			players[1]["level"] = Career.level()
			_push_lobby()
	elif online:
		_rpc_level.rpc_id(1, Career.level())


## A friend's account level (Career), shown in the room list next to their name.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_level(level: int) -> void:
	var id := _sender()
	if is_host() and players.has(id):
		players[id]["level"] = clampi(level, 1, Career.LEVEL_MAX)
		_push_lobby()


## Host: someone joined while a match is on. If they are a friend who dropped out (same player name),
## they get their slot back from the bot playing it; anyone else has to wait for the next match.
func _try_rejoin(id: int, player_name: String) -> void:
	var slot: CombatantStats = null
	if cur_match and cur_match.has_method("left_slot_for"):
		slot = cur_match.left_slot_for(player_name)
	if slot != null and _rejoin_pending.values().has(slot.id):
		slot = null
	if slot == null:
		_rpc_rejected.rpc_id(id, "That match has already started.")
		return
	players[id] = {"name": player_name, "team": slot.team, "agent": slot.agent_id}
	_rejoin_pending[id] = slot.id
	var cfg := _match_cfg.duplicate(true)
	cfg["roster"] = cur_match.rejoin_roster(id, slot.id)
	cfg["rejoin"] = true
	_rpc_start.rpc_id(id, cfg)


func send_rejoin_state(peer: int, data: Dictionary) -> void:
	if _human_peer_ok(peer):
		_rpc_rejoin.rpc_id(peer, data)


@rpc("authority", "call_remote", "reliable")
func _rpc_rejoin(data: Dictionary) -> void:
	if cur_match:
		cur_match.apply_rejoin(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_fail(reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_lobby(p: Dictionary, s: Dictionary, code: String) -> void:
	players = p
	settings = s
	room_code = code
	lobby_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _rpc_start(cfg: Dictionary) -> void:
	_begin_match(cfg)


@rpc("authority", "call_remote", "reliable")
func _rpc_to_lobby() -> void:
	in_match = false
	cur_match = null
	LoadingScreen.go(get_tree(), "res://scenes/lobby.tscn")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ready() -> void:
	if is_host():
		var id := _sender()
		_ready_peers[id] = true
		if _rejoin_pending.has(id) and cur_match:
			cur_match.on_peer_rejoined(id, int(_rejoin_pending[id]))
			_rejoin_pending.erase(id)
			return
		_check_all_ready()


# --- RPCs: match (host -> clients) ----------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_round_start(round_no: int, spawns: Array) -> void:
	if cur_match:
		cur_match.apply_round_start(round_no, spawns)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_state(state: Dictionary) -> void:
	if cur_match:
		cur_match.apply_state(state)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_bodies(data: Array, moving: Array) -> void:
	if cur_match:
		cur_match.apply_bodies(data)
		cur_match.world.apply_moving(moving)


@rpc("authority", "call_remote", "reliable")
func _rpc_kill(info: Dictionary) -> void:
	if cur_match:
		info["victim_is_player"] = cur_match.human_stats != null and info.get("victim") == cur_match.human_stats.display_name
		Events.kill.emit(info)


@rpc("authority", "call_remote", "reliable")
func _rpc_announce(text: String, color: Color) -> void:
	if cur_match:
		cur_match.announce.emit(text, color)


@rpc("authority", "call_remote", "reliable")
func _rpc_round_end(info: Dictionary) -> void:
	if cur_match:
		cur_match.apply_round_end(info)


@rpc("authority", "call_remote", "reliable")
func _rpc_match_end(info: Dictionary) -> void:
	if cur_match:
		cur_match.apply_match_end(info)


@rpc("authority", "call_remote", "unreliable")
func _rpc_fx(from: Vector3, to: Vector3, sound: String) -> void:
	if cur_match:
		cur_match.show_remote_shot(from, to, sound)


@rpc("authority", "call_remote", "reliable")
func _rpc_damage(health: int, armor: int, info: Dictionary) -> void:
	if cur_match:
		cur_match.apply_damage(health, armor, info)


@rpc("authority", "call_remote", "reliable")
func _rpc_hit(info: Dictionary) -> void:
	if cur_match:
		cur_match.apply_hit_confirm(info)


@rpc("authority", "call_remote", "reliable")
func _rpc_loadout(data: Dictionary) -> void:
	if cur_match:
		cur_match.apply_loadout(data)


# --- Ping ----------------------------------------------------------------------------------------

@rpc("authority", "call_remote", "unreliable")
func _rpc_ping(t: int) -> void:
	_rpc_pong.rpc_id(1, t)


@rpc("any_peer", "call_remote", "unreliable")
func _rpc_pong(t: int) -> void:
	if not is_host():
		return
	var peer := _sender()
	var ms := clampi(Time.get_ticks_msec() - t, 0, 2000)
	rtt[peer] = int(lerpf(float(rtt.get(peer, ms)), float(ms), 0.5))
	_rpc_rtt.rpc_id(peer, int(rtt[peer]))


@rpc("authority", "call_remote", "unreliable")
func _rpc_rtt(ms: int) -> void:
	my_ping = ms


## How far back (ms) the host rewinds the world when checking a friend's shot: half their round
## trip, plus the time their phone smooths other players' movement (~100 ms). Capped.
func rewind_ms(peer: int) -> int:
	return clampi(int(rtt.get(peer, 0)) / 2 + 100, 0, 300)


# --- RPCs: match (client -> host) ------------------------------------------------------------

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rpc_input(data: Dictionary) -> void:
	if is_host() and cur_match:
		cur_match.apply_remote_input(_sender(), data)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_fire(weapon_id: String, origin: Vector3, dir: Vector3) -> void:
	if not (is_host() and cur_match):
		return
	var peer := _sender()
	var confirm: Dictionary = cur_match.remote_fire(peer, weapon_id, origin, dir)
	if not confirm.is_empty():
		_rpc_hit.rpc_id(peer, confirm)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_buy(kind: String, item_id: String, sell: bool) -> void:
	if is_host() and cur_match:
		cur_match.remote_buy(_sender(), kind, item_id, sell)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_ability(slot: String, aim: Dictionary) -> void:
	if is_host() and cur_match:
		cur_match.remote_ability(_sender(), slot, aim)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_pick_agent(agent_id: String) -> void:
	if is_host():
		_apply_agent_pick(_sender(), agent_id)


## A marker dropped on the big map (client -> host), and the host's copy to each human teammate.
func send_marker(pos: Vector3, clear: bool) -> void:
	if is_client():
		_rpc_marker.rpc_id(1, pos, clear)


func send_marker_to(peer: int, pos: Vector3, clear: bool, round_no: int, by: String) -> void:
	if is_host():
		_rpc_marker_show.rpc_id(peer, pos, clear, round_no, by)


func send_comm(id: String, pos: Vector3) -> void:
	if is_client():
		_rpc_comm.rpc_id(1, id, pos)


func send_comm_to(peer: int, id: String, pos: Vector3, by: String) -> void:
	if _human_peer_ok(peer):
		_rpc_comm_show.rpc_id(peer, id, pos, by)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_comm(id: String, pos: Vector3) -> void:
	if is_host() and cur_match:
		cur_match.remote_comm(_sender(), id, pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_comm_show(id: String, pos: Vector3, by: String) -> void:
	if cur_match:
		cur_match.show_comm(id, pos, by)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_marker(pos: Vector3, clear: bool) -> void:
	if is_host() and cur_match:
		cur_match.remote_marker(_sender(), pos, clear)


@rpc("authority", "call_remote", "reliable")
func _rpc_marker_show(pos: Vector3, clear: bool, round_no: int, by: String) -> void:
	if cur_match:
		cur_match.show_marker(pos, clear, round_no, by)


# --- RPCs: abilities (host -> clients) -------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_effect(spec: Dictionary) -> void:
	if cur_match:
		cur_match.apply_effect(spec)


@rpc("authority", "call_remote", "reliable")
func _rpc_effect_event(id: int, event: String, data: Variant) -> void:
	if cur_match:
		cur_match.world.apply_event(id, event, data)


@rpc("authority", "call_remote", "reliable")
func _rpc_status(effect: String, dur: float, mag: float) -> void:
	if cur_match and cur_match.human:
		cur_match.human.status.apply(effect, dur, mag)


@rpc("authority", "call_remote", "reliable")
func _rpc_impulse(kind: String, vec: Vector3, dur: float) -> void:
	if cur_match and cur_match.human:
		cur_match.human.apply_impulse(kind, vec, dur)


@rpc("authority", "call_remote", "reliable")
func _rpc_ult_weapon(id: String) -> void:
	if cur_match and cur_match.human:
		cur_match.human.equip_ult_weapon(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_revive(xform: Transform3D, primary: String, sidearm: String) -> void:
	if cur_match and cur_match.human:
		cur_match.human_stats.alive = true
		cur_match.human.match_spawn(xform, primary, sidearm, 0)
