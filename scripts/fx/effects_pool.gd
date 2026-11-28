class_name EffectsPool
extends Node3D
## Reuses the objects behind shot effects (tracers, sparks, blood puffs, bullet holes, muzzle flash)
## instead of creating and freeing nodes on every shot. A busy fight fires dozens of shots a second;
## creating that many nodes, meshes, lights and timers was a steady source of small hitches on phones.

const TRACERS := 24
const SPARKS := 14
const PUFFS := 10
const HOLES := 48

var _tracer_mesh: BoxMesh
var _quad_hole: QuadMesh
var _quad_spark: QuadMesh
var _quad_puff: QuadMesh
var _quad_flash := {}                       # size -> QuadMesh (a few distinct sizes)
var _tracers: Array = []                    # free + busy nodes
var _tracer_busy: Array = []                # [{node, a, b, t, dur}]
var _tracer_free: Array = []
var _sparks: Array[CPUParticles3D] = []
var _spark_i := 0
var _puffs: Array[CPUParticles3D] = []
var _puff_i := 0
var _holes: Array[MeshInstance3D] = []
var _hole_i := 0
var _light: OmniLight3D
var _light_t := 0.0
var _flashes: Array = []                    # [{node, t}] muzzle quads waiting to switch off

static var _mats_ready := false
static var m_tracer: StandardMaterial3D
static var m_flash: StandardMaterial3D
static var m_hole: StandardMaterial3D
static var m_spark: StandardMaterial3D
static var m_puff: StandardMaterial3D


static func of(world: Node) -> EffectsPool:
	var tree := world.get_tree()
	var holder: Node = tree.current_scene if tree.current_scene else tree.root
	var existing := holder.get_node_or_null("EffectsPool") as EffectsPool
	if existing:
		return existing
	var p := EffectsPool.new()
	p.name = "EffectsPool"
	p.top_level = true
	holder.add_child(p)
	return p


static func _mats() -> void:
	if _mats_ready:
		return
	_mats_ready = true
	m_tracer = StandardMaterial3D.new()
	m_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_tracer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_tracer.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_tracer.albedo_color = Color(1.0, 0.85, 0.55, 0.55)
	m_tracer.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_flash = StandardMaterial3D.new()
	m_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_flash.albedo_color = Color(1.0, 0.75, 0.4, 0.95)
	m_flash.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m_flash.no_depth_test = true
	m_flash.render_priority = 10
	m_hole = StandardMaterial3D.new()
	m_hole.albedo_color = Color(0.05, 0.05, 0.05, 0.85)
	m_hole.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_hole.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_spark = StandardMaterial3D.new()
	m_spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_spark.albedo_color = Color(1.0, 0.8, 0.45)
	m_spark.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_spark.vertex_color_use_as_albedo = true
	m_puff = StandardMaterial3D.new()
	m_puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_puff.albedo_color = Color(1.0, 0.35, 0.25, 0.8)
	m_puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES


func _ready() -> void:
	_mats()
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.012, 0.012, 1.0)
	_quad_hole = QuadMesh.new()
	_quad_hole.size = Vector2(0.05, 0.05)
	_quad_spark = QuadMesh.new()
	_quad_spark.size = Vector2(0.02, 0.02)
	_quad_puff = QuadMesh.new()
	_quad_puff.size = Vector2(0.05, 0.05)


func _process(dt: float) -> void:
	# Tracers: a short streak travelling along the path.
	var i := _tracer_busy.size() - 1
	while i >= 0:
		var t: Dictionary = _tracer_busy[i]
		t.t += dt
		var node: MeshInstance3D = t.node
		if t.t >= t.dur:
			node.visible = false
			_tracer_free.append(node)
			_tracer_busy.remove_at(i)
		else:
			node.global_position = (t.a as Vector3).lerp(t.b, t.t / t.dur)
		i -= 1
	i = _flashes.size() - 1
	while i >= 0:
		var f: Dictionary = _flashes[i]
		f.t -= dt
		if f.t <= 0.0:
			if is_instance_valid(f.node):
				(f.node as Node3D).visible = false
			_flashes.remove_at(i)
		i -= 1
	if _light and _light.visible:
		_light_t -= dt
		if _light_t <= 0.0:
			_light.visible = false


func tracer(from: Vector3, to: Vector3) -> void:
	var length := from.distance_to(to)
	if length < 1.0:
		return
	var mi: MeshInstance3D
	if not _tracer_free.is_empty():
		mi = _tracer_free.pop_back()
	elif _tracers.size() < TRACERS:
		mi = MeshInstance3D.new()
		mi.mesh = _tracer_mesh
		mi.material_override = m_tracer
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_tracers.append(mi)
	else:
		# All busy: recycle the oldest streak.
		var old: Dictionary = _tracer_busy.pop_front()
		mi = old.node
	var streak := minf(length * 0.35, 6.0)
	var dir := (to - from).normalized()
	mi.visible = true
	mi.scale = Vector3(1, 1, streak)
	mi.look_at_from_position(from + dir * streak * 0.5, to, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	_tracer_busy.append({"node": mi, "a": from + dir * streak * 0.5, "b": to - dir * streak * 0.5,
		"t": 0.0, "dur": clampf(length / 400.0, 0.02, 0.12)})


func hole(pos: Vector3, normal: Vector3) -> MeshInstance3D:
	var h: MeshInstance3D
	if _holes.size() < HOLES:
		h = MeshInstance3D.new()
		h.mesh = _quad_hole
		h.material_override = m_hole
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h)
		_holes.append(h)
	else:
		h = _holes[_hole_i]
		_hole_i = (_hole_i + 1) % HOLES
	h.visible = true
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	h.look_at_from_position(pos + normal * 0.004, pos - normal, up)
	return h


func sparks(pos: Vector3, normal: Vector3) -> void:
	var p: CPUParticles3D
	if _sparks.size() < SPARKS:
		p = CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 8
		p.lifetime = 0.25
		p.explosiveness = 1.0
		p.spread = 35.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.0
		p.mesh = _quad_spark
		p.material_override = m_spark
		add_child(p)
		_sparks.append(p)
	else:
		p = _sparks[_spark_i]
		_spark_i = (_spark_i + 1) % SPARKS
	p.direction = normal
	p.global_position = pos + normal * 0.02
	p.restart()
	p.emitting = true


func puff(pos: Vector3, normal: Vector3) -> void:
	var p: CPUParticles3D
	if _puffs.size() < PUFFS:
		p = CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.amount = 10
		p.lifetime = 0.3
		p.explosiveness = 1.0
		p.spread = 60.0
		p.initial_velocity_min = 0.8
		p.initial_velocity_max = 2.0
		p.gravity = Vector3(0, -4, 0)
		p.mesh = _quad_puff
		p.material_override = m_puff
		add_child(p)
		_puffs.append(p)
	else:
		p = _puffs[_puff_i]
		_puff_i = (_puff_i + 1) % PUFFS
	p.direction = normal if normal.length() > 0.5 else Vector3.UP
	p.global_position = pos
	p.restart()
	p.emitting = true


## The flash quad lives on the gun (one per gun, reused); one shared light follows the latest shot.
func muzzle_flash(parent: Node3D, local_pos: Vector3, suppressed: bool, size_mult: float) -> void:
	# has_meta first: get_meta with a null default still logs an error when the key is missing.
	var q: MeshInstance3D = null
	if parent.has_meta("fx_flash"):
		q = parent.get_meta("fx_flash") as MeshInstance3D
	if q == null or not is_instance_valid(q):
		q = MeshInstance3D.new()
		q.material_override = m_flash
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.visible = false
		parent.add_child(q)
		parent.set_meta("fx_flash", q)
	var size := (0.06 if suppressed else 0.13) * size_mult
	var key := snappedf(size, 0.0001)
	if not _quad_flash.has(key):
		var qm := QuadMesh.new()
		qm.size = Vector2(size, size)
		_quad_flash[key] = qm
	q.mesh = _quad_flash[key]
	q.position = local_pos
	q.rotation.z = randf() * TAU
	q.visible = true
	_flashes.append({"node": q, "t": 0.035})
	if not suppressed:
		if _light == null:
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.75, 0.45)
			_light.light_energy = 1.6
			_light.omni_range = 4.0
			_light.shadow_enabled = false
			_light.visible = false
			add_child(_light)
		_light.global_position = parent.global_transform * local_pos
		_light.visible = true
		_light_t = 0.04


## Draws one of every effect material for a moment, tucked into a corner of the view, so the graphics
## driver builds its shaders now (at the start of the round) and not in the middle of the first fight.
static func warm_up(cam: Camera3D) -> void:
	if cam == null or not cam.is_inside_tree():
		return
	var pool := EffectsPool.of(cam)
	var at := func(v: Vector3) -> Vector3: return cam.global_transform * v
	var corner := Vector3(-1.0, -0.55, -2.5)
	pool.tracer(at.call(corner), at.call(corner + Vector3(0.2, 0, -1.0)))
	var warm_hole := pool.hole(at.call(corner), cam.global_transform.basis.z)
	pool.sparks(at.call(corner), cam.global_transform.basis.z)
	pool.puff(at.call(corner), cam.global_transform.basis.z)
	var holder := Node3D.new()
	cam.add_child(holder)
	holder.position = corner
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.01, 0.01)
	q.mesh = qm
	q.material_override = m_flash
	holder.add_child(q)
	var variants := [AbilityWorld.mat_unshaded(Color.WHITE, 1.0), AbilityWorld.mat_unshaded(Color.WHITE, 0.5),
		AbilityWorld.mat_unshaded(Color.WHITE, 0.5, true)]
	var i := 0
	for m in variants:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.01
		sm.height = 0.02
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		mi.material_override = m
		mi.position = Vector3(0.03 * i, 0, 0)
		holder.add_child(mi)
		i += 1
	var t := cam.get_tree().create_timer(0.35)
	t.timeout.connect(func():
		if is_instance_valid(holder):
			holder.queue_free()
		if is_instance_valid(warm_hole):
			warm_hole.visible = false      # the warm-up decal must not stay floating in the air
	)
