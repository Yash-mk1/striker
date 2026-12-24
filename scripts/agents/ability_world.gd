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
	if authority:
		HealthComponent.hit_hooks.append(_on_any_hit)


func _exit_tree() -> void:
	HealthComponent.hit_hooks.erase(_on_any_hit)
	if current == self:
		current = null


static var _gun_names: Dictionary = {}   # weapon display name -> id (guns only)


static func _gun_id(display_name: String) -> String:
	if _gun_names.is_empty():
		for w in GameData.weapons.values():
			_gun_names[str(w.get("name", ""))] = str(w.get("id", ""))
	return str(_gun_names.get(display_name, ""))


## After every hit (authority): Holyfire bullets set the target on fire, the Leech heals Deon.
func _on_any_hit(out: Dictionary, hc: HealthComponent) -> void:
	if not authority or not is_inside_tree():
		return
	var victim := hc.get_parent()
	var atk: Variant = out.get("attacker_node", null)
	if not (atk is Node) or not is_instance_valid(atk) or atk == victim or not ("status" in atk):
		return
	var gid := _gun_id(str(out.get("weapon", "")))
	if gid == "":
		return
	if atk.status.has("holyfire") and victim != null and "status" in victim and _is_enemy(atk, victim) and victim.health.alive:
		victim.status.apply("burn", 5.0, 5.0, atk)
		_notify_status(victim, "burn", 5.0, 5.0)
	if gid == "innate_hunter" and out.get("lethal", false) and victim is Node3D:
		on_hunter_kill(victim, atk)
	if gid == "leech" and atk.health.alive and int(out.get("dealt", 0)) > 0:
		var before: int = atk.health.health
		atk.health.heal(float(out.dealt) * 0.5)
		if atk.health.health != before:
			atk.health.changed.emit(atk.health.health, atk.health.armor)
			_sync_hp(atk)


## Push a remote friend's new health/armor to their phone (heals, armour break).
func _sync_hp(body: Node) -> void:
	if "stats" in body and body.stats and not body.stats.is_bot and Net.is_host() and body.stats.peer != Net.my_peer():
		Net.send_damage(body.stats.peer, body.health.health, body.health.armor, {"sync": true})


# =============================================================================
# Activation (authority)
# =============================================================================

func snap_enabled() -> bool:
	return host != null and host.get("map") is FoundryMap


## Where a map-placed smoke really appears: pulled back inside the ability's range, then moved
## into a doorway if one is close. The placement screen uses this too, so it shows the truth.
static func smoke_spot(target: Vector3, from: Vector3, p: Dictionary, snap: bool) -> Dictionary:
	var tp := target
	var flat := Vector3(tp.x - from.x, 0, tp.z - from.z)
	if flat.length() > float(p.get("range", 999.0)):
		tp = from + flat.normalized() * float(p.range)
	var pos := Vector3(tp.x, 0.0, tp.z)
	var snapped := false
	if snap and float(p.get("radius", 0.0)) >= 3.5:
		var sn := FoundryMap.snap_to_entrance(pos)
		pos = sn.pos
		snapped = sn.snapped
	return {"pos": pos, "snapped": snapped}


## The smokes a team has up right now: [{pos, radius, left}] (team -1 = every smoke).
func smokes_of(team: int) -> Array:
	var out := []
	for n in effects.values():
		if n is SmokeCloud and is_instance_valid(n) and not n.is_queued_for_deletion():
			var owner_team := int(n.spec.get("team", -1))
			if team < 0 or owner_team < 0 or owner_team == team:
				out.append({"pos": n.global_position, "radius": n.radius, "left": maxf(n.duration - n.t, 0.0)})
	return out


## One ultimate at a time: a new one only once the last has finished (Training refills it at once,
## so without this Rolling Thunder or Holyfire could be stacked over and over).
var _ult_until := {}   # caster instance id -> [Time msec when its running ultimate ends, the kit that cast it]


## Seconds until this caster's running ultimate has finished (0 = free to use another).
func ult_busy(caster: Node) -> float:
	if caster == null:
		return 0.0
	if "health" in caster and caster.health != null and not caster.health.alive:
		_ult_until.erase(caster.get_instance_id())   # dying ends it
		return 0.0
	var e: Array = _ult_until.get(caster.get_instance_id(), [0, null])
	if e[1] != caster.get("kit"):
		_ult_until.erase(caster.get_instance_id())   # a different agent now (Training switch)
		return 0.0
	var left := float(int(e[0]) - Time.get_ticks_msec()) / 1000.0
	if left <= 0.0:
		return 0.0
	# Innate Hunter is "running" until its weapon is used up or dropped.
	if caster.has_meta("ult_weapon_running") and caster.has_method("ult_weapon_id") \
			and caster.ult_weapon_id() != str(caster.get_meta("ult_weapon_running")):
		_ult_until.erase(caster.get_instance_id())
		caster.remove_meta("ult_weapon_running")
		return 0.0
	return left


## How long each ultimate keeps going once cast.
static func ult_length(ab: Dictionary) -> float:
	var p: Dictionary = ab.get("params", {})
	match str(ab.get("type", "")):
		"gust":
			return float(p.get("float_time", 4.0)) + 0.5
		"orbital":
			return float(p.get("delay", 1.0)) + float(p.get("duration", 3.0))
		"total_lock":
			return float(p.get("duration", 6.0))
		"holyfire":
			return float(p.get("duration", 15.0))
		"teleport_global":
			return float(p.get("windup", 1.0)) + float(p.get("transit", 0.5)) + float(p.get("recover", 0.5))
		"rolling_thunder":
			return float(p.get("delay", 1.0)) + float(p.get("concuss", 5.0))
		"revive":
			return float(p.get("cast", 1.0)) + 0.5
		"ult_weapon":
			return 600.0   # until the weapon is gone (checked in ult_busy)
	return 1.0


## An ability sound everyone hears at `pos` (3D). Effect nodes run on every phone and call Sfx themselves;
## this is for moments only the host runs (dashes, heals, teleports, ultimate casts...).
func sound(name: String, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	Sfx.play_at(name, pos, volume_db, pitch)
	if authority and Net.is_host():
		Net.broadcast_sound(name, pos, volume_db, pitch)


## aim: {origin: Vector3, dir: Vector3, targets: Array[Vector3] (map abilities)}
func activate(caster: Node3D, slot: String, aim: Dictionary) -> bool:
	var kit: AbilityKit = caster.kit
	if kit == null or not caster.health.alive or caster.interacting or not caster.status.can_act():
		return false
	if slot == "X" and ult_busy(caster) > 0.0:
		return false
	if _activate(caster, slot, aim):
		if slot == "X":
			# Everyone hears an ultimate go up (as in Valorant): a heavy rising swell where it was cast.
			sound("ab_ult", caster.global_position, 2.0)
			var ab := kit.ability("X")
			_ult_until[caster.get_instance_id()] = [Time.get_ticks_msec() + int(ult_length(ab) * 1000.0), kit]
			if str(ab.get("type", "")) == "ult_weapon":
				caster.set_meta("ult_weapon_running", str(ab.get("params", {}).get("weapon", "")))
		return true
	return false


func _activate(caster: Node3D, slot: String, aim: Dictionary) -> bool:
	var kit: AbilityKit = caster.kit
	# Recon Drone: pressing the ability again while flying fires the dart.
	if slot == "C" and caster.get("drone") != null and is_instance_valid(caster.drone) and caster.drone.has_method("fire_dart"):
		caster.drone.fire_dart()
		return true
	var ab := kit.ability(slot)
	# Before the round starts only a few setup abilities work (Blight Field, Highglide, Watcher).
	if not pre_round_allowed(ab):
		return false
	# Watcher: pressing it again near your placed trap picks it back up (charge returned).
	if str(ab.get("type", "")) == "trap" and _live_trap(caster) != null:
		return _pick_up_trap(caster, slot)
	# Zap Rift: placing it and picking it back up are free, even while it recharges; only the
	# teleport spends the charge (checked in its branch below).
	var rift := str(ab.get("type", "")) == "rendezvous" and not kit.locked
	if not kit.can_use(slot) and not rift:
		return false
	var p: Dictionary = ab.get("params", {})
	var origin: Vector3 = aim.get("origin", caster.eye_position())
	var dir: Vector3 = (aim.get("dir", -caster.global_transform.basis.z) as Vector3).normalized()
	var team: int = caster.team
	var cid := _cid(caster)
	match str(ab.get("type", "")):
		"throw_smoke":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "smoke", "radius": p.radius, "duration": p.duration, "team": team,
				"color": p.get("color", [0.86, 0.91, 0.97])}, "cloud" if ab.get("held", "") == "cloud" else "")
		"molly":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "area", "style": "fire", "radius": p.radius,
				"duration": p.duration, "dps": p.dps, "team": team, "caster": cid, "label": ab.name,
				"heal_caster": p.get("heal_caster", 0.0)}, str(ab.held) if ab.get("held", "") in ["fire", "molotov"] else "")
		"map_smoke":
			var targets: Array = aim.get("targets", [])
			if targets.is_empty():
				return false
			for t in targets:
				if not kit.can_use(slot):
					break
				kit.consume(slot)
				var smoke_pos: Vector3 = smoke_spot(t, caster.global_position, p, snap_enabled()).pos
				var smoke := {"kind": "smoke", "pos": smoke_pos, "radius": p.radius, "duration": p.duration, "team": team}
				if p.has("color"):
					smoke["color"] = p.color        # e.g. Vatic's dark purple veil
				if p.get("hollow", false):
					smoke["hollow"] = true          # a see-through shell: blocks nothing
				spawn(smoke)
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
			sound("ab_updraft", caster.global_position, 2.0)
		"dash":
			kit.consume(slot)
			var mv: Vector3 = caster.move_direction()
			if mv.length() < 0.1:
				mv = Vector3(dir.x, 0, dir.z)
			mv = mv.normalized()
			caster.apply_impulse("dash", mv * float(p.distance) / float(p.duration), float(p.duration))
			sound("ab_dash", caster.global_position, 3.0)
		"ult_weapon":
			kit.consume(slot)
			caster.equip_ult_weapon(str(p.weapon))
		"ability_weapon":
			# Leech: equipping is free; each shot spends one charge. Press again to holster.
			var held: String = caster.ult_weapon_id()
			if held == str(p.weapon):
				caster.unequip_ult_weapon()
				return true
			# A held ultimate weapon is put aside (with its bullets) and comes back when the Leech is holstered.
			caster.equip_ult_weapon(str(p.weapon))
		"fire_wall":
			kit.consume(slot)
			var fdir := Vector3(dir.x, 0, dir.z).normalized()
			var start := caster.global_position + fdir * 1.2
			# Walls and buildings don't stop it: the full length always comes out.
			spawn({"kind": "firewall", "pos": Vector3(start.x, 0.0, start.z), "yaw": atan2(fdir.x, fdir.z), "length": p.length,
				"travel": p.get("travel_speed", 0.0),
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
			var tdir := Vector3(dir.x, 0, dir.z).normalized()
			var tp2 := caster.global_position + tdir * 1.0
			if aim.get("place", false):
				# A player sets it down where they aim (like the Zap Rift), within reach.
				var spot := _aim_ground(origin, dir, float(p.get("range", TRAP_PLACE_RANGE)))
				if spot == Vector3.INF:
					return false
				tp2 = spot
			kit.consume(slot)
			var trap_node := spawn({"kind": "trap", "pos": Vector3(tp2.x, tp2.y if aim.get("place", false) else 0.0, tp2.z), "detect": p.detect_radius, "arm": p.arm_time,
				"slow": p.slow, "slow_radius": p.slow_radius, "slow_duration": p.slow_duration, "health": p.health,
				"reveal": p.reveal, "team": team, "caster": cid})
			caster.set_meta("trap", trap_node)
		"rendezvous":
			# The anchor is an object on the floor: teleport to it from anywhere within range.
			# Stand next to it and press again to pick it up (then place it somewhere else).
			var anchor := anchor_of(caster)
			if anchor == null:
				# Placed where you aim (floor or the top of a ledge), within range.
				var spot := _aim_ground(origin, dir, float(p.range)) if aim.has("dir") \
					else caster.global_position + Vector3(0, 0.05, 0)     # no aim given (bots, scripts): at the feet
				if spot == Vector3.INF:
					return false
				var a := spawn({"kind": "anchor", "pos": spot - Vector3(0, 0.05, 0),
					"team": team, "caster": cid, "range": p.range})
				caster.set_meta("anchor", a)
				return true
			var dist := Vector2(anchor.global_position.x - caster.global_position.x,
				anchor.global_position.z - caster.global_position.z).length()
			if dist <= ANCHOR_PICKUP_RANGE or bool(aim.get("recall", false)):
				# Close by, or recalled from any distance (hold the button): the rift comes back to the hand.
				caster.remove_meta("anchor")
				anchor.finish()
				sound("ab_trap", caster.global_position, -2.0, 0.8)
				return true
			if dist > float(p.range) + ANCHOR_RANGE_SLACK:
				return false   # out of range: can't teleport
			if not kit.can_use(slot):
				return false
			kit.consume(slot)
			# Before the round starts the rift only needs a few seconds to charge again.
			if host != null and host.has_method("abilities_locked") and host.abilities_locked():
				kit.recharge_left[slot] = float(p.get("pre_round_cooldown", 3.0))
			_teleport(caster, anchor.global_position + Vector3(0, 0.05, 0), p)
		"drone":
			kit.consume(slot)
			spawn({"kind": "drone", "pos": origin + dir * 0.7, "yaw": atan2(-dir.x, -dir.z), "dir": dir,
				"duration": p.duration, "speed": p.speed, "health": p.health, "reveal": p.reveal,
				"range": p.get("range", 16.0), "scan_range": p.get("scan_range", 40.0), "team": team, "caster": cid})
		"heal":
			var target := _ally_in_crosshair(caster, origin, dir, float(p.range))
			var dur := float(p.duration)
			if target:
				if target.health.health >= target.health.max_health:
					return false
				kit.consume(slot)
				target.status.apply("heal", dur, float(p.ally) / dur, caster)
				_notify_status(target, "heal", dur, float(p.ally) / dur)
				aura(target, "heal", dur)
			else:
				if caster.health.health >= caster.health.max_health:
					return false
				kit.consume(slot)
				caster.status.apply("heal", dur, float(p.self) / dur, caster)
				_notify_status(caster, "heal", dur, float(p.self) / dur)
				aura(caster, "heal", dur)
			sound("ab_heal", caster.global_position, 0.0)
		"revive":
			var dead: Node3D = _dead_ally_in_front(caster, origin, dir, float(p.range))
			if dead == null:
				return false
			kit.consume(slot)
			sound("ab_revive", dead.global_position, 2.0)
			host.revive_body(dead, caster)
		"gust":
			kit.consume(slot)
			# A long straight line in the direction she faces (like Tremor's line), not a circle round her.
			var gdir := Vector3(dir.x, 0, dir.z)
			gdir = gdir.normalized() if gdir.length() > 0.01 else Vector3.FORWARD
			spawn({"kind": "gust", "pos": caster.global_position, "dir": gdir,
				"length": p.length, "width": p.width, "float": p.float_time, "team": team, "caster": cid})
		"holyfire":
			kit.consume(slot)
			var hd := float(p.duration)
			caster.status.apply("holyfire", hd, 1.0, caster)
			caster.status.apply("heal", hd, float(p.heal), caster)
			_notify_status(caster, "holyfire", hd, 1.0)
			_notify_status(caster, "heal", hd, float(p.heal))
			spawn({"kind": "holyfire", "duration": hd, "team": team, "caster": cid})
		"stun_grenade":
			kit.consume(slot)
			_throw(origin, dir, p, team, cid, {"kind": "stun", "radius": p.radius, "stun": p.stun, "team": team, "caster": cid}, "grenade")
		"boost":
			kit.consume(slot)
			spawn({"kind": "boost", "pos": Vector3(caster.global_position.x, 0.0, caster.global_position.z),
				"radius": p.radius, "boost_time": p.boost_time, "mult": p.mult, "team": team, "caster": cid})
		"blight", "cataclysm":
			var bt: Array = aim.get("targets", [])
			if bt.is_empty():
				return false
			var bp: Vector3 = bt[0]
			var flat2 := Vector3(bp.x - caster.global_position.x, 0, bp.z - caster.global_position.z)
			if flat2.length() > float(p.get("range", 999.0)):
				bp = caster.global_position + flat2.normalized() * float(p.range)
			kit.consume(slot)
			var kind := str(ab.type)
			var bspec := {"kind": kind, "pos": Vector3(bp.x, 0.0, bp.z), "radius": p.radius, "team": team, "caster": cid,
				"label": ab.name}
			bspec.merge(p, false)
			spawn(bspec)
		"recon_gun":
			kit.consume(slot)
			spawn({"kind": "projectile", "pos": origin + dir * 0.5, "vel": dir * float(p.speed), "gravity": float(p.gravity),
				"bounces": int(p.get("bounces", 0)), "team": team, "caster": cid, "hp": p.health, "size": 0.2, "look": "recon",
				"drive": float(p.get("drive", 0.0)),
				"payload": {"kind": "pulse", "radius": p.radius, "pulses": p.pulses, "interval": p.interval,
					"reveal": p.reveal, "team": team, "hp": p.health, "look": "recon"}})
		"seeker":
			kit.consume(slot)
			spawn({"kind": "seeker", "pos": origin + dir * 0.6, "dir": dir, "speed": p.speed, "hp": p.health,
				"damage": p.damage, "reveal": p.reveal, "lock": p.lock_range, "turn": p.turn_deg, "duration": p.life,
				"team": team, "caster": cid, "label": ab.name})
		"total_lock":
			var lt: Array = aim.get("targets", [])
			if lt.is_empty():
				return false
			kit.consume(slot)
			var area := lock_area_for(lt[0])
			for e in FoundryMap.LAYOUT.lock_entrances[area]:
				var ent: Array = FoundryMap.ENTRANCES[e]
				var w := float(ent[3]) + 1.0
				spawn({"kind": "wall", "pos": Vector3(ent[0], 0.0, ent[1]), "yaw": float(ent[2]), "segments": 3,
					"seg_w": w / 3.0, "height": 4.0, "health": 1e9, "fortified": 1e9, "fortify_delay": 99.0,
					"duration": p.duration, "style": "lock"})
				_clear_doorway(Vector3(ent[0], 0.0, ent[1]), float(ent[2]), w)
		_:
			return false
	return true


## Anyone standing where a Total Lock wall appears is moved out to the side they were on.
func _clear_doorway(centre: Vector3, yaw: float, width: float) -> void:
	var along := Vector3(cos(yaw), 0, -sin(yaw))     # the wall's length direction
	var normal := Vector3(sin(yaw), 0, cos(yaw))
	for b in _bodies():
		if not b.health.alive:
			continue
		var rel: Vector3 = b.global_position - centre
		rel.y = 0.0
		var d_n := rel.dot(normal)
		if absf(rel.dot(along)) > width * 0.5 + 0.4 or absf(d_n) > 0.75:
			continue
		var side := 1.0 if d_n >= 0.0 else -1.0
		var dest: Vector3 = b.global_position + normal * side * (1.0 - absf(d_n))
		b.set_meta("move_free_until", Time.get_ticks_msec() + 1500)
		if "stats" in b and b.stats and not b.stats.is_bot and b.stats.peer != Net.my_peer() and Net.is_host():
			Net.send_impulse(b.stats.peer, "teleport", dest, 0.0)
		b.global_position = dest


## Total Lock: which entrances (indices into FoundryMap.ENTRANCES) each area closes: the layout's "lock_entrances".
## The area (A, B or Mid) a tapped map point belongs to: the closest of the three centres.
static func lock_area_for(p: Vector3) -> String:
	var centres: Dictionary = FoundryMap.LAYOUT.lock_centres
	var best := "Mid"
	var bd := INF
	for k in centres:
		var d := Vector2(p.x - centres[k].x, p.z - centres[k].z).length()
		if d < bd:
			bd = d
			best = k
	return best


## Innate Hunter kill: a chance the victim gets up again as a zombie fighting for the shooter.
func on_hunter_kill(victim: Node3D, killer: Node) -> void:
	if not authority or victim == null or killer == null or not ("stats" in victim) or victim.stats == null:
		return
	var chance := 0.25
	var kab: Dictionary = killer.kit.ability("X") if "kit" in killer and killer.kit else {}
	chance = float(kab.get("params", {}).get("zombie_chance", chance))
	if randf() >= chance:
		return
	spawn({"kind": "zombie", "pos": Vector3(victim.global_position.x, victim.global_position.y, victim.global_position.z),
		"team": killer.team, "caster": _cid(killer), "agent": victim.stats.agent_id,
		"hp": float(kab.get("params", {}).get("zombie_hp", 80)), "damage": float(kab.get("params", {}).get("zombie_damage", 10)),
		"duration": 9999.0})
	host_announce("%s ROSE AS A ZOMBIE" % victim.stats.display_name.to_upper(), Color(0.55, 1.0, 0.45))


func host_announce(text: String, col: Color) -> void:
	if host and host.has_signal("announce"):
		host.emit_signal("announce", text, col)


## Zombies hostile to `team` (bots shoot them like players).
func zombies_hostile_to(team: int) -> Array:
	var out := []
	for n in effects.values():
		if n is Zombie and is_instance_valid(n) and n.health.alive and n.team != team:
			out.append(n)
	return out


func _cid(body: Node) -> int:
	if "stats" in body and body.stats:
		return body.stats.id
	return -1


## A glow that rides on a body for a while so everyone can see it: "heal" (Shifa's Healing Orb: a green
## halo round them) or "boost" (stimmed: sparks crackling off them). A fresh one replaces the old.
func aura(body: Node, style: String, dur: float) -> void:
	if not authority or body == null:
		return
	var id := _cid(body)
	if host == null or host.body_by_id(id) != body:
		return     # it couldn't follow this body on other phones
	for e in effects.values():
		if e is Aura and is_instance_valid(e) and not e.is_queued_for_deletion() \
				and int(e.spec.get("caster", -99)) == id and str(e.spec.get("style", "")) == style:
			e.finish()
	spawn({"kind": "aura", "style": style, "duration": dur, "caster": id, "pos": (body as Node3D).global_position})


## The aura of this style riding on this body right now, or null.
func aura_on(body: Node, style: String) -> Node3D:
	var id := _cid(body)
	for e in effects.values():
		if e is Aura and is_instance_valid(e) and not e.is_queued_for_deletion() \
				and int(e.spec.get("caster", -99)) == id and str(e.spec.get("style", "")) == style:
			return e
	return null


func _throw(origin: Vector3, dir: Vector3, p: Dictionary, team: int, cid: int, payload: Dictionary, look := "") -> void:
	var speed := float(p.get("speed", 15.0))
	spawn({"kind": "projectile", "pos": origin + dir * 0.4, "vel": dir.normalized() * speed,
		"gravity": float(p.get("gravity", 9.0)), "bounces": int(p.get("bounces", 0)), "team": team,
		"caster": cid, "payload": payload, "look": look})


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
func _teleport(caster: Node3D, dest: Vector3, p: Dictionary, style := "void") -> void:
	var windup := float(p.get("windup", 0.5))
	var transit := float(p.get("transit", 0.4))
	var recover := float(p.get("recover", 0.3))
	var total := windup + transit + recover
	caster.set_meta("move_free_until", Time.get_ticks_msec() + int((total + 1.5) * 1000.0))
	caster.status.apply("channel", total)
	_notify_status(caster, "channel", total, 1.0)
	spawn({"kind": "marker", "pos": dest, "duration": windup + transit, "team": caster.team, "style2": style})
	var epoch := _epoch
	sound("ab_tele_out", caster.global_position, 2.0)
	# Charging: energy winds up round the feet while the gate forms.
	spawn({"kind": "tele", "phase": "charge", "style": style, "pos": caster.global_position, "duration": windup + 0.2})
	if caster is Player:
		Events.screen_fx.emit("charge", _tele_color(style), windup)
	await get_tree().create_timer(windup).timeout
	if not is_instance_valid(caster) or not caster.health.alive or epoch != _epoch:
		return
	# Gone: the body breaks up into the effect.
	spawn({"kind": "tele", "phase": "out", "style": style, "pos": caster.global_position, "duration": 1.6})
	caster.set_intangible(true)
	if caster is Player:
		Events.screen_fx.emit("out", _tele_color(style), transit)
	await get_tree().create_timer(transit).timeout
	if not is_instance_valid(caster) or epoch != _epoch:
		return
	caster.teleport_to(dest)
	caster.set_intangible(false)
	spawn({"kind": "tele", "phase": "in", "style": style, "pos": dest, "duration": 1.6})
	if caster is Player:
		Events.screen_fx.emit("in", _tele_color(style), recover + 0.25)
	sound("ab_tele_in", dest, 3.0)


static func _tele_color(style: String) -> Color:
	return Color(1.0, 0.8, 0.35) if style == "zap" else Color(0.5, 0.2, 0.95)


func _aim_ground(origin: Vector3, dir: Vector3, reach: float) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var col: Object = hit.collider
		# Aiming at the top of a ledge: land right there.
		if col != null and col is Node and (col as Node).has_meta("perch") and (hit.normal as Vector3).y > 0.7:
			return hit.position + Vector3(0, 0.05, 0)
		# Aiming at the upper part of a ledge's side (its top is above your eyes, so you can't see it):
		# you go up onto it, just in from that edge.
		if col != null and col is Node and (col as Node).has_meta("perch") and absf((hit.normal as Vector3).y) < 0.3:
			var top := _perch_top(col as Node3D)
			if top != INF and hit.position.y >= top - PERCH_EDGE_BAND:
				var inside: Vector3 = hit.position - (hit.normal as Vector3) * 0.55
				var land := _ground_at(Vector3(inside.x, top, inside.z))
				if land != Vector3.INF and absf(land.y - (top + 0.05)) < 0.1:
					return land
	var p: Vector3 = (hit.position - dir * 0.6) if not hit.is_empty() else origin + dir * reach
	return _ground_at(p)


const PERCH_EDGE_BAND := 1.0    # m below a ledge's top where aiming at its side still puts you on top


## Height of a ledge's top surface (INF if it has no box shape).
func _perch_top(body: Node3D) -> float:
	for c in body.get_children():
		if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
			return body.global_position.y + ((c as CollisionShape3D).shape as BoxShape3D).size.y * 0.5
	return INF


## Where a teleport / placed rift would land for this aim (Vector3.INF = nowhere valid).
func aim_spot(origin: Vector3, dir: Vector3, reach: float) -> Vector3:
	return _aim_ground(origin, dir, reach)


## Floor height below `p` if it is open floor or the top of a ledge (not on top of a wall).
func _ground_at(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 6.0, p.z), Vector3(p.x, -2.0, p.z), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var ledge: bool = hit.collider != null and hit.collider is Node and (hit.collider as Node).has_meta("perch")
	if hit.position.y > 1.3 and not ledge:
		return Vector3.INF
	return hit.position + Vector3(0, 0.05, 0)


func _wall_hit(origin: Vector3, dir: Vector3, reach: float) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * reach, 1)
	return get_world_3d().direct_space_state.intersect_ray(q)


## True if this ability may be used now (only "pre_round" abilities work in the buy phase).
func pre_round_allowed(ab: Dictionary) -> bool:
	if host == null or not host.has_method("abilities_locked") or not host.abilities_locked():
		return true
	# The Leech and Innate Hunter can be in your hands already (scope and all); they just don't shoot yet (WeaponController).
	return bool(ab.get("pre_round", false)) or str(ab.get("type", "")) in ["ability_weapon", "ult_weapon"]


## Buy phase: abilities can be held, not used.
func waiting_for_round() -> bool:
	return host != null and host.has_method("abilities_locked") and host.abilities_locked()


const TRAP_PICKUP_RANGE := 5.0
const TRAP_PLACE_RANGE := 10.0   # m: how far a player can set the Watcher down (aimed, like the Zap Rift)
## The rift reaches a little further than the number shown (20 m shown, 21.5 m real), so '20 / 20' never refuses.
const ANCHOR_RANGE_SLACK := 1.5
const ANCHOR_PICKUP_RANGE := 2.5


## Deon's anchor for this body (works on the host and on clients).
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
const TOUCH_MARGIN := 0.6       # how close counts as touching Blaze's fire (body radius + a little)
const FIRE_HEAL_LINGER := 3.0   # seconds the heal keeps going after the last touch


## Blaze touched his own fire: heal over time, refreshed while touching, lasting a bit after.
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


## Deon's placed Watcher for this body (works on the host and on clients).
func trap_of(body: Node) -> Trap:
	var cid := _cid(body)
	var meta: Variant = body.get_meta("trap") if body.has_meta("trap") else null
	if meta != null and is_instance_valid(meta) and not (meta as Node).is_queued_for_deletion():
		return meta
	for e in effects.values():
		if e is Trap and is_instance_valid(e) and not e.is_queued_for_deletion() and int(e.spec.get("caster", -99)) == cid:
			return e
	return null


## Picks a placed trap back up and returns its charge. Not once it has spotted someone (or been destroyed).
func _pick_up_trap(caster: Node3D, slot: String) -> bool:
	var t := _live_trap(caster)
	if t == null or (t as Trap).armed or t.global_position.distance_to(caster.global_position) > TRAP_PICKUP_RANGE:
		return false
	var kit: AbilityKit = caster.kit
	kit.charges[slot] = mini(int(kit.charges[slot]) + 1, kit.max_charges(slot))
	caster.remove_meta("trap")
	sound("ab_trap", t.global_position, 0.0, 0.85)
	t.finish()
	return true


## Innate Hunter: a kill leaves a slowing field where the target fell.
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
		"tele": node = TeleBurst.new()
		"gust": node = GustBurst.new()
		"holyfire": node = HolyfireAura.new()
		"stun": node = StunBurst.new()
		"boost": node = BoostPulse.new()
		"aura": node = Aura.new()
		"blight": node = BlightField.new()
		"cataclysm": node = Cataclysm.new()
		"seeker": node = Seeker.new()
		"zombie": node = Zombie.new()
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


var _epoch := 0   # bumped every round so in-flight teleports/Blessing of the Holyfire from last round stop


func clear_all() -> void:
	_ult_until.clear()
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


static var _slab_mat: StandardMaterial3D

## Opaque fire-coloured body of the Firewall: bright at the base, deep red at the top.
static func fire_slab_material() -> StandardMaterial3D:
	if _slab_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(1.0, 0.78, 0.25))
		g.add_point(0.45, Color(1.0, 0.42, 0.08))
		g.set_color(2 if g.get_point_count() > 2 else 1, Color(0.62, 0.12, 0.03))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 1)
		gt.fill_to = Vector2(0, 0)
		gt.width = 4
		gt.height = 64
		_slab_mat = StandardMaterial3D.new()
		_slab_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_slab_mat.albedo_texture = gt
		_slab_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _slab_mat


## True if `pos` is inside any smoke (used for the in-smoke screen overlay).
func point_in_smoke(pos: Vector3) -> bool:
	return smoke_at(pos) != null


## The smoke a point is inside (null if none).
func smoke_at(pos: Vector3) -> SmokeCloud:
	for n in effects.values():
		if n is SmokeCloud and is_instance_valid(n) and not n.hollow and n.global_position.distance_to(pos) < n.radius * 0.95:
			return n
	return null


func moving_effects() -> Array:
	var out := []
	for id in effects:
		var n: Node = effects[id]
		if (n is Drone or n is Seeker or n is Zombie) and is_instance_valid(n):
			out.append([id, n.global_position, n.rotation.y, n.rotation.x])
	return out


func apply_moving(data: Array) -> void:
	for e in data:
		var n: Node = effects.get(int(e[0]))
		if n is Drone or n is Seeker or n is Zombie:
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
	const FADE_SECONDS := 0.6
	const GREY := Color(0.52, 0.56, 0.62)
	var color := GREY
	var radius := 4.0
	var hollow := false        # Vatic's Veil: a see-through shell. No blocker, no screen haze.
	var _mesh: MeshInstance3D
	var _body: StaticBody3D

	func build() -> void:
		radius = float(spec.radius)
		hollow = false
		if hollow:
			_build_hollow()
			return
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = radius
		sm.height = radius * 2.0
		sm.radial_segments = 20
		sm.rings = 10
		_mesh.mesh = sm
		# Solid: nothing at all shows through. It only turns see-through while it fades out.
		var mat := StandardMaterial3D.new()
		var tint: Array = spec.get("color", [])
		if tint.size() == 3:
			color = Color(float(tint[0]), float(tint[1]), float(tint[2]))
		# Valorant look: one clean, smooth sphere in a single flat colour, lit from inside so no side goes black,
		# with only a soft wispy fringe drifting at the edge.
		mat.albedo_color = Color(color, 1.0)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 1.0
		mat.emission_enabled = true
		mat.emission = color.lightened(0.05)
		mat.emission_energy_multiplier = 0.55
		mat.rim_enabled = true
		mat.rim = 0.5
		mat.rim_tint = 0.0 if color.v > 0.5 else 0.8
		_mesh.material_override = mat
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.position.y = radius * 0.5
		_mesh.scale = Vector3.ONE * 0.1
		(_mesh.mesh as SphereMesh).radius = radius
		(_mesh.mesh as SphereMesh).height = radius * 2.0
		add_child(_mesh)
		var tw := _mesh.create_tween()
		tw.tween_property(_mesh, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		# Canister pop: a ground dust ring and a quick jet of puffs in the smoke's own colour.
		Vfx.shock_ring(self, radius * 1.1, Color(color.lightened(0.3), 0.5), 0.5, 0.08)
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 14, "life": 0.9, "size": Vector2(1.2, 1.2), "one_shot": true,
			"burst": 0.9, "shape": "point", "dir": Vector3.UP, "spread": 85.0, "vel": Vector2(radius * 0.8, radius * 2.0),
			"damping": 2.0, "scale": Vector2(0.7, 1.4), "spin": 40.0,
			"colors": Vfx.ramp([[0.0, Color(color, 0.0)], [0.12, Color(color, 0.8)], [1.0, Color(color, 0.0)]]),
			"pos": Vector3(0, 0.4, 0)})
		# Vision blocker (bots' line-of-sight rays); bullets and movement pass through.
		_body = StaticBody3D.new()
		_body.collision_layer = MASK_SMOKE
		_body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var sh := SphereShape3D.new()
		sh.radius = radius * 0.95
		cs.shape = sh
		cs.position.y = radius * 0.5
		_body.add_child(cs)
		add_child(_body)
		_billow = Vfx.smoke_billow(self, radius, color)
		Sfx.play_at("ab_smoke", global_position, 2.0)

	var _billow: Node3D

	## A thin dark shell with a faint glow and slow wisps: you can see all the way into it.
	func _build_hollow() -> void:
		var tint: Array = spec.get("color", [])
		if tint.size() == 3:
			color = Color(float(tint[0]), float(tint[1]), float(tint[2]))
		_mesh = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = radius
		sm.height = radius * 2.0
		sm.radial_segments = 24
		sm.rings = 12
		_mesh.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(color.lightened(0.25), 0.16)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.rim_enabled = true
		mat.rim = 1.0
		mat.rim_tint = 0.0
		mat.emission_enabled = true
		mat.emission = color.lightened(0.4)
		mat.emission_energy_multiplier = 0.5
		_mesh.material_override = mat
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mesh.position.y = radius * 0.55
		_mesh.scale = Vector3(1, 0.85, 1) * 0.1
		add_child(_mesh)
		_mesh.create_tween().tween_property(_mesh, "scale", Vector3(1, 0.85, 1), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 14, "life": 2.6, "size": Vector2(1.6, 1.6),
			"shape": "sphere", "radius": radius * 0.85, "dir": Vector3.UP, "spread": 30.0, "vel": Vector2(0.05, 0.25), "spin": 25.0,
			"scale": Vector2(0.8, 1.3),
			"colors": Vfx.ramp([[0.0, Color(color, 0.0)], [0.3, Color(color.lightened(0.1), 0.35)], [1.0, Color(color, 0.0)]]),
			"pos": Vector3(0, radius * 0.55, 0)})
		Sfx.play_at("ab_smoke", global_position, 2.0)

	func step(_dt: float) -> void:
		if _mesh != null and not hollow:
			_mesh.rotation.y += _dt * 0.12
		if hollow:
			if duration - t < FADE_SECONDS:
				var mk := clampf((duration - t) / FADE_SECONDS, 0.0, 1.0)
				(_mesh.material_override as StandardMaterial3D).albedo_color.a = 0.16 * mk
			return
		if _billow != null and duration - t < FADE_SECONDS:
			_billow.queue_free()
			_billow = null
		if duration - t < FADE_SECONDS:
			var k := clampf((duration - t) / FADE_SECONDS, 0.0, 1.0)
			var mat := _mesh.material_override as StandardMaterial3D
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color.a = k
			if k < 0.4:
				_body.collision_layer = 0


class AreaZone extends Effect:
	var radius := 4.0
	var delay := 0.0
	var _tick := 0.0
	var _started := false
	var _warn: Node3D
	var _beam: MeshInstance3D

	func build() -> void:
		radius = float(spec.radius)
		delay = float(spec.get("delay", 0.0))
		duration = delay + float(spec.duration)
		var orbital: bool = spec.get("style", "fire") == "orbital"
		if delay > 0.0:
			# The strike is on its way: a pulsing red ring on the ground and a beam coming down.
			_warn = Node3D.new()
			add_child(_warn)
			var ring := Vfx.ground_quad(_warn, Vfx.tex("ring"), radius, Color(1.0, 0.3, 0.25, 0.9), true, 0.06)
			ring.add_child(Vfx.Pulse.new(ring.material_override, 0.85, 0.15, 9.0))
			var disc := Vfx.ground_quad(_warn, Vfx.tex("soft"), radius, Color(1.0, 0.25, 0.2, 0.28), true, 0.05)
			disc.add_child(Vfx.Pulse.new(disc.material_override, 0.28, 0.1, 9.0))
			_beam = MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.25
			cm.bottom_radius = 0.6
			cm.height = 60.0
			cm.radial_segments = 10
			_beam.mesh = cm
			_beam.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.35, 0.25), 0.0, true)
			_beam.position.y = 30.0
			_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(_beam)
		else:
			_begin_burning()
		Sfx.play_at("ab_artillery" if orbital else "ab_fire", global_position, 2.0 if orbital else 1.0)

	func _begin_burning() -> void:
		_started = true
		var orbital: bool = spec.get("style", "fire") == "orbital"
		if _warn != null:
			_warn.queue_free()
			_warn = null
		if _beam != null:
			_beam.queue_free()
			_beam = null
		if orbital:
			Vfx.explosion(self, radius * 1.1)
		else:
			Vfx.shock_ring(self, radius * 0.9, Color(1.0, 0.6, 0.25, 0.8), 0.4, 0.1)
		Vfx.fire_patch(self, radius, float(spec.duration))

	func step(dt: float) -> void:
		if t < delay:
			if _beam != null:
				var m := _beam.material_override as StandardMaterial3D
				m.albedo_color.a = clampf(t / maxf(delay, 0.01), 0.0, 1.0) * 0.55
			return
		if not _started:
			_begin_burning()
		if not authority:
			return
		_tick -= dt
		if _tick > 0.0:
			return
		_tick = 0.25
		var c := caster()
		var heal := float(spec.get("heal_caster", 0.0))
		# Blaze: just touching the edge of his flames starts a heal that keeps going.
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
		Vfx.frost_patch(self, float(spec.radius), duration)

	func step(_dt: float) -> void:
		if not authority:
			return
		var owner_body := caster() if spec.has("caster") else null
		for b in bodies_in(float(spec.radius)):
			if spec.has("team") and (not enemy_of_team(b) or b == owner_body):
				continue   # e.g. Deon's trap only slows enemies
			b.status.apply("slow", 0.3, float(spec.slow))
			world._notify_status(b, "slow", 0.3, float(spec.slow))


class Barrier extends Effect:
	var segs: Array = []     # [{body, hp}]
	var _fortified := false
	var _mat: StandardMaterial3D

	func build() -> void:
		rotation.y = float(spec.yaw)
		_mat = StandardMaterial3D.new()
		var lock: bool = spec.get("style", "") == "lock"
		_mat.albedo_color = Color(1.0, 0.55, 0.2, 0.6) if lock else Color(0.45, 0.85, 1.0, 0.5)
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.emission_enabled = true
		_mat.emission = Color(1.0, 0.45, 0.1) if lock else Color(0.3, 0.7, 1.0)
		_mat.emission_energy_multiplier = 0.6
		_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat.rim_enabled = true
		_mat.rim = 1.0
		_mat.rim_tint = 0.2
		_mat.metallic = 0.3
		_mat.roughness = 0.1
		var edge := AbilityWorld.mat_unshaded(Color(0.8, 0.97, 1.0) if not lock else Color(1.0, 0.8, 0.5), 1.4, true)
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
			# Bright frame rails top and bottom, and a crystal shard rising from every second panel.
			for ry in [-0.5, 0.5]:
				var rail := MeshInstance3D.new()
				var rbm := BoxMesh.new()
				rbm.size = Vector3(w + 0.04, 0.07, 0.56)
				rail.mesh = rbm
				rail.material_override = edge
				rail.position.y = h * ry
				mi.add_child(rail)
			if i % 2 == 0:
				var shard := MeshInstance3D.new()
				var pm := PrismMesh.new()
				pm.size = Vector3(w * 0.6, 0.9, 0.35)
				shard.mesh = pm
				shard.material_override = _mat
				shard.position.y = h * 0.5 + 0.4
				mi.add_child(shard)
			# Grow the visual only: scaling physics bodies is unreliable.
			mi.scale = Vector3(1, 0.05, 1)
			var tw := mi.create_tween()
			tw.tween_property(mi, "scale", Vector3.ONE, 0.5).set_delay(i * 0.06)
			segs.append({"body": body, "hp": float(spec.health)})
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 30, "life": 0.9, "size": Vector2(0.18, 0.18), "one_shot": true, "burst": 0.6,
			"shape": "box", "radius": n * w * 0.5, "dir": Vector3.UP, "spread": 35.0, "vel": Vector2(1.5, 4.0), "gravity": Vector3(0, -6.0, 0),
			"colors": Vfx.ramp([[0.0, Color(0.85, 0.97, 1.0, 1.0)], [1.0, Color(0.4, 0.8, 1.0, 0.0)]]), "pos": Vector3(0, 0.1, 0)})
		Sfx.play_at("ab_lock" if str(spec.get("style", "")) == "lock" else "ab_wall", global_position, 2.0)

	func step(_dt: float) -> void:
		if spec.get("style", "") == "lock":
			return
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
		Sfx.play_at("ab_shatter", global_position, 0.0, 0.8)

	func on_event(event: String, data: Variant) -> void:
		if event == "break":
			_break(int(data))
		else:
			super.on_event(event, data)


## Gives an effect health and a hitbox so bullets can destroy it (Recon Gun ball, Seeker, zombies).
## Its `team` makes friendly bullets pass through. Returns the HealthComponent.
static func make_shootable(e: Node3D, hp: float, radius: float, offset := Vector3.ZERO) -> HealthComponent:
	var hc := HealthComponent.new()
	hc.max_health = maxi(1, int(hp))
	e.add_child(hc)
	hc.reset(0)
	var shape := SphereShape3D.new()
	shape.radius = radius
	e.add_child(Hitbox.make("body", e, shape, offset))
	return hc


class Projectile extends Effect:
	var vel := Vector3.ZERO
	var bounces := 0
	var team := -1
	var health: HealthComponent
	var _destroyed := false
	var _bolt: Node3D = null
	var _drive := 0.0               # seconds you can steer it ("drive" in its spec); your body stands still and can be shot
	var _driver: Node = null
	var _spin: Node3D = null        # a thrown grenade tumbles end over end
	var _hit_normal := Vector3.UP   # the surface it finally stopped on (a recon dart sticks into it)

	func build() -> void:
		vel = spec.vel
		# Leaves the hand: a dart's twang, anything thrown a whoosh.
		Sfx.play_at("ab_dart" if str(spec.get("look", "")) == "recon" else "ab_throw", global_position, 0.0)
		_drive = float(spec.get("drive", 0.0))
		if _drive > 0.0 and authority:
			var c := caster()
			if c is Player and c.health.alive:
				_driver = c
				c.drone = self
				set_meta("guided", true)
			else:
				_drive = 0.0
		bounces = int(spec.bounces)
		team = int(spec.get("team", -1))
		duration = 4.0
		var size := float(spec.get("size", 0.08))
		if float(spec.get("hp", 0.0)) > 0.0:
			health = AbilityWorld.make_shootable(self, float(spec.hp), maxf(size * 1.6, 0.3))
			health.died.connect(func(_i): _destroy())
		var look := str(spec.get("look", ""))
		if look == "recon":
			_bolt = AbilityModels.recon_bolt(1.15)
			add_child(_bolt)
			Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 14, "life": 0.35, "size": Vector2(0.09, 0.09), "shape": "point",
				"vel": Vector2(0.0, 0.2), "scale": Vector2(0.6, 1.2),
				"colors": Vfx.ramp([[0.0, Color(0.7, 0.95, 1.0, 1.0)], [1.0, Color(0.3, 0.7, 1.0, 0.0)]])})
			return
		if look == "fire":
			add_child(AbilityModels.fireball(0.15))
			return
		if look == "grenade":
			# Major's Stun Grenade flies as the canister he was holding, tumbling, with a fizz of blue sparks.
			_spin = AbilityModels.stun_grenade(1.6)
			add_child(_spin)
			Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 10, "life": 0.3, "size": Vector2(0.07, 0.07), "shape": "point",
				"vel": Vector2(0.2, 0.8), "spread": 180.0, "scale": Vector2(0.5, 1.0),
				"colors": Vfx.ramp([[0.0, Color(0.8, 0.95, 1.0, 1.0)], [1.0, Color(0.3, 0.6, 1.0, 0.0)]])})
			return
		if look == "molotov":
			# Major's bottle tumbles through the air, its rag burning.
			_spin = AbilityModels.molotov(1.7)
			add_child(_spin)
			Vfx.emitter(self, {"tex": Vfx.tex("flame"), "amount": 16, "life": 0.35, "size": Vector2(0.2, 0.28), "shape": "sphere", "radius": 0.05,
				"dir": Vector3.UP, "vel": Vector2(0.1, 0.5), "spin": 60.0, "scale": Vector2(0.6, 1.2),
				"colors": Vfx.ramp([[0.0, Color(1.0, 0.8, 0.4, 0.8)], [0.5, Color(1.0, 0.4, 0.08, 0.6)], [1.0, Color(0.4, 0.05, 0.0, 0.0)]])})
			return
		if look == "cloud":
			# Aria's smoke flies as a puff of cloud, like Jett's.
			Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 18, "life": 0.5, "size": Vector2(0.4, 0.4),
				"shape": "sphere", "radius": 0.1, "vel": Vector2(0.0, 0.2), "spin": 60.0, "scale": Vector2(0.7, 1.3),
				"colors": Vfx.ramp([[0.0, Color(0.92, 0.95, 1.0, 0.0)], [0.2, Color(0.92, 0.95, 1.0, 0.8)], [1.0, Color(0.9, 0.93, 1.0, 0.0)]])})
			return
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = size
		sm.height = size * 2.0
		m.mesh = sm
		var payload: Dictionary = spec.payload
		var col := Color(0.9, 0.9, 0.9)
		match str(payload.kind):
			"area": col = Color(1, 0.5, 0.2)
			"slow": col = Color(0.6, 0.8, 1.0)
			"shock": col = Color(0.5, 0.8, 1.0)
			"pulse": col = Color(1.0, 0.7, 0.3)
			"stun": col = Color(0.85, 0.9, 1.0)
		m.material_override = AbilityWorld.mat_unshaded(col)
		add_child(m)
		if size > 0.12:
			# Big enough to shoot: a glowing ring so it reads at a distance.
			var halo := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = size * 1.2
			tm.outer_radius = size * 1.5
			halo.mesh = tm
			halo.material_override = AbilityWorld.mat_unshaded(col, 0.8, true)
			add_child(halo)

	func _destroy() -> void:
		if _destroyed:
			return
		_release_driver()
		_destroyed = true
		Effects.impact(world, global_position, Vector3.UP)
		Sfx.play_at("ab_shatter", global_position, 0.0, 1.1)
		super.finish()     # gone: no payload

	func _release_driver() -> void:
		if _driver != null and is_instance_valid(_driver) and _driver.drone == self:
			_driver.drone = null
		_driver = null

	func step(dt: float) -> void:
		var from := global_position
		if _drive > 0.0:
			if _driver == null or not is_instance_valid(_driver) or not _driver.health.alive or t >= _drive:
				_drive = 0.0
				_release_driver()
			else:
				# Steer toward where you look, at a fixed speed, no gravity.
				var spd := vel.length()
				var want: Vector3 = _driver.aim_direction()
				vel = vel.normalized().slerp(want, clampf(dt * 4.0, 0.0, 1.0)).normalized() * spd
				if vel.length() > 0.5:
					look_at(global_position + vel, Vector3.UP if absf(vel.normalized().y) < 0.98 else Vector3.RIGHT)
		if _drive <= 0.0:
			vel.y -= float(spec.gravity) * dt
		var to := from + vel * dt
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if _bolt != null and vel.length() > 0.5:
			var fwd := vel.normalized()
			_bolt.look_at(global_position + fwd, Vector3.UP if absf(fwd.y) < 0.98 else Vector3.RIGHT)
		if _spin != null:
			_spin.rotate_x(-dt * 14.0)
		if hit.is_empty():
			global_position = to
			return
		_hit_normal = hit.normal
		if bounces > 0:
			bounces -= 1
			vel = vel.bounce(hit.normal) * 0.5
			global_position = hit.position + hit.normal * 0.05
			return
		global_position = hit.position + hit.normal * 0.05
		_land()

	func finish() -> void:
		if _destroyed:
			return
		_land()

	func _land() -> void:
		if is_queued_for_deletion() or _destroyed:
			return
		_release_driver()
		if authority:
			var payload: Dictionary = (spec.payload as Dictionary).duplicate(true)
			payload["pos"] = Vector3(global_position.x, maxf(global_position.y - 0.05, 0.0), global_position.z)
			if str(payload.get("look", "")) == "recon":
				# A recon dart sticks where it hit (wall or floor), tip in, like Sova's Recon Bolt.
				payload["pos"] = global_position
				payload["normal"] = _hit_normal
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
		Sfx.play_at("ab_blast", global_position, 0.0, 1.1)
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
	var team := -1
	var health: HealthComponent

	func build() -> void:
		_left = int(spec.pulses)
		team = int(spec.get("team", -1))
		duration = float(spec.interval) * _left + 0.5
		if float(spec.get("hp", 0.0)) > 0.0:
			# Recon Gun: the landed ball can be shot before it pings.
			var off := Vector3(0, 0.3, 0)
			if str(spec.get("look", "")) == "recon":
				var sn: Vector3 = spec.get("normal", Vector3.UP)
				off = sn.normalized() * 0.25 if sn.length() > 0.1 else off
			health = AbilityWorld.make_shootable(self, float(spec.hp), 0.35, off)
			health.died.connect(func(_i):
				Effects.impact(world, global_position + Vector3(0, 0.3, 0), Vector3.UP)
				finish())
		if str(spec.get("look", "")) == "recon":
			_stuck_dart()
			return
		var m := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.06
		cm.height = 0.6
		m.mesh = cm
		m.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.7, 0.3))
		m.position.y = 0.3
		add_child(m)

	## Scout's dart, stuck tip-first into the surface it hit, its blue ring glowing.
	func _stuck_dart() -> void:
		var n: Vector3 = spec.get("normal", Vector3.UP)
		n = n.normalized() if n.length() > 0.1 else Vector3.UP
		var dart := AbilityModels.recon_bolt(1.6)
		add_child(dart)
		# The bolt points down its -Z: aim it into the surface with the tip just buried.
		dart.position = n * 0.18
		var up := Vector3.UP if absf(n.y) < 0.98 else Vector3.RIGHT
		dart.look_at(global_position - n, up)
		var glow := MeshInstance3D.new()
		glow.mesh = AbilityModels.ball(0.07, 10)
		glow.material_override = AbilityWorld.mat_unshaded(Color(0.45, 0.85, 1.0), 0.55, true)
		glow.position = n * 0.3
		add_child(glow)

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
		var rr := float(spec.radius)
		var blue := Color(0.35, 0.75, 1.0)
		# A sonar wave across the floor...
		Vfx.shock_ring(self, rr, Color(blue, 0.95), 0.9, 0.1, 0.05)
		Vfx.shock_ring(self, rr * 0.7, Color(blue.lightened(0.4), 0.6), 0.9, 0.12, 0.05)
		# ...and a see-through dome of light sweeping out with it.
		var dome := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		dome.mesh = sm
		var mat := AbilityWorld.mat_unshaded(blue, 0.5, true)
		mat.albedo_color.a = 0.22
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		dome.material_override = mat
		dome.position.y = 0.3
		dome.scale = Vector3.ONE * 0.3
		add_child(dome)
		var tw := dome.create_tween()
		tw.set_parallel(true)
		tw.tween_property(dome, "scale", Vector3.ONE * rr, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(mat, "albedo_color:a", 0.0, 0.9)
		tw.chain().tween_callback(dome.queue_free)
		Sfx.play_at("ab_ping", global_position, 2.0)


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
		Sfx.play_at("ab_dart", from, 2.0, 1.2)


class Drone extends Effect:
	## Recon Drone: a small camera quadcopter. It flies out the way you aimed, hovers, marks the first enemy
	## it sees (revealed through walls) and keeps them marked until it expires (5 s) or is shot down.
	var health: HealthComponent
	var team := -1
	var stats: CombatantStats = null
	var _hitbox: Hitbox
	var _net_pos := Vector3.INF
	var _net_yaw := 0.0
	var _net_pitch := 0.0
	var _fly_dir := Vector3.FORWARD
	var _fly_left := 16.0
	var _hover_y := 0.0
	var _mark: Node = null
	var _scan_t := 0.0
	var _rotors: Array = []
	var _lamp: MeshInstance3D
	var _spin := 0.0
	var _body: Node3D = null
	var _pilot: Node = null          # the human flying it (Sova's Owl Drone): their camera rides on it
	var _vel := Vector3.ZERO
	const HOVER := 1.3               # flies this high over the floor under it
	const RADIUS := 0.35

	## A human player (on this phone, or a friend's phone via the host) flies it; bots let it fly itself.
	static func pilotable(c: Node) -> bool:
		if c == null or not is_instance_valid(c):
			return false
		if c is Player:
			return true
		return c is BotCombatant and (c as BotCombatant).controller == "remote"

	func piloted() -> bool:
		return _pilot != null

	func build() -> void:
		team = int(spec.get("team", -1))
		rotation.y = float(spec.get("yaw", 0.0))
		var d: Vector3 = spec.get("dir", Vector3.FORWARD)
		_fly_dir = Vector3(d.x, 0.0, d.z).normalized() if Vector2(d.x, d.z).length() > 0.05 else Vector3.FORWARD
		_fly_left = float(spec.get("range", 16.0))
		_hover_y = global_position.y + 0.35
		var body := AbilityModels.drone()
		add_child(body)
		_body = body
		_rotors = body.get_meta("rotors")
		_lamp = body.get_meta("lamp")
		health = HealthComponent.new()
		health.max_health = int(spec.get("health", 100))
		add_child(health)
		health.reset(0)
		health.died.connect(func(_i): finish())
		var shape := SphereShape3D.new()
		shape.radius = 0.38
		_hitbox = Hitbox.make("body", self, shape, Vector3.ZERO)
		add_child(_hitbox)
		Sfx.play_at("ab_drone", global_position, 0.0)
		# Its rotors buzz for as long as it flies, so anyone near can hear it coming.
		Sfx.loop_on(self, "ab_drone_loop", -2.0)
		if authority:
			var c := caster()
			if pilotable(c) and c.health.alive:
				_pilot = c
				c.drone = self
				set_meta("piloted", true)

	func _marked_ok() -> bool:
		return _mark != null and is_instance_valid(_mark) and "health" in _mark and _mark.health.alive

	func step(dt: float) -> void:
		_spin += dt * 60.0
		for r in _rotors:
			(r as Node3D).rotation.y = _spin
		if _lamp:
			_lamp.visible = fmod(t, 0.5) < 0.3
		if authority:
			var c := caster()
			if c == null or not c.health.alive:
				finish()
				return
			if _pilot != null:
				_fly(dt)
				return
			if _fly_left > 0.0:
				var move := _fly_dir * float(spec.get("speed", 14.0)) * dt
				var q := PhysicsRayQueryParameters3D.create(global_position, global_position + _fly_dir * (move.length() + 0.5), 1)
				if get_world_3d().direct_space_state.intersect_ray(q).is_empty():
					global_position += move
					_fly_left -= move.length()
				else:
					_fly_left = 0.0
			global_position.y = lerpf(global_position.y, _hover_y + sin(t * 3.0) * 0.06, clampf(dt * 4.0, 0.0, 1.0))
			_scan_t -= dt
			if not _marked_ok():
				_mark = null
				if _scan_t <= 0.0:
					_scan_t = 0.2
					_acquire()
			if _marked_ok():
				_mark.status.apply("revealed", maxf(duration - t, 0.0) + 0.35)
				var to: Vector3 = _mark.global_position + Vector3(0, 1.2, 0) - global_position
				rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), clampf(dt * 8.0, 0.0, 1.0))
				rotation.x = lerpf(rotation.x, asin(clampf(to.normalized().y, -0.9, 0.9)), clampf(dt * 8.0, 0.0, 1.0))
			else:
				rotation.y += dt * 0.9    # sweeping for a target
		elif _net_pos != Vector3.INF:
			global_position = global_position.lerp(_net_pos, clampf(dt * 15.0, 0.0, 1.0))
			rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(dt * 15.0, 0.0, 1.0))
			rotation.x = _net_pitch

	## Flown by its pilot: it turns with their view, moves with their move stick / keys (relative
	## to where it faces), slides along walls and keeps a set height over the floor below it.
	func _fly(dt: float) -> void:
		var aim: Vector3 = _pilot.aim_direction()
		var yaw := atan2(-aim.x, -aim.z)
		var pitch := asin(clampf(aim.y, -0.95, 0.95))
		rotation = Vector3(pitch, yaw, 0.0)
		var mv: Vector2 = PlayerInput.move if _pilot is Player else _pilot.get("drone_move")
		if mv.length() > 1.0:
			mv = mv.normalized()
		var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		var want := (right * mv.x + fwd * mv.y) * float(spec.get("pilot_speed", 7.5))
		_vel = _vel.lerp(want, clampf(dt * 7.0, 0.0, 1.0))
		var space := get_world_3d().direct_space_state
		var step_v := _vel * dt
		for _i in 2:
			if step_v.length() < 0.0001:
				break
			var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step_v + step_v.normalized() * RADIUS, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				global_position += step_v
				break
			# Slide along the wall instead of stopping dead.
			var n: Vector3 = hit.normal
			global_position = hit.position - step_v.normalized() * RADIUS
			step_v = (step_v - n * step_v.dot(n))
			_vel = _vel - n * _vel.dot(n)
		# Keep its height over the floor below (up stairs, off ledges).
		var down := PhysicsRayQueryParameters3D.create(global_position + Vector3(0, 0.4, 0), global_position - Vector3(0, 6.0, 0), 1)
		var g := space.intersect_ray(down)
		var target_y: float = (g.position.y + HOVER) if not g.is_empty() else global_position.y
		var up := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3(0, 0.6, 0), 1)
		var roof := space.intersect_ray(up)
		if not roof.is_empty():
			target_y = minf(target_y, roof.position.y - 0.45)
		global_position.y = lerpf(global_position.y, target_y + sin(t * 3.0) * 0.04, clampf(dt * 6.0, 0.0, 1.0))

	func time_left() -> float:
		return maxf(duration - t, 0.0)

	## Seen from its own camera: hide the drone's shell so it doesn't fill the pilot's view.
	func pilot_view() -> void:
		if _body and _body.visible:
			_body.visible = false

	## Nearest enemy within sight of the camera becomes the marked one.
	func _acquire() -> void:
		var best: Node = null
		var best_d := float(spec.get("scan_range", 40.0))
		var me := caster()
		for b in world._bodies():
			if b == me or not b.health.alive or not enemy_of_team(b):
				continue
			var d := global_position.distance_to(b.global_position)
			if d >= best_d:
				continue
			if not world._clear_line(global_position, b.global_position + Vector3(0, 1.3, 0), AbilityWorld.MASK_SMOKE) \
					and not world._clear_line(global_position, b.global_position + Vector3(0, 0.6, 0), AbilityWorld.MASK_SMOKE):
				continue
			best = b
			best_d = d
		if best != null:
			_mark = best
			Sfx.play_at("ab_ping", global_position, 0.0, 1.4)
			world.spawn({"kind": "beam", "from": global_position, "to": best.global_position + Vector3(0, 1.2, 0)})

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
	var _segments: Array = []     # per piece: [distance along the line, [its nodes], its vision blocker]
	var _slabs: Array = []        # the opaque body of each piece (shown as the fire reaches it)
	var _efk: Array = []          # Effekseer pieces: [distance along the line, emitter, playing] (Efk.on())
	var reach := 0.0              # how far the fire has raced out so far

	func build() -> void:
		rotation.y = float(spec.yaw)
		var length := float(spec.length)
		var n := maxi(int(ceil(length / 1.5)), 1)
		var efk := Efk.on()
		if efk:
			var pieces := maxi(roundi(length / Efk.FIREWALL_PIECE), 1)
			for i in pieces:
				var e := Efk.emitter(self, Efk.FIREWALL, Vector3(0, 0, (i + 0.5) * length / pieces))
				e.scale = Vector3(1.0, float(spec.height) / 4.5, length / pieces / Efk.FIREWALL_PIECE)
				_efk.append([i * length / pieces, e, false])
			for at in [0.0, length]:
				var e := Efk.emitter(self, Efk.FIREWALL_END, Vector3(0, 0, at))
				e.scale.y = float(spec.height) / 4.5
				_efk.append([at, e, false])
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
			var seg_len := length / n
			# The wall is solid to the eye as well: an opaque glowing slab under the flames, so
			# nothing at all shows through from either side (like Phoenix's Blaze).
			var slab := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.45, float(spec.height), seg_len + 0.04)
			if efk:
				bm.size = Vector3(0.4, float(spec.height) - 0.35, seg_len + (0.0 if i in [0, n - 1] else 0.04))   # its edges stay inside the flames
			slab.mesh = bm
			slab.material_override = AbilityWorld.fire_slab_material()
			slab.position = Vector3(0, bm.size.y * 0.5, z)
			slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(slab)
			_slabs.append(slab)
			var parts := Node3D.new()
			parts.position = Vector3(0, 0, z)
			add_child(parts)
			var h := float(spec.height)
			if not efk:
				Vfx.emitter(parts, {"tex": Vfx.tex("flame"), "amount": 20, "life": 0.85, "size": Vector2(1.1, h * 0.8),
					"shape": "box", "extents": Vector3(0.28, 0.05, seg_len * 0.55), "dir": Vector3.UP, "spread": 6.0,
					"vel": Vector2(0.8, 1.8), "gravity": Vector3(0, 1.5, 0), "scale": Vector2(0.8, 1.3),
					"scale_curve": Vfx.curve([[0, 0.6], [0.3, 1.0], [1, 0.25]]),
					"colors": Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.12, Color(1.0, 0.95, 0.8, 0.95)], [0.45, Color(1.0, 0.55, 0.2, 0.85)],
						[0.8, Color(0.55, 0.1, 0.02, 0.4)], [1.0, Color(0.2, 0.02, 0.0, 0.0)]]), "pos": Vector3(0, 0.05, 0)})
				Vfx.emitter(parts, {"tex": Vfx.tex("spark"), "amount": 5, "life": 1.3, "size": Vector2(0.16, 0.16),
					"shape": "box", "extents": Vector3(0.25, 0.1, seg_len * 0.5), "dir": Vector3.UP, "spread": 30.0, "vel": Vector2(1.5, 3.5),
					"gravity": Vector3(0, -1.0, 0), "scale": Vector2(0.5, 1.2), "damping": 0.4,
					"colors": Vfx.ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [0.6, Color(1.0, 0.5, 0.15, 0.9)], [1.0, Color(1.0, 0.2, 0.05, 0.0)]]),
					"pos": Vector3(0, 0.3, 0)})
				Vfx.emitter(parts, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 3, "life": 2.0, "size": Vector2(1.2, 1.2),
					"shape": "box", "extents": Vector3(0.2, 0.05, seg_len * 0.4), "dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.5, 1.0),
					"gravity": Vector3(0, 0.5, 0), "scale": Vector2(0.8, 1.4), "spin": 20.0, "scale_curve": Vfx.curve([[0, 0.5], [1, 1.4]]),
					"colors": Vfx.ramp([[0.0, Color(0.1, 0.09, 0.09, 0.0)], [0.25, Color(0.12, 0.11, 0.1, 0.3)], [1.0, Color(0.2, 0.19, 0.19, 0.0)]]),
					"pos": Vector3(0, h * 0.7, 0)})
			if i % 3 == 0:
				Vfx.glow(parts, Color(1.0, 0.55, 0.2), 2.0, 5.0, h * 0.5, 0.3, duration)
			var glow := Vfx.ground_quad(self, Vfx.tex("fire_floor"), 1.0, Color(1.0, 0.6, 0.3, 0.7), true, 0.04)
			(glow.mesh as QuadMesh).size = Vector2(1.6, seg_len + 0.3)
			glow.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
			glow.position = Vector3(0, 0.04, z)
			_segments.append([i * length / n, [parts, glow], b])
		_grow()
		Sfx.play_at("ab_firewall", global_position, 3.0)

	## Lights each piece as the front of the fire reaches it ("travel" 0 = all at once).
	func _grow() -> void:
		var speed := float(spec.get("travel", 0.0))
		reach = float(spec.length) if speed <= 0.0 else minf(t * speed, float(spec.length))
		for e in _efk:
			if not e[2] and reach >= float(e[0]):
				e[2] = true
				e[1].call("play")
			elif e[2] and duration - t < 0.35 and is_instance_valid(e[1]):
				e[1].call("stop_root")
		for seg in _segments:
			var lit: bool = reach >= float(seg[0])
			for node in seg[1]:
				node.visible = lit
			var si := _segments.find(seg)
			if si >= 0 and si < _slabs.size():
				(_slabs[si] as Node3D).visible = lit
			(seg[2] as StaticBody3D).collision_layer = MASK_SMOKE if lit and duration - t >= 0.6 else 0

	var _tick := 0.0

	func step(dt: float) -> void:
		_grow()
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
			if along < -0.5 or along > reach + 0.5:
				continue
			var side := (rel - fwd * along)
			side.y = 0.0
			if b == c:
				# Touching the wall (not just standing inside it) starts Blaze's heal.
				if side.length() <= 0.4 + AbilityWorld.TOUCH_MARGIN and float(spec.heal) > 0.0:
					AbilityWorld.start_fire_heal(world, b, float(spec.heal))
				continue
			if side.length() > 1.1:
				continue
			# Fire that runs inside or past a wall doesn't burn someone on the other side of it.
			var on_line := global_position + fwd * clampf(along, 0.0, reach) + Vector3.UP
			if not world._clear_line(on_line, Vector3(b.global_position.x, on_line.y, b.global_position.z), Ballistics.MASK_WORLD):
				continue
			if enemy_of_team(b):
				b.health.take_hit({"amount": maxi(1, int(round(float(spec.dps) * 0.25))), "zone": "body",
					"attacker": c.display_name if c else "Ability", "attacker_node": c, "weapon": spec.get("label", "Firewall"),
					"from": global_position})


class Curveball extends Effect:
	## Blaze's Flashorb, thrown like Phoenix's Curveball: it leaves the hand flying straight and fast,
	## hooks hard to the side it was thrown, and pops on a fixed fuse. It never pops on contact:
	## it bounces off walls and the floor (thrown at your feet it skips up in a short hop) and
	## flashes wherever it is when the fuse runs out.
	var vel := Vector3.ZERO
	var _bounced := 0
	var _grav := 0.0
	const MAX_BOUNCES := 4
	const BOUNCE_KEEP := 0.45      # speed kept off a bounce
	const HOP_GRAVITY := 14.0      # pulls the hop back down after it has bounced
	const POP_CLEAR := 0.3         # pops at least this far off the surface it last touched

	func build() -> void:
		vel = spec.vel
		duration = float(spec.pop) + 0.05
		Sfx.play_at("ab_throw", global_position, 0.0, 1.2)
		# Blaze's Flashorb flies as a ball of fire (like Phoenix's Curveball), trailing flames.
		add_child(AbilityModels.fireball(0.12))

	func step(dt: float) -> void:
		# Curve sideways over its short flight (the hook lessens once it has bounced).
		var rate := deg_to_rad(float(spec.curve)) / maxf(float(spec.pop), 0.05) * float(spec.side)
		if _bounced > 0:
			rate *= 0.35
		vel = vel.rotated(Vector3.UP, -rate * dt)
		vel.y -= _grav * dt
		var to := global_position + vel * dt
		var q := PhysicsRayQueryParameters3D.create(global_position, to, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			global_position = to
			return
		# Bounce: reflect, lose most of the speed, then fall like a ball.
		_bounced += 1
		vel = vel.bounce(hit.normal) * BOUNCE_KEEP
		if hit.normal.y > 0.6:
			# Off the floor: a small, quick hop up.
			vel.y = maxf(vel.y, 2.6)
		_grav = HOP_GRAVITY
		global_position = hit.position + hit.normal * 0.12
		if _bounced >= MAX_BOUNCES:
			vel = Vector3.ZERO
			_grav = 0.0

	func finish() -> void:
		if is_queued_for_deletion():
			return
		if authority:
			world.flash_pop(_pop_spot(), float(spec.blind), float(spec.range), caster())
		queue_free()

	## Lift the pop clear of the floor so anyone who can see the orb sees the flash.
	func _pop_spot() -> Vector3:
		var p := global_position
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.05, 0), p - Vector3(0, POP_CLEAR, 0), 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			p.y = hit.position.y + POP_CLEAR
		return p

	func bounced() -> int:
		return _bounced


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
		Vfx.flash_pop(self, 2.2, Color(1.0, 0.97, 0.88))
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 16, "life": 0.45, "size": Vector2(0.9, 0.9), "one_shot": true, "burst": 1.0,
			"shape": "point", "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(6.0, 10.0), "damping": 4.0, "scale": Vector2(2.0, 4.0),
			"colors": Vfx.ramp([[0.0, Color(1.0, 1.0, 0.95, 1.0)], [1.0, Color(1.0, 0.9, 0.6, 0.0)]])})
		Sfx.play_at("ab_flash_pop", global_position, 4.0)


class FlashCharge extends Effect:
	## Tremor's Shatterflash: a charge stuck to the near side of the wall, a growing glow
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
		Sfx.play_at("ab_flash_charge", global_position, 2.0, 0.8)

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

	func build() -> void:
		_dir = (spec.dir as Vector3).normalized()
		duration = float(spec.range) / maxf(float(spec.speed), 1.0)
		# A rolling wave of shadow (Omen's Paranoia): dark purple smoke with violet glints, no solid shape.
		var w := float(spec.width)
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 46, "life": 0.7, "size": Vector2(1.1, 1.1),
			"shape": "box", "extents": Vector3(w * 0.5, 0.9, 0.25), "dir": Vector3.BACK, "spread": 30.0, "vel": Vector2(0.5, 1.6),
			"spin": 50.0, "scale": Vector2(0.8, 1.5), "scale_curve": Vfx.curve([[0, 0.5], [0.3, 1.0], [1, 0.7]]),
			"colors": Vfx.ramp([[0.0, Color(0.08, 0.02, 0.13, 0.0)], [0.2, Color(0.1, 0.03, 0.16, 0.8)], [1.0, Color(0.05, 0.0, 0.08, 0.0)]])})
		Vfx.emitter(self, {"tex": Vfx.tex("soft"), "amount": 18, "life": 0.45, "size": Vector2(0.25, 0.25), "shape": "box",
			"extents": Vector3(w * 0.5, 0.9, 0.2), "vel": Vector2(0.0, 0.4), "scale": Vector2(0.6, 1.3),
			"colors": Vfx.ramp([[0.0, Color(0.55, 0.2, 1.0, 0.0)], [0.4, Color(0.6, 0.25, 1.0, 0.7)], [1.0, Color(0.4, 0.1, 0.8, 0.0)]])})
		look_at(global_position + Vector3(_dir.x, 0.0001, _dir.z), Vector3.UP)
		Sfx.play_at("ab_dread", global_position, 3.0)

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
		m.scale = Vector3(2.4, 2.4, 1.2)
		add_child(m)
		# Charge pack: three blinking cells and crackling sparks, plus a pulsing warning ring where it will go off.
		for k in 3:
			var cell := MeshInstance3D.new()
			var cm := SphereMesh.new()
			cm.radius = 0.07
			cm.height = 0.14
			cell.mesh = cm
			var cmat := AbilityWorld.mat_unshaded(Color(1.0, 0.85, 0.4), 1.5, true)
			cell.material_override = cmat
			cell.position = Vector3((k - 1) * 0.2, 0.0, 0.1)
			add_child(cell)
			var ctw := cell.create_tween().set_loops()
			ctw.tween_property(cmat, "albedo_color:a", 0.2, 0.18).set_delay(k * 0.08)
			ctw.tween_property(cmat, "albedo_color:a", 1.0, 0.18)
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 14, "life": 0.5, "size": Vector2(0.14, 0.14), "shape": "point",
			"dir": Vector3.UP, "spread": 180.0, "vel": Vector2(0.5, 1.8), "gravity": Vector3(0, -4.0, 0), "scale": Vector2(0.5, 1.4),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [1.0, Color(1.0, 0.4, 0.1, 0.0)]])})
		var wr := Vfx.ground_quad(self, Vfx.tex("ring"), float(spec.radius), Color(1.0, 0.6, 0.25, 0.8), true, 0.06)
		wr.global_position = Vector3((spec.center as Vector3).x, 0.06, (spec.center as Vector3).z)
		wr.add_child(Vfx.Pulse.new(wr.material_override, 0.8, 0.2, 10.0))
		Sfx.play_at("ab_charge", global_position, 2.0)

	func step(_dt: float) -> void:
		if _left <= 0 or t < _next:
			return
		_left -= 1
		_next = t + float(spec.interval)
		var center: Vector3 = spec.center
		world.spawn({"kind": "shock", "pos": center, "radius": spec.radius, "damage": 0.0, "team": spec.team, "caster": spec.caster})
		var ar := float(spec.radius)
		var lc := to_local(Vector3(center.x, 0.1, center.z))
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 14, "life": 1.3, "size": Vector2(1.6, 1.6), "one_shot": true,
			"burst": 0.8, "shape": "disc", "radius": ar * 0.6, "dir": Vector3.UP, "spread": 50.0, "vel": Vector2(1.0, 3.0), "spin": 30.0,
			"scale": Vector2(1.0, 1.8), "colors": Vfx.ramp([[0.0, Color(0.6, 0.5, 0.4, 0.0)], [0.2, Color(0.6, 0.5, 0.4, 0.6)], [1.0, Color(0.5, 0.42, 0.34, 0.0)]]),
			"pos": lc})
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 24, "life": 0.9, "size": Vector2(0.25, 0.25), "one_shot": true, "burst": 0.9,
			"shape": "disc", "radius": ar * 0.4, "dir": Vector3.UP, "spread": 40.0, "vel": Vector2(3.0, 8.0), "gravity": Vector3(0, -16.0, 0),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.8, 0.4, 1.0)], [1.0, Color(0.6, 0.3, 0.1, 0.0)]]), "pos": lc})
		if not authority:
			return
		var c := caster()
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b) or b == c:
				continue
			if b.global_position.distance_to(Vector3(center.x, b.global_position.y, center.z)) <= float(spec.radius) \
					and absf(b.global_position.y - center.y) < 2.5:
				b.health.take_hit({"amount": int(spec.damage), "zone": "body", "attacker": c.display_name if c else "Ability",
					"attacker_node": c, "weapon": spec.get("label", "Seismic Charge"), "from": center})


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
		var mat := AbilityWorld.mat_unshaded(Color(0.6, 0.3, 0.08), 0.32)
		m.material_override = mat
		m.position = Vector3(0, 0.05, length * 0.5)
		# Glowing cracks creeping along the ground, with dust seeping out of them.
		var cr := Vfx.ground_quad(self, Vfx.tex("fire_floor"), 1.0, Color(1.0, 0.55, 0.15, 0.9), true, 0.07)
		cr.scale = Vector3(w * 0.5, 1.0, length * 0.5)
		cr.position.z = length * 0.5
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": clampi(int(length * 2.0), 12, 40), "life": 1.4,
			"size": Vector2(0.9, 0.9), "shape": "box", "radius": 0.5, "dir": Vector3.UP, "spread": 25.0, "vel": Vector2(0.2, 0.9),
			"scale": Vector2(0.8, 1.5), "spin": 25.0,
			"colors": Vfx.ramp([[0.0, Color(0.6, 0.45, 0.3, 0.0)], [0.3, Color(0.6, 0.45, 0.3, 0.5)], [1.0, Color(0.5, 0.4, 0.3, 0.0)]]),
			"pos": Vector3(0, 0.15, length * 0.5)})
		# Cracks pulse brighter as the quake is about to hit.
		var tw := m.create_tween().set_loops(int(ceil(float(spec.delay) / 0.3)))
		tw.tween_property(mat, "albedo_color:a", 0.6, 0.15)
		tw.tween_property(mat, "albedo_color:a", 0.3, 0.15)
		add_child(m)
		# Local +Z runs along the quake: look_at points -Z, so look the opposite way.
		look_at(global_position - Vector3(dir.x, 0, dir.z), Vector3.UP)
		Sfx.play_at("ab_quake", global_position, 4.0)

	func step(_dt: float) -> void:
		if _fired or t < float(spec.delay):
			return
		_fired = true
		Sfx.play_at("ab_quake", global_position + (spec.dir as Vector3) * float(spec.length) * 0.5, 0.0, 0.8)
		var qlen := float(spec.length)
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 40, "life": 0.9, "size": Vector2(0.3, 0.3), "one_shot": true, "burst": 0.6,
			"shape": "box", "radius": 0.6, "dir": Vector3.UP, "spread": 35.0, "vel": Vector2(4.0, 9.0), "gravity": Vector3(0, -18.0, 0),
			"scale": Vector2(0.6, 1.6), "colors": Vfx.ramp([[0.0, Color(1.0, 0.8, 0.4, 1.0)], [1.0, Color(0.6, 0.3, 0.1, 0.0)]]),
			"pos": Vector3(0, 0.2, qlen * 0.5)})
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 20, "life": 1.8, "size": Vector2(2.0, 2.0), "one_shot": true,
			"burst": 0.7, "shape": "box", "radius": 0.8, "dir": Vector3.UP, "spread": 40.0, "vel": Vector2(1.0, 3.5), "spin": 30.0,
			"scale": Vector2(1.0, 2.0), "colors": Vfx.ramp([[0.0, Color(0.55, 0.45, 0.35, 0.0)], [0.2, Color(0.55, 0.45, 0.35, 0.7)], [1.0, Color(0.5, 0.42, 0.34, 0.0)]]),
			"pos": Vector3(0, 0.3, qlen * 0.5)})
		Vfx.glow(self, Color(1.0, 0.6, 0.25), 3.0, qlen * 0.8, 0.5, 0.0, 0.5)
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
			# A short hop off the floor (Valorant's Rolling Thunder): never a second launch in the air.
			if float(spec.knockup) > 0.0 and (not b.has_method("is_on_floor") or b.is_on_floor()):
				b.apply_impulse("up", Vector3.UP * float(spec.knockup), 0.0)


class Trap extends Effect:
	var health: HealthComponent
	var team := -1
	var stats: CombatantStats = null
	var _target: Node3D = null
	var _arm_left := -1.0
	var armed := false            # it has spotted someone: it's being used and can't be picked up
	var _scan := 0.0
	var _light: MeshInstance3D

	func build() -> void:
		duration = 9999.0
		team = int(spec.team)
		Sfx.play_at("ab_trap", global_position, 0.0)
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
		# Tripod legs, a sensor mast and a slow gold scan ring so the device reads from across the room.
		for k in 3:
			var leg := MeshInstance3D.new()
			var lgm := CylinderMesh.new()
			lgm.top_radius = 0.012
			lgm.bottom_radius = 0.02
			lgm.height = 0.3
			leg.mesh = lgm
			leg.material_override = shell
			var la := k * TAU / 3.0
			leg.position = Vector3(cos(la) * 0.14, 0.12, sin(la) * 0.14)
			leg.rotation = Vector3(sin(la) * 0.5, 0.0, -cos(la) * 0.5)
			add_child(leg)
		var mast := MeshInstance3D.new()
		var mm := CylinderMesh.new()
		mm.top_radius = 0.01
		mm.bottom_radius = 0.02
		mm.height = 0.45
		mast.mesh = mm
		mast.material_override = shell
		mast.position.y = 0.38
		add_child(mast)
		var scan := Vfx.ground_quad(self, Vfx.tex("ring"), float(spec.detect) * 0.5, Color(1.0, 0.8, 0.3, 0.5), true, 0.05)
		scan.add_child(Vfx.Pulse.new(scan.material_override, 0.5, 0.1, 5.0))
		Vfx.glow(self, Color(1.0, 0.8, 0.35), 0.6, 2.5, 0.3, 0.0, 9999.0)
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
				armed = true
				_arm_left = float(spec.arm)
				b.status.apply("revealed", float(spec.reveal))
				Sfx.play_at("ab_alert", global_position, 4.0)
				world.effect_event.emit(int(spec.id), "armed", null)
				_light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.2, 0.15))
				return

	func on_event(event: String, data: Variant) -> void:
		if event == "armed":
			armed = true
			_light.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.2, 0.15))
			Sfx.play_at("ab_alert", global_position, 4.0)
		else:
			super.on_event(event, data)


class Anchor extends Effect:
	## Deon's teleport anchor: a small device on the floor with a gold ring and beacon.
	func build() -> void:
		duration = 9999.0
		Sfx.play_at("ab_tele_in", global_position, -2.0, 1.5)    # the rift opens with a soft electric pop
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
		# A faint gold beam rising from the beacon and a ring that ripples out of it.
		var beam := MeshInstance3D.new()
		var bcm := CylinderMesh.new()
		bcm.top_radius = 0.05
		bcm.bottom_radius = 0.18
		bcm.height = 2.2
		beam.mesh = bcm
		var bmat := AbilityWorld.mat_unshaded(Color(1.0, 0.8, 0.35), 0.8, true)
		bmat.albedo_color.a = 0.28
		beam.material_override = bmat
		beam.position.y = 1.1
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)
		Vfx.glow(self, Color(1.0, 0.8, 0.35), 0.8, 3.0, 0.5, 0.0, 9999.0)
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 8, "life": 1.6, "size": Vector2(0.1, 0.1), "shape": "disc", "radius": 0.3,
			"dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.3, 0.8), "scale": Vector2(0.5, 1.2),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.85, 0.4, 0.0)], [0.3, Color(1.0, 0.85, 0.4, 0.9)], [1.0, Color(1.0, 0.7, 0.2, 0.0)]]),
			"pos": Vector3(0, 0.1, 0)})

	func on_event(event: String, data: Variant) -> void:
		if event == "move":
			global_position = data
		else:
			super.on_event(event, data)


class TeleBurst extends Effect:
	## Teleport effects. phase "charge": energy spirals up round the feet; "out": the body breaks apart into a
	## burst of wisps and smoke; "in": the arrival blast. style "void" = Vatic's purple veil, "zap" = Deon's gold/cyan rift.
	func build() -> void:
		var zap: bool = spec.get("style", "void") == "zap"
		var core := Color(1.0, 0.82, 0.35) if zap else Color(0.7, 0.4, 1.0)
		var edge := Color(0.35, 0.9, 1.0) if zap else Color(0.3, 0.08, 0.6)
		var dark := Color(0.12, 0.3, 0.42) if zap else Color(0.1, 0.03, 0.18)
		var wisp := Vfx.ramp([[0.0, Color(core, 0.0)], [0.2, Color(core, 0.9)], [0.6, Color(edge, 0.6)], [1.0, Color(edge, 0.0)]])
		var phase := str(spec.get("phase", "out"))
		match phase:
			"charge":
				Vfx.emitter(self, {"tex": Vfx.tex("soft"), "amount": 30, "life": 0.8, "size": Vector2(0.45, 0.45), "shape": "disc",
					"radius": 1.0, "inner": 0.8, "dir": Vector3.UP, "spread": 4.0, "vel": Vector2(0.8, 2.2), "scale": Vector2(0.5, 1.1),
					"scale_curve": Vfx.curve([[0, 0.3], [0.4, 1.0], [1, 0.1]]), "colors": wisp, "pos": Vector3(0, 0.05, 0)})
				Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 18, "life": 0.9, "size": Vector2(0.12, 0.12), "shape": "disc",
					"radius": 0.9, "inner": 0.5, "dir": Vector3.UP, "spread": 10.0, "vel": Vector2(1.0, 3.0), "scale": Vector2(0.5, 1.4),
					"colors": Vfx.ramp([[0.0, Color(core, 1.0)], [1.0, Color(edge, 0.0)]]), "pos": Vector3(0, 0.05, 0)})
				Vfx.shock_ring(self, 1.5, Color(core, 0.9), 0.55, 0.06, 1.0)
				var tw := get_tree().create_timer(0.3)
				tw.timeout.connect(func(): if is_instance_valid(self): Vfx.shock_ring(self, 1.3, Color(edge, 0.9), 0.5, 0.07, 1.0))
				Vfx.glow(self, core, 1.6, 4.0, 0.8, 0.2, duration)
			"out":
				Vfx.emitter(self, {"tex": Vfx.tex("soft"), "amount": 46, "life": 0.9, "size": Vector2(0.55, 0.55), "one_shot": true,
					"burst": 0.95, "shape": "sphere", "radius": 0.35, "dir": Vector3.UP, "spread": 70.0, "vel": Vector2(0.8, 3.2),
					"gravity": Vector3(0, 1.2, 0), "damping": 1.2, "scale": Vector2(0.5, 1.2), "colors": wisp, "pos": Vector3(0, 1.0, 0)})
				Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 16, "life": 1.3, "size": Vector2(1.5, 1.5),
					"one_shot": true, "burst": 0.9, "shape": "sphere", "radius": 0.4, "dir": Vector3.UP, "spread": 60.0,
					"vel": Vector2(0.3, 1.3), "gravity": Vector3(0, 0.6, 0), "scale": Vector2(0.8, 1.5), "spin": 40.0,
					"scale_curve": Vfx.curve([[0, 0.4], [1, 1.4]]),
					"colors": Vfx.ramp([[0.0, Color(dark, 0.0)], [0.15, Color(dark, 0.85)], [1.0, Color(edge, 0.0)]]),
					"pos": Vector3(0, 0.9, 0)})
				Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 28, "life": 0.8, "size": Vector2(0.14, 0.14), "one_shot": true,
					"burst": 1.0, "shape": "sphere", "radius": 0.3, "dir": Vector3.UP, "spread": 120.0, "vel": Vector2(1.5, 5.0),
					"gravity": Vector3(0, -2.0, 0), "damping": 0.8, "scale": Vector2(0.5, 1.3),
					"colors": Vfx.ramp([[0.0, Color(core, 1.0)], [1.0, Color(edge, 0.0)]]), "pos": Vector3(0, 1.0, 0)})
				Vfx.shock_ring(self, 2.4, Color(core, 0.9), 0.5, 0.08)
				Vfx.glow(self, core, 3.5, 5.0, 1.0, 0.0, 0.6).fade_in = 0.03
			_:
				# Arrival: a pillar of light drops in, then bursts outward along the ground.
				var pillar := MeshInstance3D.new()
				var pm := CylinderMesh.new()
				pm.top_radius = 0.5
				pm.bottom_radius = 0.65
				pm.height = 4.0
				pm.radial_segments = 16
				pm.rings = 1
				pillar.mesh = pm
				pillar.material_override = AbilityWorld.mat_unshaded(core, 0.55, true)
				pillar.position.y = 2.0
				add_child(pillar)
				var ptw := pillar.create_tween().set_parallel(true)
				ptw.tween_property(pillar, "scale", Vector3(0.05, 1.0, 0.05), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				ptw.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.45)
				ptw.chain().tween_callback(pillar.queue_free)
				Vfx.emitter(self, {"tex": Vfx.tex("soft"), "amount": 40, "life": 0.9, "size": Vector2(0.55, 0.55), "one_shot": true,
					"burst": 0.95, "shape": "disc", "radius": 0.3, "dir": Vector3.UP, "spread": 80.0, "vel": Vector2(1.5, 4.0),
					"gravity": Vector3(0, 0.5, 0), "damping": 1.5, "scale": Vector2(0.5, 1.2), "colors": wisp, "pos": Vector3(0, 0.15, 0)})
				Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 14, "life": 1.2, "size": Vector2(1.4, 1.4),
					"one_shot": true, "burst": 0.9, "shape": "disc", "radius": 0.4, "dir": Vector3.UP, "spread": 85.0,
					"vel": Vector2(1.0, 2.6), "gravity": Vector3(0, 0.4, 0), "damping": 1.2, "scale": Vector2(0.8, 1.4), "spin": 40.0,
					"colors": Vfx.ramp([[0.0, Color(dark, 0.0)], [0.15, Color(dark, 0.8)], [1.0, Color(edge, 0.0)]]),
					"pos": Vector3(0, 0.2, 0)})
				Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 24, "life": 0.7, "size": Vector2(0.14, 0.14), "one_shot": true,
					"burst": 1.0, "shape": "disc", "radius": 0.3, "dir": Vector3.UP, "spread": 60.0, "vel": Vector2(2.0, 6.0),
					"gravity": Vector3(0, -6.0, 0), "scale": Vector2(0.5, 1.3),
					"colors": Vfx.ramp([[0.0, Color(core, 1.0)], [1.0, Color(edge, 0.0)]]), "pos": Vector3(0, 0.2, 0)})
				Vfx.shock_ring(self, 3.0, Color(core, 0.95), 0.55, 0.08)
				Vfx.shock_ring(self, 1.8, Color(edge, 0.9), 0.4, 0.09)
				Vfx.glow(self, core, 4.0, 6.0, 1.0, 0.0, 0.7).fade_in = 0.03


class TeleportMarker extends Effect:
	func build() -> void:
		var fire: bool = spec.get("style", "") == "fire"
		var col := Color(1.0, 0.5, 0.2) if fire else Color(0.35, 0.2, 0.5)
		if spec.get("style2", "") == "zap":
			col = Color(1.0, 0.78, 0.3)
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



# =============================================================================
# IRONX kits
# =============================================================================

## Expanding ring + particles used by the burst-style abilities.
static func ring_fx(parent: Node3D, radius: float, col: Color, time := 0.6, y := 0.1) -> void:
	Vfx.shock_ring(parent, radius, Color(col, 0.9), time, y)


static func particles(parent: Node3D, col: Color, amount: int, radius: float, up: float, life := 0.9, size := 0.25) -> CPUParticles3D:
	var pt := CPUParticles3D.new()
	pt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
	pt.amount = amount
	pt.lifetime = life
	pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	pt.emission_sphere_radius = radius
	pt.direction = Vector3.UP
	pt.spread = 25.0
	pt.gravity = Vector3(0, up, 0)
	pt.initial_velocity_min = 0.5
	pt.initial_velocity_max = 2.5
	var sm := SphereMesh.new()
	sm.radius = size * 0.5
	sm.height = size
	sm.radial_segments = 6
	sm.rings = 3
	pt.mesh = sm
	pt.material_override = AbilityWorld.mat_unshaded(col, 0.85, true)
	parent.add_child(pt)
	return pt


class GustBurst extends Effect:
	## Aria's Enraged Gust: a straight blast of wind. The strip on the floor is exactly what it hits.
	var _swirls: Dictionary = {}    # body -> particles following it while it's in the air

	func build() -> void:
		duration = float(spec.float) + 0.3
		var length := float(spec.length)
		var w := float(spec.width)
		var dir: Vector3 = spec.dir
		# Local +Z runs along the gust (look_at points -Z, so look the opposite way).
		look_at(global_position - Vector3(dir.x, 0, dir.z), Vector3.UP)
		var strip := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w, 0.04, 1.0)
		strip.mesh = bm
		var smat := AbilityWorld.mat_unshaded(Color(0.7, 0.95, 1.0), 0.5)
		strip.material_override = smat
		strip.position = Vector3(0, 0.06, 0.5)
		strip.scale = Vector3(1, 1, 0.05)
		add_child(strip)
		# The strip shoots out to full length, then fades.
		var tw := strip.create_tween()
		tw.set_parallel(true)
		tw.tween_property(strip, "scale:z", length, 0.25)
		tw.tween_property(strip, "position:z", length * 0.5, 0.25)
		tw.tween_property(smat, "albedo_color:a", 0.0, 1.4).set_delay(0.5)
		# Thin wind streaks racing down the line. They start a few metres out so they don't fill her screen.
		var pt := AbilityWorld.particles(self, Color(0.85, 0.97, 1.0), 70, 0.4, 0.0, 0.5, 0.1)
		var streak := BoxMesh.new()
		streak.size = Vector3(0.025, 0.025, 0.9)
		pt.mesh = streak
		pt.material_override = AbilityWorld.mat_unshaded(Color(0.85, 0.97, 1.0), 0.55)
		pt.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		pt.emission_box_extents = Vector3(w * 0.5, 0.7, (length - 3.0) * 0.5)
		pt.position = Vector3(0, 1.0, (length + 3.0) * 0.5)
		pt.direction = Vector3(0, 0, 1)
		pt.spread = 2.0
		pt.initial_velocity_min = 8.0
		pt.initial_velocity_max = 14.0
		pt.one_shot = true
		pt.explosiveness = 0.6
		Sfx.play_at("ab_gust", global_position, 5.0)
		if not authority:
			return
		var c := caster()
		for b in world._bodies():
			if not b.health.alive or b == c or not enemy_of_team(b):
				continue
			if covers(b.global_position):
				b.status.apply("float", float(spec.float), 1.0, c)
				world._notify_status(b, "float", float(spec.float), 1.0)

	## True if a point is inside the strip (walls don't stop the wind, like Tremor's line).
	func covers(point: Vector3, margin := 0.0) -> bool:
		var dir: Vector3 = spec.dir
		var rel := point - global_position
		rel.y = 0.0
		var along := rel.dot(dir)
		return along >= -margin and along <= float(spec.length) + margin \
			and (rel - dir * along).length() <= float(spec.width) * 0.5 + margin

	func step(_dt: float) -> void:
		# Visual only (works on every phone): wind swirls around anyone hanging in the air along the line.
		for b in world._bodies():
			var airborne: bool = b.health.alive and b.global_position.y > global_position.y + 0.6 \
				and covers(b.global_position, 2.0)
			if airborne and not _swirls.has(b):
				var pt := AbilityWorld.particles(self, Color(0.85, 0.97, 1.0), 24, 0.6, 1.5, 0.6, 0.12)
				pt.top_level = true
				_swirls[b] = pt
			elif not airborne and _swirls.has(b):
				(_swirls[b] as Node).queue_free()
				_swirls.erase(b)
		for b in _swirls:
			if is_instance_valid(b):
				(_swirls[b] as Node3D).global_position = b.global_position + Vector3(0, 0.4, 0)


## Blaze's Blessing of the Holyfire: flames swirl around him while it lasts.
class HolyfireAura extends Effect:
	var _pt: CPUParticles3D

	func build() -> void:
		if Efk.on():
			Efk.play(self, Efk.HOLYFIRE, Vector3.ONE, duration)
		else:
			_pt = Vfx.emitter(self, {"tex": Vfx.tex("flame"), "amount": 22, "life": 0.8, "size": Vector2(0.7, 1.1),
				"shape": "sphere", "radius": 0.45, "dir": Vector3.UP, "spread": 20.0, "vel": Vector2(0.5, 1.4),
				"gravity": Vector3(0, 1.6, 0), "scale": Vector2(0.7, 1.2), "scale_curve": Vfx.curve([[0, 0.6], [0.3, 1.0], [1, 0.2]]),
				"colors": Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.12, Color(1.0, 0.97, 0.8, 0.9)], [0.45, Color(1.0, 0.7, 0.25, 0.8)],
					[1.0, Color(0.9, 0.3, 0.05, 0.0)]]), "pos": Vector3(0, 0.9, 0), "local": true})
			Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 14, "life": 1.2, "size": Vector2(0.14, 0.14), "shape": "sphere", "radius": 0.5,
				"dir": Vector3.UP, "spread": 40.0, "vel": Vector2(0.5, 1.6), "gravity": Vector3(0, 0.4, 0), "scale": Vector2(0.5, 1.2),
				"colors": Vfx.ramp([[0.0, Color(1.0, 0.95, 0.6, 1.0)], [1.0, Color(1.0, 0.6, 0.2, 0.0)]]), "pos": Vector3(0, 1.0, 0), "local": true})
		Vfx.glow(self, Color(1.0, 0.7, 0.3), 1.6, 4.0, 1.0, 0.25, duration)
		Sfx.play_at("ab_fire", global_position, 2.0, 0.8)

	func step(_dt: float) -> void:
		var c := caster()
		if c == null or not c.health.alive:
			if authority:
				finish()
			return
		global_position = c.global_position


## Major's Stun Grenade: a bang that deafens and dazes everyone close who can see it.
class StunBurst extends Effect:
	func build() -> void:
		duration = 0.8
		var r := float(spec.radius)
		Vfx.flash_pop(self, r)
		var flash := OmniLight3D.new()
		flash.light_color = Color(0.9, 0.95, 1.0)
		flash.light_energy = 6.0
		flash.omni_range = r * 1.5
		flash.position.y = 0.6
		add_child(flash)
		flash.create_tween().tween_property(flash, "light_energy", 0.0, 0.4)
		Sfx.play_at("ab_stun", global_position, 4.0)
		if not authority:
			return
		var stun := float(spec.stun)
		var c := caster()
		for b in bodies_in(r, 3.0):
			if not enemy_of_team(b) and b != c:
				continue     # the blast catches you too, if you are close
			var near := Vector2(b.global_position.x - global_position.x, b.global_position.z - global_position.z).length() < 2.5
			if not near and not world._clear_line(global_position + Vector3(0, 0.4, 0), b.global_position + Vector3(0, 1.2, 0)) \
					and not world._clear_line(global_position + Vector3(0, 0.4, 0), b.global_position + Vector3(0, 1.6, 0)):
				continue
			for eff in ["concuss", "deaf"]:
				b.status.apply(eff, stun, 1.0)
				world._notify_status(b, eff, stun, 1.0)


## Shifa's Boost: a pulse that stims every teammate around her.
class BoostPulse extends Effect:
	func build() -> void:
		duration = 0.9
		var r := float(spec.radius)
		AbilityWorld.ring_fx(self, r, Color(0.35, 1.0, 0.6), 0.6)
		Vfx.rise(self, r, Color(0.45, 1.0, 0.65))
		Sfx.play_at("ab_boost", global_position, 2.0)
		if not authority:
			return
		var bt := float(spec.boost_time)
		var mlt := float(spec.mult)
		var c := caster()
		for b in bodies_in(r, 3.0):
			if enemy_of_team(b) and b != c:
				continue
			for eff in ["stim", "stim_speed"]:
				b.status.apply(eff, bt, mlt)
				world._notify_status(b, eff, bt, mlt)
			world.aura(b, "boost", bt)


## A glow riding on one body (spec "caster" = that body): Shifa's heal halo or the stim sparks.
## Spawned on the host and copied to every phone, so everyone sees who is healing or stimmed.
class Aura extends Effect:
	var _halo: MeshInstance3D
	var _halo_mat: StandardMaterial3D
	var _foot: MeshInstance3D
	var _parts: Array = []

	func build() -> void:
		if str(spec.get("style", "")) == "boost":
			_build_boost()
		else:
			_build_heal()
		_follow()

	## A hollow ring of green light round the body at the waist, a fainter one at the feet and
	## motes drifting up between them.
	func _build_heal() -> void:
		var green := Color(0.2, 0.95, 0.4)
		_halo = MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.56
		tm.outer_radius = 0.62
		tm.rings = 32
		tm.ring_segments = 8
		_halo.mesh = tm
		_halo_mat = AbilityWorld.mat_unshaded(green, 0.9)
		_halo.material_override = _halo_mat
		_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.position.y = 1.05
		add_child(_halo)
		# A soft glow sheath round the ring so it reads from across the map.
		var glow := MeshInstance3D.new()
		var gm := TorusMesh.new()
		gm.inner_radius = 0.5
		gm.outer_radius = 0.68
		gm.rings = 32
		gm.ring_segments = 8
		glow.mesh = gm
		glow.material_override = AbilityWorld.mat_unshaded(Color(0.3, 1.0, 0.45), 0.35, true)
		glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_halo.add_child(glow)
		_foot = MeshInstance3D.new()
		var fm := TorusMesh.new()
		fm.inner_radius = 0.46
		fm.outer_radius = 0.52
		fm.rings = 28
		fm.ring_segments = 6
		_foot.mesh = fm
		_foot.material_override = AbilityWorld.mat_unshaded(green, 0.5, true)
		_foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_foot.position.y = 0.06
		add_child(_foot)
		_parts.append(Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 14, "life": 0.9, "size": Vector2(0.07, 0.07),
			"shape": "disc", "radius": 0.5, "inner": 0.4, "dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.7, 1.3),
			"scale": Vector2(0.6, 1.1),
			"colors": Vfx.ramp([[0.0, Color(0.6, 1.0, 0.7, 0.0)], [0.25, Color(0.5, 1.0, 0.65, 0.9)], [1.0, Color(0.3, 1.0, 0.5, 0.0)]])}))

	## Stimmed: hot orange sparks crackling off the body, a few falling to the floor.
	func _build_boost() -> void:
		var e := Vfx.emitter(self, {"tex": Vfx.tex("spark"), "additive": false, "amount": 30, "life": 0.35, "size": Vector2(0.2, 0.2),
			"shape": "sphere", "radius": 0.4, "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(1.5, 3.5),
			"gravity": Vector3(0, -7.0, 0), "scale": Vector2(0.6, 1.3),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [0.35, Color(1.0, 0.5, 0.1, 1.0)], [1.0, Color(0.9, 0.2, 0.05, 0.0)]])})
		e.position.y = 1.0
		_parts.append(e)
		# Embers streaming up off them, and a few hot crackles at the legs.
		var e2 := Vfx.emitter(self, {"tex": Vfx.tex("spark"), "additive": false, "amount": 16, "life": 0.6, "size": Vector2(0.15, 0.15),
			"shape": "disc", "radius": 0.42, "inner": 0.25, "dir": Vector3.UP, "spread": 12.0, "vel": Vector2(1.6, 2.8),
			"scale": Vector2(0.6, 1.1),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.6, 0.15, 0.0)], [0.2, Color(1.0, 0.55, 0.15, 1.0)], [1.0, Color(1.0, 0.25, 0.05, 0.0)]])})
		e2.position.y = 0.1
		_parts.append(e2)

	func _follow() -> bool:
		var b := caster()
		if b == null or not is_instance_valid(b) or not b.health.alive:
			visible = false
			return false
		visible = true
		global_position = b.global_position
		return true

	func step(_dt: float) -> void:
		if not _follow():
			if authority:
				finish()
			return
		if _halo:
			# The halo turns and breathes gently; it fades in the last half second.
			_halo.rotation.y = t * 1.6
			_halo.position.y = 1.05 + sin(t * 3.0) * 0.05
			var k := clampf((duration - t) / 0.5, 0.0, 1.0) * clampf(t / 0.15, 0.0, 1.0)
			_halo_mat.albedo_color.a = 0.9 * k
			_halo.scale = Vector3.ONE * (1.0 + 0.04 * sin(t * 6.0))


## Shifa's Blight Field: a placed zone where enemies move and shoot slower and take damage.
class BlightField extends Effect:
	var _tick := 0.0
	var _acc: Dictionary = {}

	func build() -> void:
		var r := float(spec.radius)
		Vfx.toxic_patch(self, r, duration)
		Vfx.shock_ring(self, r, Color(0.7, 1.0, 0.4, 0.8), 0.5, 0.1)
		Sfx.play_at("ab_blight", global_position, 2.0)

	func step(dt: float) -> void:
		if not authority:
			return
		_tick -= dt
		if _tick > 0.0:
			return
		_tick = 0.25
		var c := caster()
		for b in bodies_in(float(spec.radius), 3.0):
			if not enemy_of_team(b) or b == c:
				continue
			b.status.apply("slow", 0.35, float(spec.slow))
			b.status.apply("fire_slow", 0.35, float(spec.fire_slow))
			world._notify_status(b, "slow", 0.35, float(spec.slow))
			world._notify_status(b, "fire_slow", 0.35, float(spec.fire_slow))
			var k := int(b.get_instance_id())
			_acc[k] = float(_acc.get(k, 0.0)) + float(spec.dps) * 0.25
			if _acc[k] >= 1.0:
				var dmg := int(_acc[k])
				_acc[k] -= dmg
				b.health.take_hit({"amount": dmg, "zone": "body", "attacker": c.display_name if c else "Ability",
					"attacker_node": c, "weapon": spec.get("label", "Blight Field"), "from": global_position})


## Tremor's Cataclysm: a marked spot quakes after a short warning; enemies there are dazed and lose
## all their shield armour.
class Cataclysm extends Effect:
	var _fired := false
	var _warn: MeshInstance3D

	func build() -> void:
		var r := float(spec.radius)
		duration = float(spec.delay) + 1.0
		_warn = MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(r * 2.0, r * 2.0)
		_warn.mesh = qm
		_warn.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
		var mat := Vfx.mat(Vfx.tex("fire_floor"), true, false, Color(1.0, 0.7, 0.4, 0.3))
		_warn.material_override = mat
		_warn.position.y = 0.04
		add_child(_warn)
		var rg := Vfx.ground_quad(self, Vfx.tex("ring"), r, Color(1.0, 0.6, 0.25, 0.8), true, 0.06)
		rg.add_child(Vfx.Pulse.new(rg.material_override, 0.75, 0.2, 12.0))
		var tw := _warn.create_tween().set_loops(int(ceil(float(spec.delay) / 0.3)))
		tw.tween_property(mat, "albedo_color:a", 0.6, 0.15)
		tw.tween_property(mat, "albedo_color:a", 0.25, 0.15)
		Sfx.play_at("ab_quake", global_position, 6.0, 0.7)

	func step(_dt: float) -> void:
		if _fired or t < float(spec.delay):
			return
		_fired = true
		var r := float(spec.radius)
		Vfx.explosion(self, r, Color(1.0, 0.55, 0.25))
		Vfx.shock_ring(self, r * 1.25, Color(0.85, 0.7, 0.5, 0.8), 0.9, 0.1, 0.1)
		Vfx.emitter(self, {"tex": Vfx.tex("spark"), "amount": 60, "life": 1.2, "size": Vector2(0.35, 0.35), "one_shot": true, "burst": 0.8,
			"shape": "disc", "radius": r * 0.5, "dir": Vector3.UP, "spread": 45.0, "vel": Vector2(r * 0.8, r * 2.2), "gravity": Vector3(0, -16.0, 0),
			"scale": Vector2(0.6, 1.8), "colors": Vfx.ramp([[0.0, Color(0.6, 0.5, 0.4, 1.0)], [1.0, Color(0.3, 0.25, 0.2, 0.0)]]),
			"pos": Vector3(0, 0.2, 0)})
		Vfx.emitter(self, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 36, "life": 2.2, "size": Vector2(2.4, 2.4),
			"one_shot": true, "burst": 0.9, "shape": "disc", "radius": r * 0.6, "dir": Vector3.UP, "spread": 70.0,
			"vel": Vector2(r * 0.4, r * 1.1), "gravity": Vector3(0, -1.0, 0), "scale": Vector2(1.0, 2.0), "spin": 30.0,
			"colors": Vfx.ramp([[0.0, Color(0.45, 0.38, 0.3, 0.0)], [0.15, Color(0.4, 0.34, 0.28, 0.75)], [1.0, Color(0.5, 0.45, 0.4, 0.0)]]),
			"pos": Vector3(0, 0.3, 0)})
		Sfx.play_at("ab_blast", global_position, 6.0, 0.7)
		if not authority:
			return
		var c := caster()
		for b in bodies_in(r, 4.0):
			if not enemy_of_team(b) or b == c:
				continue
			b.status.apply("concuss", float(spec.concuss))
			world._notify_status(b, "concuss", float(spec.concuss), 1.0)
			if b.health.armor > 0:
				b.health.armor = 0
				b.health.changed.emit(b.health.health, 0)
				world._sync_hp(b)
				if "stats" in b and b.stats:
					b.stats.armor = 0


## Scout's Seeker: a slow, visible heat-seeking missile that can be shot down (one rifle bullet).
## It locks onto the nearest enemy in front of it; a hit does damage and pings them.
class Seeker extends Effect:
	var team := -1
	var health: HealthComponent
	var vel := Vector3.ZERO
	var target: Node3D = null
	var _net_pos := Vector3.INF
	var _net_yaw := 0.0
	var _net_pitch := 0.0
	var _done := false

	func build() -> void:
		team = int(spec.get("team", -1))
		vel = (spec.dir as Vector3).normalized() * float(spec.speed)
		_orient()
		var body := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.07
		cm.bottom_radius = 0.09
		cm.height = 0.7          # about the length of an SMG
		body.mesh = cm
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(0.32, 0.34, 0.38)
		shell.metallic = 0.6
		body.material_override = shell
		body.rotation.x = -PI * 0.5   # cylinder along -Z (forward)
		add_child(body)
		var tip := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		tip.mesh = sm
		tip.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.25, 0.15))
		tip.position = Vector3(0, 0, -0.38)
		add_child(tip)
		var glow := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.28
		gm.height = 0.56
		glow.mesh = gm
		glow.material_override = AbilityWorld.mat_unshaded(Color(1.0, 0.35, 0.2), 0.35, true)
		glow.position = Vector3(0, 0, -0.3)
		add_child(glow)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.35, 0.2)
		light.light_energy = 3.0
		light.omni_range = 4.0
		add_child(light)
		var trail := AbilityWorld.particles(self, Color(1.0, 0.65, 0.35), 50, 0.06, 0.4, 0.8, 0.22)
		trail.local_coords = false
		trail.position = Vector3(0, 0, 0.4)
		trail.initial_velocity_max = 0.3
		health = AbilityWorld.make_shootable(self, float(spec.hp), 0.35)
		health.died.connect(func(_i): _explode(false))
		Sfx.play_at("ab_seeker", global_position, 2.0)

	func _orient() -> void:
		if vel.length() > 0.01:
			rotation.y = atan2(-vel.x, -vel.z)
			rotation.x = asin(clampf(vel.normalized().y, -0.95, 0.95))

	func step(dt: float) -> void:
		if not authority:
			if _net_pos != Vector3.INF:
				global_position = global_position.lerp(_net_pos, clampf(dt * 15.0, 0.0, 1.0))
				rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(dt * 15.0, 0.0, 1.0))
				rotation.x = _net_pitch
			return
		_track(dt)
		var speed := float(spec.speed)
		var want := vel.normalized()
		if target:
			want = (_goal() - global_position).normalized()
		else:
			# Nobody yet: level out and fly along at chest height, looking around.
			var flat := Vector3(vel.x, 0, vel.z)
			flat = flat.normalized() if flat.length() > 0.5 else -global_transform.basis.z
			want = (flat + Vector3(0, clampf(_ground() + 1.25 - global_position.y, -1.0, 1.0) * 0.7, 0)).normalized()
		var cur := vel.normalized()
		var ang := cur.angle_to(want)
		if ang > 0.001:
			var axis := cur.cross(want).normalized()
			if axis.length() < 0.5:
				axis = Vector3.UP       # straight behind: any way round
			# It turns harder the closer it gets, so it can't circle somebody.
			var near := clampf(1.0 - global_position.distance_to(target.global_position) / 9.0, 0.0, 1.0) if target else 0.0
			cur = cur.rotated(axis, minf(ang, deg_to_rad(float(spec.turn)) * (1.0 + 2.0 * near) * dt))
		vel = cur * speed
		_orient()
		var to := global_position + vel * dt
		var me := caster()
		# Hit a body?
		for b in world._bodies() + world.zombies_hostile_to(team):
			if not b.health.alive or not enemy_of_team(b) or b == me or b.get("intangible"):
				continue
			var chest: Vector3 = b.global_position + Vector3(0, 1.0, 0)
			if chest.distance_to(to) < 0.95 and world._clear_line(global_position, chest):
				_hit(b)
				return
		# Walls, floor and crates: it skims along them instead of blowing up.
		var q := PhysicsRayQueryParameters3D.create(global_position, to + cur * 0.3, Ballistics.MASK_WORLD)
		var wall := get_world_3d().direct_space_state.intersect_ray(q)
		if not wall.is_empty():
			var n: Vector3 = wall.normal
			var along := vel.slide(n)
			if along.length() < speed * 0.35:
				along = along + vel.bounce(n) * 0.6       # head-on: comes off the wall
			vel = along.normalized() * speed
			to = (wall.position as Vector3) + n * 0.32 + vel * dt * 0.5
			q = PhysicsRayQueryParameters3D.create(global_position, to, Ballistics.MASK_WORLD)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				to = global_position + n * 0.05
		global_position = to

	func _ground() -> float:
		var q := PhysicsRayQueryParameters3D.create(global_position, global_position + Vector3(0, -6, 0), Ballistics.MASK_WORLD)
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		return (h.position as Vector3).y if not h.is_empty() else global_position.y - 1.25

	var _lost := 0.0                 # seconds since it last saw its target
	var _path := PackedVector3Array()
	var _path_i := 0
	var _repath := 0.0
	const FORGET := 2.5

	func _sees(b: Node3D) -> bool:
		return world._clear_line(global_position, b.global_position + Vector3(0, 1.1, 0), MASK_SMOKE)

	## Locks onto the nearest enemy it can see ahead, and stays on them round corners until it has lost them for a while.
	func _track(dt: float) -> void:
		_repath -= dt
		if target and (not is_instance_valid(target) or not target.health.alive or target.get("intangible")):
			target = null
		if target:
			if _sees(target):
				_lost = 0.0
				_path = PackedVector3Array()
			else:
				_lost += dt
				if _lost > FORGET:
					target = null
		if target:
			return
		var best := float(spec.lock)
		var fwd := vel.normalized()
		var me := caster()
		for b in world._bodies() + world.zombies_hostile_to(team):
			if not b.health.alive or not enemy_of_team(b) or b == me or b.get("intangible"):
				continue
			var to: Vector3 = (b.global_position + Vector3(0, 1.1, 0)) - global_position
			if to.length() > best or fwd.dot(to.normalized()) < 0.3:
				continue
			if _sees(b):
				best = to.length()
				target = b
		if target:
			_lost = 0.0
			Sfx.play_at("spike_beep", global_position, 0.0, 1.7)
			if me and me.has_method("aim_screen_point"):
				Events.toast.emit("SEEKER LOCKED ON")

	## Where to steer: straight at a target in sight, else along the way there.
	func _goal() -> Vector3:
		var chest: Vector3 = target.global_position + Vector3(0, 1.1, 0)
		if _lost <= 0.0:
			return chest
		if _repath <= 0.0:
			_repath = 0.4
			var map: Variant = world.host.get("map") if world.host else null
			_path = map.path_to(global_position, target.global_position) if map != null and map.has_method("path_to") else PackedVector3Array()
			_path_i = 0
		while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 1.2:
			_path_i += 1
		return _path[_path_i] + Vector3(0, 1.25, 0) if _path_i < _path.size() else chest

	func _hit(b: Node3D) -> void:
		var c := caster()
		b.health.take_hit({"amount": int(spec.damage), "zone": "body", "attacker": c.display_name if c else "Seeker",
			"attacker_node": c, "weapon": spec.get("label", "Seeker"), "from": global_position})
		if "status" in b:
			b.status.apply("revealed", float(spec.reveal))
		_explode(true)

	func _explode(loud: bool) -> void:
		if _done:
			return
		_done = true
		Effects.impact(world, global_position, Vector3.UP)
		Sfx.play_at("ab_blast" if loud else "ab_shatter", global_position, 0.0 if loud else -2.0, 1.4)
		finish()

	func net_target(pos: Vector3, yaw: float, pitch: float) -> void:
		_net_pos = pos
		_net_yaw = yaw
		_net_pitch = pitch


## Deon's Innate Hunter can raise a victim as a zombie: it walks to the nearest enemy and claws them.
## It fights for Deon's team until it is shot down or the round ends, and doesn't count as alive.
class Zombie extends Effect:
	var team := -1
	var health: HealthComponent
	var display_name := "Zombie"
	var _path: PackedVector3Array = PackedVector3Array()
	var _path_i := 0
	var _repath := 0.0
	var _claw := 0.0
	var _target: Node3D = null
	var _anim: AnimationPlayer
	var _model: Node3D
	var _net_pos := Vector3.INF
	var _net_yaw := 0.0
	var _moving := false
	const SPEED := 4.3
	const REACH := 1.7

	func build() -> void:
		team = int(spec.get("team", -1))
		var def := GameData.agent(str(spec.get("agent", "")))
		_model = AgentVisuals.body(def, Color(0.45, 0.85, 0.3))
		add_child(_model)
		# Sickly green tint over the whole body.
		for mi in _model.find_children("*", "MeshInstance3D", true, false):
			var ov := StandardMaterial3D.new()
			ov.albedo_color = Color(0.35, 0.75, 0.25, 0.35)
			ov.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ov.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			(mi as MeshInstance3D).material_overlay = ov
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var tag := Label3D.new()
		tag.text = "ZOMBIE"
		tag.font_size = 36
		tag.pixel_size = 0.004
		tag.modulate = Color(0.6, 1.0, 0.45)
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.ignore_occlusion_culling = true
		tag.position.y = 2.15
		add_child(tag)
		health = HealthComponent.new()
		health.max_health = int(spec.get("hp", 80))
		add_child(health)
		health.reset(0)
		health.died.connect(func(_i): _die())
		var cap := CapsuleShape3D.new()
		cap.radius = 0.35
		cap.height = 1.4
		add_child(Hitbox.make("body", self, cap, Vector3(0, 0.75, 0)))
		var hs := SphereShape3D.new()
		hs.radius = Hitbox.HEAD_RADIUS
		add_child(Hitbox.make("head", self, hs, Vector3(0, 1.62, 0)))
		Sfx.play_at("death", global_position, 0.0, 0.6)

	func eye_position() -> Vector3:
		return global_position + Vector3(0, 1.6, 0)

	func step(dt: float) -> void:
		if not health.alive:
			return
		if not authority:
			if _net_pos != Vector3.INF:
				_moving = global_position.distance_to(_net_pos) > 0.05
				global_position = global_position.lerp(_net_pos, clampf(dt * 12.0, 0.0, 1.0))
				rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(dt * 12.0, 0.0, 1.0))
			_play("walk" if _moving else "idle")
			return
		_repath -= dt
		_claw -= dt
		if _repath <= 0.0 or _target == null or not is_instance_valid(_target) or not _target.health.alive:
			_repath = 0.8
			_target = _nearest_enemy()
			if _target:
				var map: Variant = world.host.get("map") if world.host else null
				var near := global_position.distance_to(_target.global_position) < 15.0
				if map != null and map.has_method("path_to") and not (near and map.has_method("clear_walk") \
						and map.clear_walk(global_position, _target.global_position)):
					_path = map.path_to(global_position, _target.global_position)
				else:
					_path = PackedVector3Array([_target.global_position])   # in the open: straight at them
				_path_i = 0
		_moving = false
		if _target == null:
			_play("idle")
			return
		var to_t := _target.global_position - global_position
		to_t.y = 0.0
		if to_t.length() <= REACH:
			rotation.y = atan2(to_t.x, to_t.z)
			if _claw <= 0.0:
				_claw = 0.9
				var c := caster()
				_target.health.take_hit({"amount": int(spec.get("damage", 10)), "zone": "body", "attacker": "Zombie",
					"attacker_node": c, "weapon": "Zombie", "from": global_position})
				Sfx.play_at("hit_body", global_position, 0.0, 0.7)
			_play("idle")
			return
		var goal: Vector3 = _target.global_position
		while _path_i < _path.size() and Vector2(_path[_path_i].x - global_position.x, _path[_path_i].z - global_position.z).length() < 0.6:
			_path_i += 1
		if _path_i < _path.size():
			goal = _path[_path_i]
		var step_dir := Vector3(goal.x - global_position.x, 0, goal.z - global_position.z)
		if step_dir.length() > 0.01:
			step_dir = step_dir.normalized()
			global_position += step_dir * SPEED * dt
			global_position.y = move_toward(global_position.y, 0.05, dt * 4.0)
			rotation.y = atan2(step_dir.x, step_dir.z)
			_moving = true
		_play("walk")

	func _nearest_enemy() -> Node3D:
		var best: Node3D = null
		var bd := INF
		for b in world._bodies():
			if not b.health.alive or not enemy_of_team(b) or b.get("intangible"):
				continue
			var d := global_position.distance_to(b.global_position)
			if d < bd:
				bd = d
				best = b
		return best

	func _play(n: String) -> void:
		if _anim and _anim.has_animation(n) and _anim.current_animation != n:
			_anim.play(n, 0.2)

	func _die() -> void:
		Effects.impact(world, global_position + Vector3(0, 1.0, 0), Vector3.UP)
		if _model:
			var tw := _model.create_tween()
			tw.tween_property(_model, "rotation:x", -PI * 0.5, 0.4)
		if authority:
			get_tree().create_timer(0.8).timeout.connect(finish)

	func net_target(pos: Vector3, yaw: float, _pitch: float) -> void:
		_net_pos = pos
		_net_yaw = yaw
