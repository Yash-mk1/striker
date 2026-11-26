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

var host: Node              # MatchManager or Training scene: ability_bodies(), body_by_id(), dead_allies_of()
var authority := true
var effects: Dictionary = {}   # id -> node
var _next_id := 1


# =============================================================================
# Activation (authority)
# =============================================================================

## aim: {origin: Vector3, dir: Vector3, targets: Array[Vector3] (map abilities)}
func activate(caster: Node3D, slot: String, aim: Dictionary) -> bool:
	var kit: AbilityKit = caster.kit
	if kit == null or not caster.health.alive or caster.interacting:
		return false
	# Owl Drone: pressing the ability again while flying fires the dart.
	if slot == "C" and caster.get("drone") != null and is_instance_valid(caster.drone):
		caster.drone.fire_dart()
		return true
	if not kit.can_use(slot):
		return false
	var ab := kit.ability(slot)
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
				"duration": p.duration, "dps": p.dps, "team": team, "caster": cid, "label": ab.name})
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
				spawn({"kind": "smoke", "pos": Vector3(tp.x, 0.0, tp.z), "radius": p.radius, "duration": p.duration})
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
			var fwd := Vector3(dir.x, 0, dir.z).normalized()
			var pos := caster.global_position + fwd * float(p.distance)
			spawn({"kind": "wall", "pos": Vector3(pos.x, 0.0, pos.z), "yaw": atan2(fwd.x, fwd.z),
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


func clear_all() -> void:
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
		for b in bodies_in(radius):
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
		for b in bodies_in(float(spec.radius)):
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
