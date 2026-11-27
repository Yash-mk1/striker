class_name AbilityWorld
extends Node3D
## Runs every agent ability in a scene (match or Training).
## activate() is called on the authority (offline / host); it checks the kit,
## spends the charge and spawns effects. Every effect is described by a "spec"
## dictionary so the host can send it to clients, which spawn the same visuals
## (and collision for smokes/walls) without any gameplay logic.

signal effect_spawned(spec: Dictionary)
signal effect_event(id: int, event: String, data: Variant)

const MASK_SMOKE := 32      # physics layer 6: blocks vision rays only

static var current: AbilityWorld   # the active scene's ability world (used by weapons for on-kill effects)

var host: Node              # MatchManager or Training scene: ability_bodies(), body_by_id(), dead_allies_of()
var authority := true
var effects: Dictionary = {}   # id -> node
var _next_id := 1


func _ready() -> void:
	current = self


# =============================================================================
# Activation (authority)
# =============================================================================

## Where a Barrier Orb would go (also drives the hologram preview): in front of the caster, and
## snapped flush across a nearby entrance when it faces one. Returns {pos, yaw, snapped}.
func wall_placement(from: Vector3, dir: Vector3, p: Dictionary) -> Dictionary:
	var fwd := Vector3(dir.x, 0, dir.z).normalized()
	var pos := from + fwd * float(p.get("distance", 4.0))
	pos = Vector3(pos.x, 0.0, pos.z)
	if snap_enabled():
		var sn := FoundryMap.snap_to_entrance(pos, fwd, true)
		if sn.snapped:
			return {"pos": sn.pos, "yaw": sn.yaw, "snapped": true}
	return {"pos": pos, "yaw": atan2(fwd.x, fwd.z), "snapped": false}


## Entrance snapping only exists on the Foundry map.
func snap_enabled() -> bool:
	return host != null and host.get("map") is FoundryMap


## aim: {origin: Vector3, dir: Vector3, targets: Array[Vector3] (map abilities)}
func activate(caster: Node3D, slot: String, aim: Dictionary) -> bool:
	var kit: AbilityKit = caster.kit
	if kit == null or not caster.health.alive or caster.interacting or not caster.status.can_act():
		return false
	# Owl Drone: pressing the ability again while flying fires the dart.
	if slot == "C" and caster.get("drone") != null and is_instance_valid(caster.drone):
		caster.drone.fire_dart()
		return true
	var ab := kit.ability(slot)
	# Before the round starts only a few setup abilities work (Barrier Orb, Updraft, Trademark).
	if not pre_round_allowed(ab):
		return false
	# Trademark: pressing it again near your placed trap picks it back up (charge returned).
	if str(ab.get("type", "")) == "trap" and _live_trap(caster) != null:
		return _pick_up_trap(caster, slot)
	if not kit.can_use(slot):
		return false
	var p: Dictionary = ab.get("params", {})
	var origin: Vector3 = aim.get("origin", caster.eye_position())
	var dir: Vector3 = (aim.get("dir", -caster.global_transform.basis.z) as Vector3).normalized()
	var team: int = caster.team
	var cid := _cid(caster)
	match str(ab.get("type", "")):
		"throw_smoke":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "smoke", "radius": p.radius, "duration": p.duration})
		"beacon":
			kit.consume(slot)
			_throw(origin, dir * 0.6, {"speed": p.speed_throw, "gravity": p.gravity}, team, cid,
				{"kind": "beacon", "radius": p.radius, "duration": p.duration, "team": team,
				 "fire_rate": p.fire_rate, "speed": p.speed})
		"molly":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "area", "style": "fire", "radius": p.radius,
				"duration": p.duration, "dps": p.dps, "team": team, "caster": cid, "label": ab.name,
				"heal_caster": p.get("heal_caster", 0.0)})
		"slow_orb":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "slow", "radius": p.radius, "duration": p.duration, "slow": p.slow})
		"shock_bolt":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "shock", "radius": p.radius, "damage": p.damage,
				"team": team, "caster": cid, "label": ab.name})
		"recon_bolt":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "pulse", "radius": p.radius, "pulses": p.pulses,
				"interval": p.interval, "reveal": p.reveal, "team": team})
		"map_smoke":
			var targets: Array = aim.get("targets", [])
			if targets.is_empty():
				return false
			for t in targets:
				if not kit.can_use(slot):
					break
				kit.consume(slot)
				var tp: Vector3 = t
				if Vector2(tp.x - caster.global_position.x, tp.z - caster.global_position.z).length() > float(p.range):
					var flat := Vector3(tp.x - caster.global_position.x, 0, tp.z - caster.global_position.z).normalized()
					tp = caster.global_position + flat * float(p.range)
				var smoke_pos := Vector3(tp.x, 0.0, tp.z)
				if snap_enabled() and float(p.radius) >= 3.5:
					smoke_pos = FoundryMap.snap_to_entrance(smoke_pos).pos
				spawn({"kind": "smoke", "pos": smoke_pos, "radius": p.radius, "duration": p.duration})
		"orbital":
			var targets2: Array = aim.get("targets", [])
			if targets2.is_empty():
				return false
			kit.consume(slot)
			var op: Vector3 = targets2[0]
			spawn({"kind": "area", "style": "orbital", "pos": Vector3(op.x, 0.0, op.z), "radius": p.radius,
				"duration": p.duration, "delay": p.delay, "dps": p.dps, "team": team, "caster": cid, "label": ab.name})
		"updraft":
			kit.consume(slot)
			caster.apply_impulse("up", Vector3.UP * float(p.velocity), 0.0)
			Sfx.play_at("jump", caster.global_position, 2.0, 0.7)
		"dash":
			kit.consume(slot)
			var mv: Vector3 = caster.move_direction()
			if mv.length() < 0.1:
				mv = Vector3(dir.x, 0, dir.z)
			mv = mv.normalized()
			caster.apply_impulse("dash", mv * float(p.distance) / float(p.duration), float(p.duration))
			Sfx.play_at("shot_knife", caster.global_position, 4.0, 0.6)
		"blade_storm":
			kit.consume(slot)
			caster.equip_ult_weapon(str(p.weapon))
		"ability_weapon":
			# Headhunter: equipping is free; each shot spends one charge. Press again to holster.
			var held: String = caster.ult_weapon_id()
			if held == str(p.weapon):
				caster.unequip_ult_weapon()
				return true
			if held != "" and GameData.weapon(held).get("category", "") == "Ultimate":
				return false   # don't throw away a held ultimate weapon
			caster.equip_ult_weapon(str(p.weapon))
		"fire_wall":
			kit.consume(slot)
			var fdir := Vector3(dir.x, 0, dir.z).normalized()
			var start := caster.global_position + fdir * 1.2
			var length := float(p.length)
			var q := PhysicsRayQueryParameters3D.create(start + Vector3.UP * 0.5, start + Vector3.UP * 0.5 + fdir * length, 1)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if not hit.is_empty():
				length = maxf(start.distance_to(hit.position) - 0.3, 1.5)
			spawn({"kind": "firewall", "pos": Vector3(start.x, 0.0, start.z), "yaw": atan2(fdir.x, fdir.z), "length": length,
				"height": p.height, "duration": p.duration, "dps": p.dps, "heal": p.heal_caster, "team": team, "caster": cid, "label": ab.name})
		"curveball":
			kit.consume(slot)
			var right := dir.cross(Vector3.UP).normalized()
			# Curve direction from the left/right button (aim "side"); bots may leave it out.
			var side := float(aim.get("side", 0.0))
			if side == 0.0:
				var mv2: Vector3 = caster.move_direction()
				side = -1.0 if mv2.dot(right) < -0.2 else 1.0
			side = signf(side)
			spawn({"kind": "curveball", "pos": origin + dir * 0.6, "vel": dir * float(p.speed), "side": side,
				"pop": p.pop_time, "curve": p.curve_deg, "blind": p.blind, "range": p.range, "team": team, "caster": cid})
		"run_it_back":
			kit.consume(slot)
			_run_it_back(caster, float(p.duration))
		"teleport_short":
			var dest := _aim_ground(origin, dir, float(p.range))
			if dest == Vector3.INF:
				return false
			kit.consume(slot)
			_teleport(caster, dest, p)
		"teleport_global":
			var tg: Array = aim.get("targets", [])
			if tg.is_empty():
				return false
			var gd := _ground_at(tg[0])
			if gd == Vector3.INF:
				return false
			kit.consume(slot)
			_teleport(caster, gd, p)
		"paranoia":
			kit.consume(slot)
			spawn({"kind": "paranoia", "pos": origin, "dir": dir, "range": p.range, "width": p.width, "speed": p.speed,
				"nearsight": p.nearsight, "team": team, "caster": cid})
		"aftershock":
			var wall := _wall_hit(origin, dir, float(p.reach))
			if wall.is_empty():
				return false
			kit.consume(slot)
			spawn({"kind": "aftershock", "pos": wall.position, "center": wall.position + dir * float(p.depth),
				"radius": p.radius, "delay": p.delay, "bursts": p.bursts, "interval": p.interval, "damage": p.damage,
				"team": team, "caster": cid, "label": ab.name})
		"flashpoint":
			# Needs a wall: the charge sticks to the near face and bursts out of the FAR face.
			var through := wall_through(origin, dir, float(p.reach), float(p.get("max_thickness", 4.0)))
			if through.is_empty():
				return false
			kit.consume(slot)
			spawn({"kind": "flash_charge", "pos": through.near, "normal": through.near_normal,
				"far": through.far, "far_normal": through.far_normal, "burst": through.far + dir * float(p.beyond),
				"delay": p.delay, "blind": p.blind, "range": p.range, "team": team, "caster": cid})
		"fault_line", "rolling_thunder":
			kit.consume(slot)
			var hdir := Vector3(dir.x, 0, dir.z).normalized()
			spawn({"kind": "quake", "pos": Vector3(caster.global_position.x, 0.0, caster.global_position.z), "dir": hdir,
				"length": p.length, "width": p.get("width", 0.0), "angle": p.get("angle", 0.0), "delay": p.delay,
				"concuss": p.concuss, "knockup": p.get("knockup", 0.0), "team": team, "caster": cid})
		"trap":
			kit.consume(slot)
			var tdir := Vector3(dir.x, 0, dir.z).normalized()
			var tp2 := caster.global_position + tdir * 1.0
			var trap_node := spawn({"kind": "trap", "pos": Vector3(tp2.x, 0.0, tp2.z), "detect": p.detect_radius, "arm": p.arm_time,
				"slow": p.slow, "slow_radius": p.slow_radius, "slow_duration": p.slow_duration, "health": p.health,
				"reveal": p.reveal, "team": team, "caster": cid})
			caster.set_meta("trap", trap_node)
		"rendezvous":
			# The anchor is an object on the floor: teleport to it from anywhere within range.
			# Stand next to it and press again to pick it up (then place it somewhere else).
			var anchor := anchor_of(caster)
			if anchor == null:
				var a := spawn({"kind": "anchor", "pos": Vector3(caster.global_position.x, 0.0, caster.global_position.z),
					"team": team, "caster": cid, "range": p.range})
				caster.set_meta("anchor", a)
				return true
			var dist := Vector2(anchor.global_position.x - caster.global_position.x,
				anchor.global_position.z - caster.global_position.z).length()
			if dist <= ANCHOR_PICKUP_RANGE:
				caster.remove_meta("anchor")
				anchor.finish()
				Sfx.play_at("equip", caster.global_position, 0.0, 1.1)
				return true
			if dist > float(p.range):
				return false   # out of range: can't teleport
			if not kit.can_use(slot):
				return false
			kit.consume(slot)
			_teleport(caster, anchor.global_position + Vector3(0, 0.05, 0), p)
		"drone":
			kit.consume(slot)
			var d := spawn({"kind": "drone", "pos": origin + dir * 0.7, "yaw": atan2(-dir.x, -dir.z),
				"duration": p.duration, "speed": p.speed, "health": p.health, "reveal": p.reveal,
				"team": team, "caster": cid})
			caster.drone = d
		"hunters_fury":
			kit.consume(slot)
			_hunters_fury(caster, p, ab.name)
		"barrier":
			kit.consume(slot)
			var wp := wall_placement(caster.global_position, dir, p)
			spawn({"kind": "wall", "pos": wp.pos, "yaw": wp.yaw,
				"segments": p.segments, "seg_w": p.segment_width, "height": p.height, "health": p.health,
				"fortified": p.fortified_health, "fortify_delay": p.fortify_delay, "duration": p.duration})
		"heal":
			var target := _ally_in_crosshair(caster, origin, dir, float(p.range))
			var dur := float(p.duration)
			if target:
				if target.health.health >= target.health.max_health:
					return false
				kit.consume(slot)
				target.status.apply("heal", dur, float(p.ally) / dur, caster)
				_notify_status(target, "heal", dur, float(p.ally) / dur)
			else:
				if caster.health.health >= caster.health.max_health:
					return false
				kit.consume(slot)
				caster.status.apply("heal", dur, float(p.self) / dur, caster)
				_notify_status(caster, "heal", dur, float(p.self) / dur)
			Sfx.play_at("spike_defuse", caster.global_position, -6.0, 1.6)
		"revive":
			var dead: Node3D = _dead_ally_in_front(caster, origin, dir, float(p.range))
			if dead == null:
				return false
			kit.consume(slot)
			host.revive_body(dead, caster)
		_:
			return false
	return true


func _cid(body: Node) -> int:
	if "stats" in body and body.stats:
		return body.stats.id
	return -1


func _throw(origin: Vector3, dir: Vector3, p: Dictionary, team: int, cid: int, payload: Dictionary) -> void:
	var speed := float(p.get("speed", 15.0))
	spawn({"kind": "projectile", "pos": origin + dir * 0.4, "vel": dir.normalized() * speed,
		"gravity": float(p.get("gravity", 9.0)), "bounces": int(p.get("bounces", 0)), "team": team,
		"caster": cid, "payload": payload})


func _is_enemy(a: Node, b: Node) -> bool:
	if a == b:
		return false
	var ta: int = a.team if "team" in a else -1
	var tb: int = b.team if "team" in b else -1
	if ta < 0 or tb < 0:
		return true
	return ta != tb


func _bodies() -> Array:
	return host.ability_bodies() if host else []


func _ally_in_crosshair(caster: Node3D, origin: Vector3, dir: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_ang := 9.0
	for b in _bodies():
		if b == caster or _is_enemy(caster, b) or not b.health.alive:
			continue
		var to: Vector3 = b.global_position + Vector3(0, 1.2, 0) - origin
		if to.length() > reach:
			continue
		var ang := rad_to_deg(dir.angle_to(to.normalized()))
		if ang < best_ang and _clear_line(origin, b.global_position + Vector3(0, 1.2, 0)):
			best_ang = ang
			best = b
	return best


func _dead_ally_in_front(caster: Node3D, origin: Vector3, dir: Vector3, reach: float) -> Node3D:
	var best: Node3D = null
	var best_ang := 30.0
	for b in host.dead_allies_of(caster):
		var to: Vector3 = b.global_position + Vector3(0, 0.3, 0) - origin
		if to.length() > reach:
			continue
		var ang := rad_to_deg(dir.angle_to(to.normalized()))
		if ang < best_ang:
			best_ang = ang
			best = b
	return best


func _clear_line(a: Vector3, b: Vector3, extra_mask := 0) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b, 1 | extra_mask)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _notify_status(body: Node, effect: String, dur: float, mag: float) -> void:
	if "stats" in body and body.stats and not body.stats.is_bot and Net.is_host():
		Net.send_status(body.stats.peer, effect, dur, mag)


func _hunters_fury(caster: Node3D, p: Dictionary, label: String) -> void:
	for i in int(p.beams):
		if i > 0:
			await get_tree().create_timer(float(p.interval)).timeout
		if not is_instance_valid(caster) or not caster.health.alive:
			return
		var origin: Vector3 = caster.eye_position()
		var dir: Vector3 = caster.aim_direction()
		var end := origin + dir * float(p.range)
		spawn({"kind": "beam", "from": origin, "to": end})
		for b in _bodies():
			if not _is_enemy(caster, b) or not b.health.alive:
				continue
			var c: Vector3 = b.global_position + Vector3(0, 1.0, 0)
			var t := (c - origin).dot(dir)
			if t < 0.0 or t > float(p.range):
				continue
			var closest := origin + dir * t
			if closest.distance_to(c) <= float(p.width) * 0.5 + 0.35:
				b.health.take_hit({"amount": int(p.damage), "zone": "body", "attacker": caster.display_name,
					"attacker_node": caster, "weapon": label, "from": origin})
				b.status.apply("revealed", float(p.reveal))


# --- Batch 2 helpers ------------------------------------------------------------------

## Flash physics: everyone who can see the burst is blinded, longest when looking
## straight at it, shorter from the side, almost nothing when facing away.
## Walls and smokes block it. Nobody is immune: the thrower and teammates too.
func flash_pop(pos: Vector3, blind_max: float, reach: float, thrower: Node) -> void:
	spawn({"kind": "flash", "pos": pos})
	if not authority:
		return
	for b in _bodies():
		# Anyone looking at it is blinded, including the thrower and teammates.
		if not b.health.alive:
			continue
		var eye: Vector3 = b.eye_position()
		var d := eye.distance_to(pos)
		if d > reach or not _clear_line(pos, eye, MASK_SMOKE):
			continue
		var dur := flash_duration(b.look_direction(), (pos - eye).normalized(), d, blind_max, reach)
		if dur <= 0.0:
			continue
		b.status.apply("blind", dur, 1.0)
		_notify_status(b, "blind", dur, 1.0)


## Blind time from the angle between where you look and where the flash is.
static func flash_duration(look: Vector3, to_flash: Vector3, dist: float, blind_max: float, reach: float) -> float:
	var dot := look.normalized().dot(to_flash)
	var dur := 0.0
	if dot > 0.5:
		dur = blind_max            # looking at it (within ~60 degrees)
	elif dot > 0.0:
		dur = blind_max * 0.55     # in your side vision
	elif dot > -0.3:
		dur = 0.25                 # edge of vision: a quick white-out
	else:
		return 0.0                 # facing away
	return dur * clampf(1.15 - dist / reach * 0.5, 0.6, 1.0)


## Three-phase teleport: wind-up (vulnerable, can't shoot) -> transit (untouchable,
## invisible) -> arrival (vulnerable again, still can't shoot). Durations from data.
func _teleport(caster: Node3D, dest: Vector3, p: Dictionary) -> void:
	var windup := float(p.get("windup", 0.5))
	var transit := float(p.get("transit", 0.4))
	var recover := float(p.get("recover", 0.3))
	var total := windup + transit + recover
	caster.status.apply("channel", total)
	_notify_status(caster, "channel", total, 1.0)
	spawn({"kind": "marker", "pos": dest, "duration": windup + transit, "team": caster.team})
	var epoch := _epoch
	Sfx.play_at("equip", caster.global_position, 2.0, 0.6)
	await get_tree().create_timer(windup).timeout
	if not is_instance_valid(caster) or not caster.health.alive or epoch != _epoch:
		return
	caster.set_intangible(true)
	await get_tree().create_timer(transit).timeout
	if not is_instance_valid(caster) or epoch != _epoch:
		return
	caster.teleport_to(dest)
	caster.set_intangible(false)
	Sfx.play_at("land", dest, 2.0, 0.7)


func _run_it_back(caster: Node3D, duration: float) -> void:
	var home := caster.global_position
	var marker := spawn({"kind": "marker", "pos": home, "duration": duration, "team": caster.team, "style": "fire"})
	var state := {"done": false, "marker_id": int(marker.spec.id) if marker else -1}
	var go_home := func(_info := {}):
		if state.done or not is_instance_valid(caster):
			return
		state.done = true
		caster.health.death_guard = Callable()
		caster.teleport_to(home)
		caster.health.health = caster.health.max_health
		caster.health.changed.emit(caster.health.health, caster.health.armor)
		caster.status.clear()
		var mk: Node = effects.get(state.marker_id)
		if mk != null and is_instance_valid(mk):
			mk.finish()
		if "stats" in caster and caster.stats and not caster.stats.is_bot and Net.is_host():
			Net.send_damage(caster.stats.peer, caster.health.health, caster.health.armor, {})
		Sfx.play_at("spike_plant", home, 0.0, 1.6)
	caster.health.death_guard = go_home
	var epoch := _epoch
	await get_tree().create_timer(duration).timeout
	if is_instance_valid(caster) and caster.health.alive and epoch == _epoch:
		go_home.call()


## Point on the floor where the aim lands (or the farthest reachable point), for short teleports.
func _aim_ground(origin: Vector3, dir: Vector3, reach: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var p: Vector3 = (hit.position - dir * 0.6) if not hit.is_empty() else origin + dir * reach
	return _ground_at(p)


## Floor height below `p` if it is open floor (not on top of a wall).
func _ground_at(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 6.0, p.z), Vector3(p.x, -2.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.position.y > 1.3:
		return Vector3.INF
	return hit.position + Vector3(0, 0.05, 0)


func _wall_hit(origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


## True if this ability may be used now (only "pre_round" abilities work in the buy phase).
func pre_round_allowed(ab: Dictionary) -> bool:
	if host == null or not host.has_method("abilities_locked") or not host.abilities_locked():
		return true
	return bool(ab.get("pre_round", false))


const TRAP_PICKUP_RANGE := 5.0
const ANCHOR_PICKUP_RANGE := 2.0


## Chamber's anchor for this body (works on the host and on clients).
func anchor_of(body: Node) -> Node3D:
	if body.has_meta("anchor"):
		var raw: Variant = body.get_meta("anchor")
		if is_instance_valid(raw) and not (raw as Node).is_queued_for_deletion():
			return raw
		body.remove_meta("anchor")
	var cid := _cid(body)
	for e in effects.values():
		if e is Anchor and is_instance_valid(e) and not e.is_queued_for_deletion() and int(e.spec.get("caster", -99)) == cid:
			return e
	return null


## A wall in front within `reach`: where the aim hits it (near face) and where the same
## line comes out the other side (far face). Empty if no wall or it's thicker than `max_thick`.
func wall_through(origin: Vector3, dir: Vector3, reach: float, max_thick: float) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, Ballistics.MASK_WORLD))
	if hit.is_empty():
		return {}
	var near: Vector3 = hit.position
	# Walk back from beyond the wall toward it: the first surface met is the far face.
	var back := space.intersect_ray(PhysicsRayQueryParameters3D.create(near + dir * max_thick, near + dir * 0.02, Ballistics.MASK_WORLD))
	if back.is_empty():
		return {}
	var far: Vector3 = back.position
	# Make sure the far side is open space (not the inside of another block).
	var probe := space.intersect_ray(PhysicsRayQueryParameters3D.create(far + dir * 0.05, far + dir * 1.5, Ballistics.MASK_WORLD))
	if not probe.is_empty() and (probe.position as Vector3).distance_to(far) < 0.5:
		return {}
	return {"near": near, "near_normal": hit.normal, "far": far, "far_normal": back.normal}
const TOUCH_MARGIN := 0.6       # how close counts as touching Phoenix's fire (body radius + a little)
const FIRE_HEAL_LINGER := 3.0   # seconds the heal keeps going after the last touch


## Phoenix touched his own fire: heal over time, refreshed while touching, lasting a bit after.
static func start_fire_heal(w: AbilityWorld, body: Node3D, rate: float) -> void:
	if not w.authority or body.health.health >= body.health.max_health:
		return
	if body.status.has("heal") and body.status.time_left("heal") > FIRE_HEAL_LINGER - 0.3:
		return   # already refreshed this moment; avoid spamming the network
	body.status.apply("heal", FIRE_HEAL_LINGER, rate, body)
	w._notify_status(body, "heal", FIRE_HEAL_LINGER, rate)


func _live_trap(caster: Node) -> Node3D:
	if not caster.has_meta("trap"):
		return null
	var raw: Variant = caster.get_meta("trap")
	if not is_instance_valid(raw):   # destroyed or triggered: freed, nothing to pick up
		caster.remove_meta("trap")
		return null
	var t: Node3D = raw
	if t.is_queued_for_deletion():
		caster.remove_meta("trap")
		return null
	return t


## Picks a placed (not destroyed, not triggered) trap back up and returns its charge.
func _pick_up_trap(caster: Node3D, slot: String) -> bool:
	var t := _live_trap(caster)
	if t == null or t.global_position.distance_to(caster.global_position) > TRAP_PICKUP_RANGE:
		return false
	var kit: AbilityKit = caster.kit
	kit.charges[slot] = mini(int(kit.charges[slot]) + 1, kit.max_charges(slot))
	caster.remove_meta("trap")
	Sfx.play_at("equip", t.global_position, 0.0, 1.2)
	t.finish()
	return true


## Tour De Force: a kill leaves a slowing field where the target fell.
func on_kill_slow(pos: Vector3) -> void:
	if authority:
		spawn({"kind": "slow", "pos": Vector3(pos.x, 0.0, pos.z), "radius": 4.0, "duration": 4.0, "slow": 0.5})


func world_event_move(node: Node3D) -> void:
	if authority and node.get("spec"):
		effect_event.emit(int(node.spec.id), "move", node.global_position)


## Called by the Training/match code when a body dies with an active drone, etc.
func release_caster(caster: Node) -> void:
	if caster.get("drone") != null and is_instance_valid(caster.drone):
		caster.drone.finish()


# =============================================================================
# Spawning (authority + clients)
# =============================================================================

func spawn(spec: Dictionary) -> Node3D:
	if not spec.has("id"):
		spec["id"] = _next_id
		_next_id += 1
	var node: Node3D
	match str(spec.kind):
		"smoke": node = SmokeCloud.new()
		"area": node = AreaZone.new()
		"slow": node = SlowField.new()
		"beacon": node = Beacon.new()
		"wall": node = Barrier.new()
		"projectile": node = Projectile.new()
		"shock": node = ShockBlast.new()
		"pulse": node = ReconPulse.new()
		"beam": node = Beam.new()
		"drone": node = Drone.new()
		"firewall": node = FireWall.new()
		"curveball": node = Curveball.new()
		"flash": node = FlashBurst.new()
		"flash_charge": node = FlashCharge.new()
		"paranoia": node = Paranoia.new()
		"aftershock": node = Aftershock.new()
		"quake": node = Quake.new()
		"trap": node = Trap.new()
		"anchor": node = Anchor.new()
		"marker": node = TeleportMarker.new()
		_: return null
	node.set("world", self)
	node.set("spec", spec)
	node.set("authority", authority)
	add_child(node)
	effects[int(spec.id)] = node
	node.tree_exited.connect(func(): effects.erase(int(spec.id)))
	if authority:
		effect_spawned.emit(_net_spec(spec))
	return node


func _net_spec(spec: Dictionary) -> Dictionary:
	return spec.duplicate(true)


## Clients: create the visual twin of a host effect.
func spawn_remote(spec: Dictionary) -> void:
	var a := authority
	authority = false
	spawn(spec)
	authority = a


func apply_event(id: int, event: String, data: Variant) -> void:
	var n: Node = effects.get(id)
	if n and n.has_method("on_event"):
		n.on_event(event, data)


var _epoch := 0   # bumped every round so in-flight teleports/Run It Back from last round stop


func clear_all() -> void:
	_epoch += 1
	for b in _bodies():
		if not is_instance_valid(b):
			continue
		if b.has_method("set_intangible") and b.get("intangible"):
			b.set_intangible(false)
		b.health.death_guard = Callable()
		b.health.invulnerable = false
		if b.has_meta("anchor"):
			b.remove_meta("anchor")
		if b.has_meta("trap"):
			b.remove_meta("trap")
	for id in effects.keys():
		var n: Node = effects[id]
		if is_instance_valid(n):
			n.queue_free()
	effects.clear()


## True if `pos` is inside any smoke (used for the in-smoke screen overlay).
func point_in_smoke(pos: Vector3) -> bool:
	for n in effects.values():
		if n is SmokeCloud and is_instance_valid(n) and n.global_position.distance_to(pos) < n.radius * 0.95:
			return true
	return false


func moving_effects() -> Array:
	var out := []
	for id in effects:
		var n: Node = effects[id]
		if n is Drone and is_instance_valid(n):
			out.append([id, n.global_position, n.rotation.y, n.rotation.x])
	return out


func apply_moving(data: Array) -> void:
	for e in data:
		var n: Node = effects.get(int(e[0]))
		if n is Drone:
			n.net_target(e[1], float(e[2]), float(e[3]))


## Bullets that hit a Barrier segment damage it (authority only).
static func damage_wall(res: Dictionary, amount: float) -> void:
	var col: Variant = res.get("collider", null)
	if col is Node and is_instance_valid(col) and (col as Node).has_meta("wall"):
		var w: Node = (col as Node).get_meta("wall")
		if is_instance_valid(w):
			w.damage_segment(int((col as Node).get_meta("wall_index")), amount)


static func mat_unshaded(color: Color, alpha := 1.0, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(color, alpha)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# =============================================================================
# Effect nodes
# =============================================================================

class Effect extends Node3D:
	var world: AbilityWorld
	var spec: Dictionary
	var authority := true
	var t := 0.0
	var duration := 1.0

	func _ready() -> void:
		if spec.has("pos"):
			global_position = spec.pos
		duration = float(spec.get("duration", 1.0))
		build()

	func build() -> void:
		pass

	func _physics_process(dt: float) -> void:
		t += dt
		step(dt)
		if t >= duration:
			finish()

	func step(_dt: float) -> void:
		pass

	func finish() -> void:
		if is_queued_for_deletion():
			return
		if authority:
			world.effect_event.emit(int(spec.id), "end", null)
		queue_free()

	func on_event(event: String, _data: Variant) -> void:
		if event == "end":
			queue_free()

	func bodies_in(radius: float, height := 2.5) -> Array:
		var out := []
		for b in world._bodies():
			if not b.health.alive:
				continue
			var d := Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length()
			if d <= radius and absf(b.global_position.y - global_position.y) < height:
				out.append(b)
		return out

	func caster() -> Node3D:
		var cid := int(spec.get("caster", -1))
		return world.host.body_by_id(cid) if world.host else null

	func enemy_of_team(b: Node) -> bool:
		var team := int(spec.get("team", -1))
		var tb: int = b.team if "team" in b else -1
		return team < 0 or tb < 0 or tb != team


class SmokeCloud extends Effect:
	var radius := 4.0
	var _mesh: MeshInstance3D
	var _body: StaticBody3D

	func build() -> void:
		radius = float(spec.radius)
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = radius
		sm.height = radius * 2.0
		sm.radial_segments = 20
		sm.rings = 10
		_mesh.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.52, 0.56, 0.62, 0.96)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 1.0
		mat.rim_enabled = true
		mat.rim = 0.4
		_mesh.material_override = mat
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.position.y = radius * 0.55
		_mesh.scale = Vector3(1, 0.85, 1) * 0.1
		add_child(_mesh)
		var tw := _mesh.create_tween()
		tw.tween_property(_mesh, "scale", Vector3(1, 0.85, 1), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		# Vision blocker (bots' line-of-sight rays); bullets and movement pass through.
		_body = StaticBody3D.new()
		_body.collision_layer = MASK_SMOKE
		_body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = radius * 0.95
		cs.shape = sh
		cs.position.y = radius * 0.55
		_body.add_child(cs)
		add_child(_body)
		Sfx.play_at("land", global_position, 2.0, 0.6)

	func step(_dt: float) -> void:
		if duration - t < 1.0:
			var k := clampf(duration - t, 0.0, 1.0)
			(_mesh.material_override as StandardMaterial3D).albedo_color.a = 0.96 * k
			if k < 0.4:
				_body.collision_layer = 0


class AreaZone extends Effect:
	var radius := 4.0
	var delay := 0.0
	var _tick := 0.0
	var _disc: MeshInstance3D
	var _parts: CPUParticles3D

	func build() -> void:
		radius = float(spec.radius)
		delay = float(spec.get("delay", 0.0))
		duration = delay + float(spec.duration)
		var orbital: bool = spec.get("style", "fire") == "orbital"
		var col := Color(1.0, 0.25, 0.2) if orbital else Color(1.0, 0.45, 0.12)
		_disc = MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = radius
		cm.bottom_radius = radius
		cm.height = 0.05
		cm.radial_segments = 28
		_disc.mesh = cm
		_disc.material_override = AbilityWorld.mat_unshaded(col, 0.35 if delay > 0.0 else 0.55, true)
		_disc.position.y = 0.04
		add_child(_disc)
		_parts = CPUParticles3D.new()
		_parts.amount = 40 if orbital else 28
		_parts.lifetime = 0.8
		_parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_parts.emission_sphere_radius = radius * 0.8
		_parts.direction = Vector3.UP
		_parts.spread = 15.0
		_parts.gravity = Vector3(0, 2.5, 0)
		_parts.initial_velocity_min = 0.5
		_parts.initial_velocity_max = 2.0
		var q := QuadMesh.new()
		q.size = Vector2(0.35, 0.35)
		_parts.mesh = q
		var pm := AbilityWorld.mat_unshaded(col.lightened(0.2), 0.8, true)
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_parts.material_override = pm
		_parts.emitting = delay <= 0.0
		_parts.scale = Vector3(1, 0.4, 1)
		add_child(_parts)
		if orbital:
			var ring := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = radius - 0.15
			tm.outer_radius = radius
			ring.mesh = tm
			ring.material_override = AbilityWorld.mat_unshaded(Color(1, 0.3, 0.2), 0.9, true)
			ring.position.y = 0.08
			add_child(ring)
		Sfx.play_at("spike_explode" if orbital else "land", global_position, -6.0 if orbital else 0.0, 1.4)

	func step(dt: float) -> void:
		if t < delay:
			return
		if not _parts.emitting:
			_parts.emitting = true
			(_disc.material_override as StandardMaterial3D).albedo_color.a = 0.55
		if not authority:
			return
		_tick -= dt
		if _tick > 0.0:
			return
		_tick = 0.25
		var c := caster()
		var heal := float(spec.get("heal_caster", 0.0))
		# Phoenix: just touching the edge of his flames starts a heal that keeps going.
		if heal > 0.0 and c != null and c.health.alive and c in bodies_in(radius + AbilityWorld.TOUCH_MARGIN):
			AbilityWorld.start_fire_heal(world, c, heal)
		for b in bodies_in(radius):
			if b == c and heal > 0.0:
				continue
			if not enemy_of_team(b):
				continue
			b.health.take_hit({"amount": maxi(1, int(round(float(spec.dps) * 0.25))), "zone": "body",
				"attacker": c.display_name if c else "Ability", "attacker_node": c,
				"weapon": spec.get("label", "Ability"), "from": global_position})


class SlowField extends Effect:
	func build() -> void:
		var r := float(spec.radius)
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = r
		cm.bottom_radius = r
		cm.height = 0.06
		cm.radial_segments = 28
		m.mesh = cm
		m.material_override = AbilityWorld.mat_unshaded(Color(0.55, 0.75, 1.0), 0.4, true)
		m.position.y = 0.04
		add_child(m)
		var spikes := CPUParticles3D.new()
		spikes.amount = 24
		spikes.lifetime = 1.2
		spikes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		spikes.emission_sphere_radius = r * 0.85
		spikes.gravity = Vector3.ZERO
		spikes.initial_velocity_max = 0.2
		var q := QuadMesh.new()
		q.size = Vector2(0.12, 0.3)
		spikes.mesh = q
		var pm := AbilityWorld.mat_unshaded(Color(0.75, 0.9, 1.0), 0.8, true)
		pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		spikes.material_override = pm
		spikes.scale = Vector3(1, 0.15, 1)
		add_child(spikes)

	func step(_dt: float) -> void:
		if not authority:
			return
		var owner_body := caster() if spec.has("caster") else null
		for b in bodies_in(float(spec.radius)):
			if spec.has("team") and (not enemy_of_team(b) or b == owner_body):
				continue   # e.g. Chamber's trap only slows enemies
			b.status.apply("slow", 0.3, float(spec.slow))
			world._notify_status(b, "slow", 0.3, float(spec.slow))


class Beacon extends Effect:
	func build() -> void:
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.09
		cm.height = 0.8
		pole.mesh = cm
		pole.material_override = AbilityWorld.mat_unshaded(Color(0.3, 1.0, 0.6), 1.0)
		pole.position.y = 0.4
		add_child(pole)
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = float(spec.radius) - 0.1
		tm.outer_radius = float(spec.radius)
		ring.mesh = tm
		ring.material_override = AbilityWorld.mat_unshaded(Color(0.3, 1.0, 0.6), 0.6, true)
		ring.position.y = 0.05
		add_child(ring)

	func step(_dt: float) -> void:
		if not authority:
			return
		for b in bodies_in(float(spec.radius)):
			if enemy_of_team(b):
				continue
			b.status.apply("stim", 0.4, float(spec.fire_rate))
			b.status.apply("stim_speed", 0.4, float(spec.speed))
			world._notify_status(b, "stim", 0.4, float(spec.fire_rate))
			world._notify_status(b, "stim_speed", 0.4, float(spec.speed))


class Barrier extends Effect:
	var segs: Array = []     # [{body, hp}]
	var _fortified := false
	var _mat: StandardMaterial3D

	func build() -> void:
		rotation.y = float(spec.yaw)
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(0.45, 0.85, 1.0, 0.55)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.emission_enabled = true
		_mat.emission = Color(0.3, 0.7, 1.0)
		_mat.emission_energy_multiplier = 0.6
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var n := int(spec.segments)
		var w := float(spec.seg_w)
		var h := float(spec.height)
		for i in n:
			var body := StaticBody3D.new()
			body.collision_layer = 1
			body.collision_mask = 0
			body.position = Vector3((i - (n - 1) * 0.5) * w, h * 0.5, 0)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(w + 0.04, h, 0.5)   # slight overlap: no gaps between segments
			cs.shape = bs
			body.add_child(cs)
			var mi := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = bs.size
			mi.mesh = bm
			mi.material_override = _mat
			body.add_child(mi)
			body.set_meta("wall", self)
			body.set_meta("wall_index", i)
			add_child(body)
			# Grow the visual only: scaling physics bodies is unreliable.
			mi.scale = Vector3(1, 0.05, 1)
			var tw := mi.create_tween()
			tw.tween_property(mi, "scale", Vector3.ONE, 0.5).set_delay(i * 0.06)
			segs.append({"body": body, "hp": float(spec.health)})
		Sfx.play_at("spike_plant", global_position, -2.0, 1.4)

	func step(_dt: float) -> void:
		if not _fortified and t >= float(spec.fortify_delay):
			_fortified = true
			_mat.albedo_color = Color(0.55, 0.9, 1.0, 0.8)
			for s in segs:
				s.hp = maxf(float(s.hp), float(spec.fortified))

	func damage_segment(index: int, amount: float) -> void:
		if not authority or index < 0 or index >= segs.size():
			return
		var s: Dictionary = segs[index]
		if s.body == null:
			return
		s.hp -= amount
		if s.hp <= 0.0:
			_break(index)
			world.effect_event.emit(int(spec.id), "break", index)

	func _break(index: int) -> void:
		var s: Dictionary = segs[index]
		if s.body and is_instance_valid(s.body):
			Effects.impact(world, s.body.global_position, Vector3.UP)
			s.body.queue_free()
		s.body = null
		Sfx.play_at("hit_head", global_position, 0.0, 0.5)

	func on_event(event: String, data: Variant) -> void:
		if event == "break":
			_break(int(data))
		else:
			super.on_event(event, data)


class Projectile extends Effect:
	var vel := Vector3.ZERO
	var bounces := 0

	func build() -> void:
		vel = spec.vel
		bounces = int(spec.bounces)
		duration = 4.0
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.08
		sm.height = 0.16
		m.mesh = sm
		var payload: Dictionary = spec.payload
		var col := Color(0.9, 0.9, 0.9)
		match str(payload.kind):
			"area": col = Color(1, 0.5, 0.2)
			"slow": col = Color(0.6, 0.8, 1.0)
			"shock": col = Color(0.5, 0.8, 1.0)
			"pulse": col = Color(1.0, 0.7, 0.3)
			"beacon": col = Color(0.3, 1.0, 0.6)
		m.material_override = AbilityWorld.mat_unshaded(col)
		add_child(m)

	func step(dt: float) -> void:
		var from := global_position
		vel.y -= float(spec.gravity) * dt
		var to := from + vel * dt
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			global_position = to
			return
		if bounces > 0:
			bounces -= 1
			vel = vel.bounce(hit.normal) * 0.5
			global_position = hit.position + hit.normal * 0.05
			return
		global_position = hit.position + hit.normal * 0.05
		_land()

	func finish() -> void:
		_land()

	func _land() -> void:
		if is_queued_for_deletion():
			return
		if authority:
			var payload: Dictionary = (spec.payload as Dictionary).duplicate(true)
			payload["pos"] = Vector3(global_position.x, maxf(global_position.y - 0.05, 0.0), global_position.z)
			if str(payload.get("kind", "")) == "smoke" and float(payload.get("radius", 0.0)) >= 3.5 and world.snap_enabled():
				var sp := FoundryMap.snap_to_entrance(payload["pos"])
				payload["pos"] = Vector3(sp.pos.x, payload["pos"].y, sp.pos.z)
			world.spawn(payload)
		queue_free()


class ShockBlast extends Effect:
	func build() -> void:
		duration = 0.5
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		m.mesh = sm
		var mat := AbilityWorld.mat_unshaded(Color(0.5, 0.8, 1.0), 0.7, true)
		m.material_override = mat
		add_child(m)
		var r := float(spec.radius)
		var tw := m.create_tween()
		tw.set_parallel(true)
		tw.tween_property(m, "scale", Vector3.ONE * r, 0.25)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.45)
		Sfx.play_at("shot_sniper", global_position, -4.0, 1.6)
		if not authority:
			return
		var c := caster()
		for b in bodies_in(r, 3.0):
			if not enemy_of_team(b):
				continue
			var d: float = b.global_position.distance_to(global_position)
			var dmg := int(round(float(spec.damage) * clampf(1.0 - d / r, 0.0, 1.0)))
			if dmg > 0 and world._clear_line(global_position + Vector3(0, 0.3, 0), b.global_position + Vector3(0, 1.0, 0)):
				b.health.take_hit({"amount": dmg, "zone": "body", "attacker": c.display_name if c else "Ability",
					"attacker_node": c, "weapon": spec.get("label", "Ability"), "from": global_position})


class ReconPulse extends Effect:
	var _next := 0.0
	var _left := 0

	func build() -> void:
		_left = int(spec.pulses)
		duration = float(spec.interval) * _left + 0.5
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.06
		cm.height = 0.6
		m.mesh = cm
		m.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.7, 0.3))
		m.position.y = 0.3
		add_child(m)

	func step(_dt: float) -> void:
		if _left <= 0 or t < _next:
			return
		_left -= 1
		_next = t + float(spec.interval)
		_ring()
		if not authority:
			return
		var r := float(spec.radius)
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b):
				continue
			var head: Vector3 = b.global_position + Vector3(0, 1.5, 0)
			if head.distance_to(global_position) <= r and world._clear_line(global_position + Vector3(0, 0.5, 0), head, MASK_SMOKE):
				b.status.apply("revealed", float(spec.reveal))

	func _ring() -> void:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.9
		tm.outer_radius = 1.0
		ring.mesh = tm
		var mat := AbilityWorld.mat_unshaded(Color(1.0, 0.7, 0.3), 0.8, true)
		ring.material_override = mat
		ring.position.y = 0.5
		add_child(ring)
		var tw := ring.create_tween()
		tw.set_parallel(true)
		tw.tween_property(ring, "scale", Vector3.ONE * float(spec.radius), 0.8)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)
		tw.chain().tween_callback(ring.queue_free)
		Sfx.play_at("spike_beep", global_position, 0.0, 0.6)


class Beam extends Effect:
	func build() -> void:
		duration = 0.6
		var from: Vector3 = spec.from
		var to: Vector3 = spec.to
		global_position = from
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.25, from.distance_to(to))
		m.mesh = bm
		var mat := AbilityWorld.mat_unshaded(Color(0.4, 0.8, 1.0), 0.85, true)
		m.material_override = mat
		add_child(m)
		m.look_at_from_position((from + to) * 0.5, to, Vector3.UP)
		var tw := m.create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.55)
		Sfx.play_at("shot_sniper", from, 2.0, 0.7)


class Drone extends Effect:
	var health: HealthComponent
	var team := -1
	var stats: CombatantStats = null
	var _hitbox: Hitbox
	var _net_pos := Vector3.INF
	var _net_yaw := 0.0
	var _net_pitch := 0.0

	func build() -> void:
		team = int(spec.get("team", -1))
		rotation.y = float(spec.get("yaw", 0.0))
		var body := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.18
		sm.height = 0.26
		body.mesh = sm
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(0.25, 0.27, 0.3)
		shell.metallic = 0.6
		body.material_override = shell
		add_child(body)
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.06
		em.height = 0.12
		eye.mesh = em
		eye.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.6, 0.2))
		eye.position = Vector3(0, 0, -0.16)
		add_child(eye)
		for s in [-1, 1]:
			var wing := MeshInstance3D.new()
			var wm := BoxMesh.new()
			wm.size = Vector3(0.34, 0.02, 0.12)
			wing.mesh = wm
			wing.material_override = shell
			wing.position = Vector3(s * 0.26, 0.02, 0)
			add_child(wing)
		health = HealthComponent.new()
		health.max_health = int(spec.get("health", 125))
		add_child(health)
		health.reset(0)
		health.died.connect(func(_i): finish())
		var shape := SphereShape3D.new()
		shape.radius = 0.3
		_hitbox = Hitbox.make("body", self, shape, Vector3.ZERO)
		add_child(_hitbox)

	func step(dt: float) -> void:
		var c := caster()
		if authority:
			if c == null or not c.health.alive:
				finish()
				return
			var dir: Vector3 = c.aim_direction()
			rotation.y = atan2(-dir.x, -dir.z)
			rotation.x = asin(clampf(dir.y, -0.9, 0.9))
			var to := global_position + dir * float(spec.speed) * dt
			var q := PhysicsRayQueryParameters3D.create(global_position, to + dir * 0.3, 1)
			if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				global_position = to
		elif _net_pos != Vector3.INF:
			global_position = global_position.lerp(_net_pos, clampf(dt * 15.0, 0.0, 1.0))
			rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(dt * 15.0, 0.0, 1.0))
			rotation.x = _net_pitch

	func net_target(pos: Vector3, yaw: float, pitch: float) -> void:
		_net_pos = pos
		_net_yaw = yaw
		_net_pitch = pitch

	func forward() -> Vector3:
		return -global_transform.basis.z

	func fire_dart() -> void:
		if not authority:
			return
		var from := global_position + forward() * 0.3
		var to := from + forward() * 60.0
		var q := PhysicsRayQueryParameters3D.create(from, to, Ballistics.BULLET_MASK, [_hitbox.get_rid()])
		q.collide_with_areas = true
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		var end: Vector3 = hit.position if not hit.is_empty() else to
		world.spawn({"kind": "beam", "from": from, "to": end})
		if not hit.is_empty() and hit.collider is Hitbox:
			var ent: Node = (hit.collider as Hitbox).entity
			if ent and "status" in ent and enemy_of_team(ent):
				ent.status.apply("revealed", float(spec.reveal))

	func finish() -> void:
		var c := caster()
		if c and c.get("drone") == self:
			c.drone = null
		super.finish()

	func on_event(event: String, data: Variant) -> void:
		if event == "end":
			var c := caster()
			if c and c.get("drone") == self:
				c.drone = null
		super.on_event(event, data)



# =============================================================================
# Batch 2 effects
# =============================================================================

class FireWall extends Effect:
	var _blockers: Array = []

	func build() -> void:
		rotation.y = float(spec.yaw)
		var length := float(spec.length)
		var n := maxi(int(ceil(length / 1.5)), 1)
		var col := Color(1.0, 0.38, 0.06)
		for i in n:
			var z := (i + 0.5) * length / n
			# Vision blocker (like smoke): bullets and movement pass.
			var b := StaticBody3D.new()
			b.collision_layer = MASK_SMOKE
			b.collision_mask = 0
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(0.8, float(spec.height), length / n + 0.05)
			cs.shape = bs
			b.add_child(cs)
			b.position = Vector3(0, float(spec.height) * 0.5, z)
			add_child(b)
			_blockers.append(b)
			var parts := CPUParticles3D.new()
			parts.amount = 14
			parts.lifetime = 0.9
			parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			parts.emission_box_extents = Vector3(0.3, 0.2, length / n * 0.5)
			parts.direction = Vector3.UP
			parts.spread = 10.0
			parts.gravity = Vector3(0, 3.0, 0)
			parts.initial_velocity_min = 1.0
			parts.initial_velocity_max = 2.4
			var qm := QuadMesh.new()
			qm.size = Vector2(0.6, 0.9)
			parts.mesh = qm
			var pm := AbilityWorld.mat_unshaded(col.lerp(Color(1.0, 0.75, 0.2), 0.3), 0.8)
			pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			parts.material_override = pm
			parts.position = Vector3(0, 0.2, z)
			add_child(parts)
			var glow := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, float(spec.height) * 0.8, length / n)
			glow.mesh = bm
			glow.material_override = AbilityWorld.mat_unshaded(col, 0.45)
			glow.position = Vector3(0, float(spec.height) * 0.4, z)
			add_child(glow)
		Sfx.play_at("land", global_position, 2.0, 1.5)

	var _tick := 0.0

	func step(dt: float) -> void:
		if duration - t < 0.6:
			for b in _blockers:
				b.collision_layer = 0
		if not authority:
			return
		_tick -= dt
		if _tick > 0.0:
			return
		_tick = 0.25
		var c := caster()
		var fwd := global_transform.basis.z
		for b in world._bodies():
			if not b.health.alive:
				continue
			var rel: Vector3 = b.global_position - global_position
			var along := rel.dot(fwd)
			if along < -0.5 or along > float(spec.length) + 0.5:
				continue
			var side := (rel - fwd * along)
			side.y = 0.0
			if b == c:
				# Touching the wall (not just standing inside it) starts Phoenix's heal.
				if side.length() <= 0.4 + AbilityWorld.TOUCH_MARGIN and float(spec.heal) > 0.0:
					AbilityWorld.start_fire_heal(world, b, float(spec.heal))
				continue
			if side.length() > 1.1:
				continue
			if enemy_of_team(b):
				b.health.take_hit({"amount": maxi(1, int(round(float(spec.dps) * 0.25))), "zone": "body",
					"attacker": c.display_name if c else "Ability", "attacker_node": c, "weapon": spec.get("label", "Blaze"),
					"from": global_position})


class Curveball extends Effect:
	var vel := Vector3.ZERO
	var _orb: MeshInstance3D

	func build() -> void:
		vel = spec.vel
		duration = float(spec.pop) + 0.05
		_orb = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		_orb.mesh = sm
		_orb.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.8, 0.4))
		add_child(_orb)

	func step(dt: float) -> void:
		# Curve sideways over its short flight, then pop.
		var rate := deg_to_rad(float(spec.curve)) / maxf(float(spec.pop), 0.05) * float(spec.side)
		vel = vel.rotated(Vector3.UP, -rate * dt)
		var to := global_position + vel * dt
		var q := PhysicsRayQueryParameters3D.create(global_position, to, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			global_position = hit.position + hit.normal * 0.15
			finish()
			return
		global_position = to

	func finish() -> void:
		if is_queued_for_deletion():
			return
		if authority:
			world.flash_pop(global_position, float(spec.blind), float(spec.range), caster())
		queue_free()


class FlashBurst extends Effect:
	func build() -> void:
		duration = 0.35
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		m.mesh = sm
		var mat := AbilityWorld.mat_unshaded(Color(1, 1, 0.95), 1.0, true)
		m.material_override = mat
		add_child(m)
		var light := OmniLight3D.new()
		light.light_energy = 5.0
		light.omni_range = 10.0
		add_child(light)
		light.light_energy = 8.0
		light.omni_range = 14.0
		# Expanding shock ring so the burst reads clearly even from behind.
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.45
		tm.outer_radius = 0.55
		ring.mesh = tm
		var ring_mat := AbilityWorld.mat_unshaded(Color(1, 1, 0.9), 0.9, true)
		ring.material_override = ring_mat
		add_child(ring)
		var tw := m.create_tween()
		tw.set_parallel(true)
		tw.tween_property(m, "scale", Vector3.ONE * 3.5, 0.3)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.3)
		tw.tween_property(light, "light_energy", 0.0, 0.35)
		tw.tween_property(ring, "scale", Vector3.ONE * 6.0, 0.35)
		tw.tween_property(ring_mat, "albedo_color:a", 0.0, 0.35)
		Sfx.play_at("hit_head", global_position, 4.0, 0.5)


class FlashCharge extends Effect:
	## Breach's Flashpoint: a charge stuck to the near side of the wall, a growing glow
	## on the FAR side (so both sides can see where it will come out), then the burst.
	var _core: MeshInstance3D
	var _core_mat: StandardMaterial3D
	var _far_glow: MeshInstance3D
	var _far_mat: StandardMaterial3D
	var _beep := 0.0
	var _far_light: OmniLight3D

	func build() -> void:
		duration = float(spec.delay)
		var col := Color(1.0, 0.85, 0.45)
		# Near side: a pad on the wall with a pulsing core.
		var pad := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.22
		cm.bottom_radius = 0.26
		cm.height = 0.06
		pad.mesh = cm
		var pad_mat := StandardMaterial3D.new()
		pad_mat.albedo_color = Color(0.2, 0.22, 0.25)
		pad_mat.metallic = 0.6
		pad.material_override = pad_mat
		add_child(pad)
		_core = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.1
		sm.height = 0.2
		_core.mesh = sm
		_core_mat = AbilityWorld.mat_unshaded(col)
		_core.material_override = _core_mat
		_core.position.y = 0.05
		pad.add_child(_core)
		_orient(pad, spec.get("normal", Vector3.UP))
		# Far side: a disc of light that swells as the charge builds up.
		_far_glow = MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.7
		dm.bottom_radius = 0.7
		dm.height = 0.02
		_far_glow.mesh = dm
		_far_mat = AbilityWorld.mat_unshaded(col, 0.0, true)
		_far_glow.material_override = _far_mat
		add_child(_far_glow)
		_far_glow.global_position = (spec.get("far", global_position) as Vector3) + (spec.get("far_normal", Vector3.UP) as Vector3) * 0.03
		_orient(_far_glow, spec.get("far_normal", Vector3.UP))
		# A light on the far side so the glow also brightens the floor and walls around it.
		_far_light = OmniLight3D.new()
		_far_light.light_color = col
		_far_light.omni_range = 4.0
		_far_light.light_energy = 0.0
		add_child(_far_light)
		_far_light.global_position = (spec.get("far", global_position) as Vector3) + (spec.get("far_normal", Vector3.UP) as Vector3) * 0.4
		Sfx.play_at("equip", global_position, 3.0, 1.4)

	## Points the node's local +Y along the wall normal (so discs lie flat on the wall).
	func _orient(n: Node3D, normal: Vector3) -> void:
		var up := normal.normalized()
		var side := Vector3.UP if absf(up.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var x := side.cross(up).normalized()
		var z := x.cross(up).normalized()
		var pos := n.global_position
		n.global_transform = Transform3D(Basis(x, up, z), pos)

	func step(dt: float) -> void:
		var k := clampf(t / maxf(duration, 0.01), 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(t * (10.0 + 30.0 * k))
		_core.scale = Vector3.ONE * (1.0 + 0.6 * pulse + k)
		_core_mat.albedo_color = Color(1.0, 0.85 - 0.3 * pulse, 0.45 - 0.3 * pulse)
		_far_glow.scale = Vector3(0.6 + 1.6 * k, 1.0, 0.6 + 1.6 * k)
		_far_mat.albedo_color.a = 0.5 + 0.5 * maxf(k, 0.3) * pulse
		_far_light.light_energy = 1.0 + 4.0 * k * (0.6 + 0.4 * pulse)
		_beep -= dt
		if _beep <= 0.0:
			_beep = maxf(0.08, 0.25 * (1.0 - k))
			Sfx.play_at("spike_beep", global_position, 0.0, 1.8)

	func finish() -> void:
		if is_queued_for_deletion():
			return
		if authority:
			world.flash_pop(spec.burst, float(spec.blind), float(spec.range), caster())
		queue_free()


class Paranoia extends Effect:
	var _hit := {}
	var _dir := Vector3.FORWARD
	var _mesh: MeshInstance3D

	func build() -> void:
		_dir = (spec.dir as Vector3).normalized()
		duration = float(spec.range) / maxf(float(spec.speed), 1.0)
		_mesh = MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(float(spec.width), 2.0, 0.4)
		_mesh.mesh = bm
		_mesh.material_override = AbilityWorld.mat_unshaded(Color(0.15, 0.1, 0.2), 0.55)
		add_child(_mesh)
		look_at(global_position + Vector3(_dir.x, 0.0001, _dir.z), Vector3.UP)
		Sfx.play_at("death", global_position, -4.0, 1.4)

	func step(dt: float) -> void:
		global_position += _dir * float(spec.speed) * dt
		if not authority:
			return
		for b in world._bodies():
			if not b.health.alive or _hit.has(b) or not enemy_of_team(b) or b == caster():
				continue
			var c: Vector3 = b.global_position + Vector3(0, 1.0, 0)
			if c.distance_to(global_position) < float(spec.width) * 0.5 + 0.6:
				_hit[b] = true
				b.status.apply("nearsight", float(spec.nearsight))
				world._notify_status(b, "nearsight", float(spec.nearsight), 1.0)


class Aftershock extends Effect:
	var _left := 0
	var _next := 0.0

	func build() -> void:
		_left = int(spec.bursts)
		_next = float(spec.delay)
		duration = float(spec.delay) + float(spec.interval) * _left + 0.3
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.25, 0.25, 0.1)
		m.mesh = bm
		m.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.6, 0.2))
		add_child(m)
		Sfx.play_at("equip", global_position, 2.0, 0.8)

	func step(_dt: float) -> void:
		if _left <= 0 or t < _next:
			return
		_left -= 1
		_next = t + float(spec.interval)
		var center: Vector3 = spec.center
		world.spawn({"kind": "shock", "pos": center, "radius": spec.radius, "damage": 0.0, "team": spec.team, "caster": spec.caster})
		if not authority:
			return
		var c := caster()
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b) or b == c:
				continue
			if b.global_position.distance_to(Vector3(center.x, b.global_position.y, center.z)) <= float(spec.radius) \
					and absf(b.global_position.y - center.y) < 2.5:
				b.health.take_hit({"amount": int(spec.damage), "zone": "body", "attacker": c.display_name if c else "Ability",
					"attacker_node": c, "weapon": spec.get("label", "Aftershock"), "from": center})


class Quake extends Effect:
	var _fired := false

	func build() -> void:
		duration = float(spec.delay) + 0.6
		var dir: Vector3 = spec.dir
		var length := float(spec.length)
		var cone := float(spec.angle) > 0.0
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var w := float(spec.width) if not cone else 2.0 * length * tan(deg_to_rad(float(spec.angle)))
		bm.size = Vector3(w, 0.04, length)
		m.mesh = bm
		var mat := AbilityWorld.mat_unshaded(Color(0.85, 0.45, 0.12), 0.55)
		m.material_override = mat
		m.position = Vector3(0, 0.05, length * 0.5)
		# Cracks pulse brighter as the quake is about to hit.
		var tw := m.create_tween().set_loops(int(ceil(float(spec.delay) / 0.3)))
		tw.tween_property(mat, "albedo_color:a", 0.85, 0.15)
		tw.tween_property(mat, "albedo_color:a", 0.45, 0.15)
		add_child(m)
		# Local +Z runs along the quake: look_at points -Z, so look the opposite way.
		look_at(global_position - Vector3(dir.x, 0, dir.z), Vector3.UP)
		Sfx.play_at("land", global_position, 4.0, 0.5)

	func step(_dt: float) -> void:
		if _fired or t < float(spec.delay):
			return
		_fired = true
		Sfx.play_at("spike_explode", global_position + (spec.dir as Vector3) * float(spec.length) * 0.5, -6.0, 1.8)
		if not authority:
			return
		var dir: Vector3 = spec.dir
		var length := float(spec.length)
		var cone := float(spec.angle) > 0.0
		var c := caster()
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b) or b == c:
				continue
			var rel: Vector3 = b.global_position - global_position
			rel.y = 0.0
			var along := rel.dot(dir)
			if along < 0.0 or along > length:
				continue
			var inside := false
			if cone:
				inside = rad_to_deg(dir.angle_to(rel.normalized())) <= float(spec.angle)
			else:
				inside = (rel - dir * along).length() <= float(spec.width) * 0.5
			if not inside:
				continue
			b.status.apply("concuss", float(spec.concuss))
			world._notify_status(b, "concuss", float(spec.concuss), 1.0)
			if float(spec.knockup) > 0.0:
				b.apply_impulse("up", Vector3.UP * float(spec.knockup), 0.0)


class Trap extends Effect:
	var health: HealthComponent
	var team := -1
	var stats: CombatantStats = null
	var _target: Node3D = null
	var _arm_left := -1.0
	var _scan := 0.0
	var _light: MeshInstance3D

	func build() -> void:
		duration = 9999.0
		team = int(spec.team)
		var base := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.16
		cm.bottom_radius = 0.2
		cm.height = 0.14
		base.mesh = cm
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(0.2, 0.2, 0.22)
		shell.metallic = 0.6
		base.material_override = shell
		base.position.y = 0.07
		add_child(base)
		_light = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.05
		sm.height = 0.1
		_light.mesh = sm
		_light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.85, 0.4))
		_light.position.y = 0.17
		add_child(_light)
		health = HealthComponent.new()
		health.max_health = int(spec.health)
		add_child(health)
		health.reset(0)
		health.died.connect(func(_i):
			Effects.impact(world, global_position + Vector3(0, 0.1, 0), Vector3.UP)
			finish())
		var shape := SphereShape3D.new()
		shape.radius = 0.25
		add_child(Hitbox.make("body", self, shape, Vector3(0, 0.12, 0)))

	func step(dt: float) -> void:
		if not authority:
			return
		if _arm_left >= 0.0:
			_arm_left -= dt
			if _arm_left <= 0.0:
				world.spawn({"kind": "slow", "pos": global_position, "radius": spec.slow_radius,
					"duration": spec.slow_duration, "slow": spec.slow, "team": spec.team, "caster": spec.caster})
				if is_instance_valid(_target) and _target.health.alive:
					_target.status.apply("revealed", float(spec.reveal))
				finish()
			return
		_scan -= dt
		if _scan > 0.0:
			return
		_scan = 0.1
		var owner_body := caster()
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b) or b == owner_body:
				continue
			if b.global_position.distance_to(global_position) > float(spec.detect):
				continue
			if world._clear_line(global_position + Vector3(0, 0.3, 0), b.global_position + Vector3(0, 1.0, 0), MASK_SMOKE):
				_target = b
				_arm_left = float(spec.arm)
				b.status.apply("revealed", float(spec.reveal))
				Sfx.play_at("spike_beep", global_position, 4.0, 1.5)
				world.effect_event.emit(int(spec.id), "armed", null)
				_light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.2, 0.15))
				return

	func on_event(event: String, data: Variant) -> void:
		if event == "armed":
			_light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.2, 0.15))
			Sfx.play_at("spike_beep", global_position, 4.0, 1.5)
		else:
			super.on_event(event, data)


class Anchor extends Effect:
	## Chamber's teleport anchor: a small device on the floor with a gold ring and beacon.
	func build() -> void:
		duration = 9999.0
		var base := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2
		cm.bottom_radius = 0.28
		cm.height = 0.12
		base.mesh = cm
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(0.18, 0.18, 0.2)
		shell.metallic = 0.7
		shell.roughness = 0.35
		base.material_override = shell
		base.position.y = 0.06
		add_child(base)
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.34
		tm.outer_radius = 0.42
		m.mesh = tm
		m.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.78, 0.3), 0.95)
		m.position.y = 0.04
		add_child(m)
		var post := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.025
		pm.bottom_radius = 0.04
		pm.height = 0.5
		post.mesh = pm
		post.material_override = shell
		post.position.y = 0.37
		add_child(post)
		var light := MeshInstance3D.new()
		var lm := SphereMesh.new()
		lm.radius = 0.06
		lm.height = 0.12
		light.mesh = lm
		light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.85, 0.45))
		light.position.y = 0.66
		add_child(light)
		var tw := light.create_tween().set_loops()
		tw.tween_property(light, "scale", Vector3.ONE * 1.6, 0.6)
		tw.tween_property(light, "scale", Vector3.ONE, 0.6)

	func on_event(event: String, data: Variant) -> void:
		if event == "move":
			global_position = data
		else:
			super.on_event(event, data)


class TeleportMarker extends Effect:
	func build() -> void:
		var fire: bool = spec.get("style", "") == "fire"
		var col := Color(1.0, 0.5, 0.2) if fire else Color(0.35, 0.2, 0.5)
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.5
		cm.bottom_radius = 0.6
		cm.height = 0.05
		m.mesh = cm
		m.material_override = AbilityWorld.mat_unshaded(col, 0.85)
		m.position.y = 0.04
		add_child(m)
		var col2 := MeshInstance3D.new()
		var cm2 := CylinderMesh.new()
		cm2.top_radius = 0.35
		cm2.bottom_radius = 0.45
		cm2.height = 1.8
		col2.mesh = cm2
		col2.material_override = AbilityWorld.mat_unshaded(col, 0.4)
		col2.position.y = 0.9
		add_child(col2)
