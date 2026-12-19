class_name Ballistics
extends RefCounted
## Spread, recoil and hitscan tracing. Stateless helpers shared by players and bots.

const MASK_WORLD := 1
const MASK_HITBOX := 4   # physics layer 3
const BULLET_MASK := MASK_WORLD | MASK_HITBOX


## Current spread half-angle in degrees.
## speed: horizontal speed (m/s). shots: current spray index (float, decays when not firing).
static func spread_deg(def: Dictionary, speed: float, on_floor: bool, crouched: bool, ads: bool, shots: float,
		walk_speed: float, run_speed: float) -> float:
	var s: Dictionary = def.get("spread", {})
	var base := float(s.get("base", 0.0))
	var walk_add := float(s.get("walk", 0.0))
	var run_add := float(s.get("run", 0.0))
	var scoped: bool = ads and bool(def.get("ads", {}).get("scoped", false))
	if scoped:
		base = float(s.get("ads_base", base))
		walk_add = float(s.get("ads_walk", walk_add))
		run_add = float(s.get("ads_run", run_add))

	var move := 0.0
	if speed > 0.25:
		if speed <= walk_speed:
			move = walk_add * (speed / walk_speed)
		else:
			var t := clampf((speed - walk_speed) / maxf(run_speed - walk_speed, 0.01), 0.0, 1.0)
			move = lerpf(walk_add, run_add, t)

	var shot := minf(shots * float(s.get("per_shot", 0.0)), float(s.get("max_shot_spread", 0.0)))
	var total := base + move + shot
	if not on_floor:
		total += float(s.get("air", 0.0))
	if crouched:
		total *= float(s.get("crouch_mult", 1.0))
	if ads and not scoped:
		total *= float(s.get("ads_mult", 1.0))
	return maxf(total, 0.0)


## Recoil offset for the Nth shot of a spray, in degrees: x = yaw (+ right), y = pitch (+ up).
## Every gun follows the same shape with its own numbers (data/weapons.json "recoil"):
##   1. climb straight up for `climb_shots` shots (`vertical` deg per shot)
##   2. drift LEFT for `left_shots` shots (`horizontal` deg per shot), still creeping up slowly
##   3. swing RIGHT for `right_shots` shots, then keep sweeping left/right with that length
## Fast-firing guns (SMGs) use short legs, so the pattern changes direction quickly.
## A little random `jitter` keeps sprays from being perfectly identical.
static func recoil_offset(def: Dictionary, shot_index: int, rng: RandomNumberGenerator) -> Vector2:
	if shot_index <= 0:
		return Vector2.ZERO
	var jitter := float(def.get("recoil", {}).get("jitter", 0.1))
	return recoil_path_point(def, shot_index) + Vector2(rng.randf_range(-jitter, jitter), rng.randf_range(-jitter, jitter) * 0.5)


## Deterministic spray path (no jitter) after `shot_index` shots.
static func recoil_path_point(def: Dictionary, shot_index: int) -> Vector2:
	var r: Dictionary = def.get("recoil", {})
	var vert := float(r.get("vertical", 0.0))
	var hor := float(r.get("horizontal", 0.0))
	var climb := int(r.get("climb_shots", 0))
	var left := maxi(int(r.get("left_shots", 3)), 1)
	var right := maxi(int(r.get("right_shots", left * 2)), 1)
	var creep := float(r.get("creep", 0.15))
	var pitch := 0.0
	var yaw := 0.0
	for i in range(maxi(shot_index, 0)):
		if i < climb:
			pitch += vert
			continue
		pitch += vert * creep
		var k := i - climb
		var dir := -1.0                         # first leg: left
		if k >= left:
			var leg := (k - left) / right       # 0 = right, 1 = left, 2 = right ...
			dir = 1.0 if leg % 2 == 0 else -1.0
		yaw += dir * hor
	return Vector2(yaw, pitch)


## Random direction inside a cone of `half_angle_deg` around `forward`.
static func apply_spread(forward: Vector3, half_angle_deg: float, rng: RandomNumberGenerator) -> Vector3:
	if half_angle_deg <= 0.0001:
		return forward.normalized()
	var angle := deg_to_rad(half_angle_deg) * sqrt(rng.randf())   # uniform over disc
	var phi := rng.randf() * TAU
	var up := Vector3.UP if absf(forward.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var right := forward.cross(up).normalized()
	var true_up := right.cross(forward).normalized()
	var offset := (right * cos(phi) + true_up * sin(phi)) * tan(angle)
	return (forward + offset).normalized()


## Shotguns: where each pellet goes around `dir`. The pattern is fixed (a centre pellet, an inner ring and an
## outer ring), so the shooter's phone and the host trace the very same pellets from one aim direction.
## A weapon without "pellets" gives just `dir`.
static func pellet_dirs(def: Dictionary, dir: Vector3) -> Array[Vector3]:
	var out: Array[Vector3] = [dir.normalized()]
	var n := int(def.get("pellets", 1))
	if n <= 1:
		return out
	var half := tan(deg_to_rad(float(def.get("pellet_spread", 4.0))))
	var fwd := dir.normalized()
	var up := Vector3.UP if absf(fwd.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var right := fwd.cross(up).normalized()
	var true_up := right.cross(fwd).normalized()
	var inner := mini((n - 1) / 2, 6)
	var outer := n - 1 - inner
	for i in inner:
		var a := TAU * float(i) / float(inner) + 0.3
		out.append((fwd + (right * cos(a) + true_up * sin(a)) * half * 0.48).normalized())
	for i in outer:
		var a := TAU * float(i) / float(outer)
		out.append((fwd + (right * cos(a) + true_up * sin(a) * 0.8) * half).normalized())
	return out


## Traces every pellet of one shot (one bullet for most guns). Returns the trace results in pellet order.
static func trace_shot(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, max_dist: float, def: Dictionary,
		pen_table: Dictionary, exclude: Array[RID], shooter_team: int = -1) -> Array:
	var out := []
	for d in pellet_dirs(def, dir):
		out.append(trace(space, origin, d, max_dist, def.get("penetration", "low"), pen_table, exclude, shooter_team))
	return out


## Adds up a shot's pellets per player hit: [{hitbox, entity, zone, amount, res, pellets}], the zone being the
## worst one any pellet struck (head > body > leg), so one shotgun blast is one hit with one sound.
static func group_hits(def: Dictionary, results: Array) -> Array:
	var by_ent := {}
	var order := []
	var rank := {"head": 3, "body": 2, "leg": 1}
	for res in results:
		if res.hitbox == null:
			continue
		var hb: Hitbox = res.hitbox
		var ent: Object = hb.entity
		if ent == null:
			continue
		var amount := float(DamageModel.damage_for(def, hb.zone, res.distance)) * float(res.damage_mult)
		var id := ent.get_instance_id()
		if not by_ent.has(id):
			by_ent[id] = {"hitbox": hb, "entity": ent, "zone": hb.zone, "amount": 0.0, "res": res, "pellets": 0,
				"penetrated": false}
			order.append(id)
		var g: Dictionary = by_ent[id]
		g.amount += amount
		g.pellets += 1
		g.penetrated = g.penetrated or float(res.damage_mult) < 0.999
		if int(rank.get(hb.zone, 0)) > int(rank.get(g.zone, 0)):
			g.zone = hb.zone
			g.hitbox = hb
			g.res = res
	var out := []
	for id in order:
		var g: Dictionary = by_ent[id]
		g.amount = int(round(g.amount))
		out.append(g)
	return out


## Traces one bullet. Handles wall penetration through world geometry tagged
## with meta "penetrable" = true. Returns a Dictionary:
## { hit: bool, position, normal, distance, hitbox (Hitbox or null), damage_mult,
##   impacts: Array[{position, normal}] }
static func trace(space: PhysicsDirectSpaceState3D, origin: Vector3, dir: Vector3, max_dist: float,
		pen_level: String, pen_table: Dictionary, exclude: Array[RID], shooter_team: int = -1) -> Dictionary:
	var result := {
		"hit": false, "position": origin + dir * max_dist, "normal": Vector3.ZERO,
		"distance": max_dist, "hitbox": null, "damage_mult": 1.0, "impacts": [],
	}
	var from := origin
	var travelled := 0.0
	var mult := 1.0
	var excl: Array[RID] = exclude.duplicate()
	for _step in range(12):
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * (max_dist - travelled), BULLET_MASK, excl)
		q.collide_with_areas = true
		q.collide_with_bodies = true
		q.hit_back_faces = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			return result
		var dist_here := from.distance_to(hit.position)
		travelled += dist_here
		var col: Object = hit.collider
		if col is Hitbox and shooter_team >= 0 and _team_of((col as Hitbox).entity) == shooter_team:
			# No friendly fire: bullets pass through teammates.
			excl.append((col as Hitbox).get_rid())
			travelled -= dist_here
			continue
		if col is Hitbox:
			result.hit = true
			result.position = hit.position
			result.normal = hit.normal
			result.distance = travelled
			result.hitbox = col
			result.damage_mult = mult
			return result
		# World geometry.
		result["collider"] = col
		result.impacts.append({"position": hit.position, "normal": hit.normal})
		var penetrable: bool = col is Node and (col as Node).get_meta("penetrable", false)
		if not penetrable:
			result.hit = true
			result.position = hit.position
			result.normal = hit.normal
			result.distance = travelled
			return result
		# Find the exit point by casting back from beyond the wall.
		var probe_len := 1.0
		var back_from: Vector3 = hit.position + dir * probe_len
		var bq := PhysicsRayQueryParameters3D.create(back_from, hit.position - dir * 0.01, MASK_WORLD)
		bq.collide_with_areas = false
		var exit_hit := space.intersect_ray(bq)
		var thickness := probe_len
		var exit_pos: Vector3 = back_from
		if not exit_hit.is_empty() and exit_hit.collider == col:
			exit_pos = exit_hit.position
			thickness = hit.position.distance_to(exit_pos)
		var m := DamageModel.penetration_mult(pen_table, pen_level, thickness)
		if m < 0.0:
			result.hit = true
			result.position = hit.position
			result.normal = hit.normal
			result.distance = travelled
			return result
		mult *= m
		result.impacts.append({"position": exit_pos, "normal": dir})
		travelled += thickness
		from = exit_pos + dir * 0.02
		excl.append((col as CollisionObject3D).get_rid())
	return result


static func _team_of(entity: Object) -> int:
	if entity != null and "team" in entity:
		return int(entity.get("team"))
	return -1
