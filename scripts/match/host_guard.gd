class_name HostGuard
extends RefCounted
## Host-side checks on what friends' phones send: movement speed, request floods, and lag
## compensation (checking a shot against where everyone was on the shooter's screen).

var m: MatchManager

const MAX_REMOTE_SPEED := 9.0     # m/s a friend may move on foot (run 6.75, x1.15 Boost, plus slack)
var last_move: Dictionary = {}  # peer -> [pos, msec] of the last accepted position
var move_rejects := 0            # stats for tests


## A friend's phone reports where they are. The host only accepts walking-speed movement, unless an
## ability or a respawn just moved them (dash, teleports, Highglide...). A position that jumps further
## is ignored and the phone is put back where the host last had it.
func move_ok(peer: int, b: BotCombatant, pos: Vector3) -> bool:
	var now := Time.get_ticks_msec()
	var last: Array = last_move.get(peer, [])
	var free := int(b.get_meta("move_free_until", 0)) > now
	if last.is_empty() or free:
		last_move[peer] = [pos, now]
		return true
	var dt := maxf((now - int(last[1])) / 1000.0, 0.03)
	var flat := Vector2(pos.x - last[0].x, pos.z - last[0].z).length()
	if flat <= MAX_REMOTE_SPEED * dt * 1.5 + 1.0:
		last_move[peer] = [pos, now]
		return true
	move_rejects += 1
	Net.send_impulse(peer, "teleport", last[0], 0.0)
	return false


## Host: positions of every body over the last ~0.6 s, for checking friends' shots where they saw them.
var history: Array = []    # [{t: msec, p: {id: [pos, yaw]}}], oldest first


var _clock_ms := 0.0   # game clock for the history (same as real time in play, steady in tests)


func record(dt: float) -> void:
	_clock_ms += dt * 1000.0
	if m.net_mode != "host" and not record_always:
		return
	var snap := {}
	for s in m.stats:
		var b: Node3D = m.bodies[s.id]
		snap[s.id] = [b.global_position, b.global_rotation.y]
	history.append({"t": _clock_ms, "p": snap})
	while history.size() > 40:
		history.pop_front()


var record_always := false   # tests: record even offline


## Runs `f` with every body except the shooter moved back to where it was `ms` ago.
func with_rewind(shooter_id: int, ms: int, f: Callable) -> Variant:
	if ms <= 0 or history.is_empty():
		return f.call()
	var want := _clock_ms - ms
	var snap: Dictionary = history[0].p
	for h in history:
		if float(h.t) <= want:
			snap = h.p
		else:
			break
	var saved := {}
	for id in snap:
		if int(id) == shooter_id or not m.bodies.has(id):
			continue
		var b: Node3D = m.bodies[id]
		saved[id] = [b.global_position, b.global_rotation.y]
		b.global_position = snap[id][0]
		b.global_rotation.y = snap[id][1]
		_refresh_hitboxes(b)
	var out: Variant = f.call()
	for id in saved:
		var b: Node3D = m.bodies[id]
		b.global_position = saved[id][0]
		b.global_rotation.y = saved[id][1]
		_refresh_hitboxes(b)
	return out


## Moving a node only reaches the physics engine at the next frame: push the hitboxes there now so
## an immediate raycast sees them where we put them.
static func _refresh_hitboxes(b: Node3D) -> void:
	b.force_update_transform()
	for hb in b.find_children("*", "Hitbox", true, false):
		var a := hb as Area3D
		a.force_update_transform()
		PhysicsServer3D.area_set_transform(a.get_rid(), a.global_transform)


var _rate: Dictionary = {}   # "peer:kind" -> msec of the last accepted request


## Simple flood guard for requests from friends' phones.
func rate_ok(peer: int, kind: String, gap_ms: int) -> bool:
	var key := "%d:%s" % [peer, kind]
	var now := Time.get_ticks_msec()
	if now - int(_rate.get(key, -99999)) < gap_ms:
		return false
	_rate[key] = now
	return true
