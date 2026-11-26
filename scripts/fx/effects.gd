class_name Effects
extends RefCounted
## Lightweight, phone-friendly combat effects: muzzle flash, tracers, impacts, hit puffs.

static var _tracer_mat: StandardMaterial3D
static var _flash_mat: StandardMaterial3D
static var _hole_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D
static var _puff_mat: StandardMaterial3D
static var _holes: Array = []
const MAX_HOLES := 48


static func _mats() -> void:
	if _tracer_mat:
		return
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_tracer_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_tracer_mat.albedo_color = Color(1.0, 0.85, 0.55, 0.55)
	_tracer_mat.cull_mode = BaseMaterial3D.CULL_DISABLED

	_flash_mat = StandardMaterial3D.new()
	_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_flash_mat.albedo_color = Color(1.0, 0.75, 0.4, 0.95)
	_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_flash_mat.no_depth_test = true
	_flash_mat.render_priority = 10

	_hole_mat = StandardMaterial3D.new()
	_hole_mat.albedo_color = Color(0.05, 0.05, 0.05, 0.85)
	_hole_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_hole_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_spark_mat = StandardMaterial3D.new()
	_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_spark_mat.albedo_color = Color(1.0, 0.8, 0.45)
	_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	_spark_mat.vertex_color_use_as_albedo = true

	_puff_mat = StandardMaterial3D.new()
	_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_puff_mat.albedo_color = Color(1.0, 0.35, 0.25, 0.8)
	_puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES


static func _auto_free(node: Node, seconds: float) -> void:
	var t := node.get_tree().create_timer(seconds)
	t.timeout.connect(func(): if is_instance_valid(node): node.queue_free())


static func muzzle_flash(parent: Node3D, local_pos: Vector3, suppressed: bool, size_mult := 1.0) -> void:
	_mats()
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	var size := (0.06 if suppressed else 0.13) * size_mult
	qm.size = Vector2(size, size)
	q.mesh = qm
	q.material_override = _flash_mat
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.position = local_pos
	q.rotation.z = randf() * TAU
	parent.add_child(q)
	if not suppressed:
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.75, 0.45)
		light.light_energy = 1.6
		light.omni_range = 4.0
		parent.add_child(light)
		light.top_level = true
		light.global_position = parent.global_transform * local_pos
		_auto_free(light, 0.04)
	_auto_free(q, 0.035)


static func tracer(world: Node, from: Vector3, to: Vector3) -> void:
	_mats()
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.012, 0.012, 1.0)
	mi.mesh = bm
	mi.material_override = _tracer_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(mi)
	# Show a short streak travelling along the path rather than a full laser line.
	var streak := minf(length * 0.35, 6.0)
	mi.scale = Vector3(1, 1, streak)
	var dir := (to - from).normalized()
	mi.look_at_from_position(from + dir * streak * 0.5, to, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", to - dir * streak * 0.5, clampf(length / 400.0, 0.02, 0.12))
	tw.tween_callback(mi.queue_free)


static func impact(world: Node, pos: Vector3, normal: Vector3) -> void:
	_mats()
	if normal.length() < 0.5:
		return
	# Bullet hole
	var hole := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 0.05)
	hole.mesh = qm
	hole.material_override = _hole_mat
	hole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(hole)
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	hole.look_at_from_position(pos + normal * 0.004, pos - normal, up)
	# The list outlives scenes, so drop holes that were freed with an old scene.
	_holes = _holes.filter(func(h): return is_instance_valid(h))
	_holes.append(hole)
	if _holes.size() > MAX_HOLES:
		var oldest: Variant = _holes.pop_front()
		if is_instance_valid(oldest):
			(oldest as Node).queue_free()
	# Sparks
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 8
	p.lifetime = 0.25
	p.explosiveness = 1.0
	p.direction = normal
	p.spread = 35.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var sm := QuadMesh.new()
	sm.size = Vector2(0.02, 0.02)
	p.mesh = sm
	p.material_override = _spark_mat
	world.add_child(p)
	p.global_position = pos + normal * 0.02
	p.emitting = true
	_auto_free(p, 0.6)


static func blood_puff(world: Node, pos: Vector3, normal: Vector3) -> void:
	_mats()
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.amount = 10
	p.lifetime = 0.3
	p.explosiveness = 1.0
	p.direction = normal if normal.length() > 0.5 else Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.0
	p.gravity = Vector3(0, -4, 0)
	var sm := QuadMesh.new()
	sm.size = Vector2(0.05, 0.05)
	p.mesh = sm
	p.material_override = _puff_mat
	world.add_child(p)
	p.global_position = pos
	p.emitting = true
	_auto_free(p, 0.6)
