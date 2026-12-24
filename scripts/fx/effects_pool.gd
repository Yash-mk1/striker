class_name EffectsPool
extends Node3D
## Reuses the objects behind shot effects (tracers, sparks, blood puffs, bullet holes, muzzle flash)
## instead of creating and freeing nodes on every shot. A busy fight fires dozens of shots a second;
## creating that many nodes, meshes, lights and timers was a steady source of small hitches on phones.

const TRACERS := 24
const SPARKS := 14
const PUFFS := 10
const HOLES := 48

const ATLAS := "res://assets/textures/fx/gun_fx.png"    # tools/art/make_gun_fx.py
var _tracer_mesh: ArrayMesh
var _hole_meshes: Array[ArrayMesh] = []
var _flash_meshes: Array[ArrayMesh] = []    # four stars, each with the flame tongue along the barrel
var _spark_mesh: ArrayMesh
var _pops: Array[MeshInstance3D] = []       # white-hot pop where a bullet lands
var _pop_i := 0
var _quad_puff: QuadMesh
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
var _smokes: Array[CPUParticles3D] = []     # lingering gun smoke
var _smoke_i := 0
var _dusts: Array[CPUParticles3D] = []      # plaster dust where a bullet lands
var _dust_i := 0
var _shell_mm: MultiMesh                    # every brass casing in the scene: one draw call
var _shells: Array = []                     # active casings [{pos, vel, rot, spin, t, size, slot}]
var _shell_free: Array = []
const SHELLS := 20
const POPS := 8
const SMOKES := 6
const DUSTS := 8

static var _mats_ready := false
static var m_tracer: StandardMaterial3D
static var m_flash: StandardMaterial3D
static var m_pop: StandardMaterial3D
static var m_hole: StandardMaterial3D
static var m_spark: StandardMaterial3D
static var m_puff: StandardMaterial3D
static var m_smoke: StandardMaterial3D
static var m_dust: StandardMaterial3D
static var m_brass: StandardMaterial3D
static var _textures := {}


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


## A soft round blob, drawn once.
static func _tex(kind: String) -> ImageTexture:
	if _textures.has(kind):
		return _textures[kind]
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (float(x) + 0.5) / n * 2.0 - 1.0
			var dy := (float(y) + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var c := Color(1, 1, 1, 0)
			c = Color(1, 1, 1, pow(clampf(1.0 - r, 0.0, 1.0), 2.0))
			img.set_pixel(x, y, c)
	var t := ImageTexture.create_from_image(img)
	_textures[kind] = t
	return t


static func _mats() -> void:
	if _mats_ready:
		return
	_mats_ready = true
	m_tracer = StandardMaterial3D.new()
	m_tracer.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_tracer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_tracer.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_tracer.albedo_texture = load(ATLAS)
	m_tracer.albedo_color = Color(2.2, 1.9, 1.5, 0.8)       # above 1: picked up by the glow pass
	m_tracer.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_flash = StandardMaterial3D.new()
	m_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_flash.albedo_color = Color(1.8, 1.6, 1.4, 1.0)
	m_flash.albedo_texture = load(ATLAS)
	m_flash.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_pop = m_flash.duplicate()
	m_pop.no_depth_test = false
	m_pop.render_priority = 0
	m_flash.no_depth_test = true
	m_flash.render_priority = 10
	m_hole = StandardMaterial3D.new()
	m_hole.albedo_color = Color(1, 1, 1, 1)
	m_hole.albedo_texture = load(ATLAS)
	m_hole.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_hole.roughness = 0.95
	m_spark = StandardMaterial3D.new()
	m_spark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_spark.albedo_color = Color(2.6, 2.3, 2.0)
	m_spark.albedo_texture = load(ATLAS)
	m_spark.cull_mode = BaseMaterial3D.CULL_DISABLED
	m_spark.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_spark.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m_spark.vertex_color_use_as_albedo = true
	m_puff = StandardMaterial3D.new()
	m_puff.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_puff.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_puff.albedo_color = Color(1.0, 0.35, 0.25, 0.8)
	m_puff.albedo_texture = _tex("soft")
	m_puff.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_smoke = StandardMaterial3D.new()
	m_smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m_smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m_smoke.albedo_texture = _tex("soft")
	m_smoke.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m_smoke.vertex_color_use_as_albedo = true
	m_dust = m_smoke.duplicate()
	m_brass = StandardMaterial3D.new()
	m_brass.albedo_color = Color(0.86, 0.66, 0.26)
	m_brass.metallic = 0.85
	m_brass.roughness = 0.32


func _ready() -> void:
	_mats()
	_tracer_mesh = _strips(Rect2(0.5, 0.25, 0.5, 0.25), 0.05, -0.5, 0.5, Vector3.FORWARD)
	_spark_mesh = _strips(Rect2(0.5, 0.25, 0.5, 0.25), 0.016, -0.06, 0.06, Vector3.UP)
	for k in 4:
		_hole_meshes.append(_card(Rect2(k * 0.25, 0.5, 0.25, 0.25), 0.15))
		_flash_meshes.append(_flash_mesh(k))
	_quad_puff = QuadMesh.new()
	_quad_puff.size = Vector2(0.07, 0.07)
	_shell_mm = MultiMesh.new()
	_shell_mm.transform_format = MultiMesh.TRANSFORM_3D
	_shell_mm.mesh = _casing_mesh()
	_shell_mm.instance_count = SHELLS
	for i in SHELLS:
		_shell_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
		_shell_free.append(i)
	var smi := MultiMeshInstance3D.new()
	smi.multimesh = _shell_mm
	smi.material_override = m_brass
	smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smi.custom_aabb = AABB(Vector3(-300, -10, -300), Vector3(600, 60, 600))
	add_child(smi)


## Two crossed strips along `axis` showing one atlas region (its left edge at `from`, right edge at `to`).
static func _strips(uv: Rect2, width: float, from: float, to: float, axis: Vector3, st: SurfaceTool = null) -> ArrayMesh:
	var own := st == null
	if own:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var side := Vector3.RIGHT
	for s in [side, axis.cross(side)]:
		var w: Vector3 = s * width * 0.5
		_quad(st, [axis * from - w, axis * to - w, axis * to + w, axis * from + w], uv, (s as Vector3).cross(axis))
	return st.commit() if own else null


static func _card(uv: Rect2, size: float, st: SurfaceTool = null) -> ArrayMesh:
	var own := st == null
	if own:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := size * 0.5
	_quad(st, [Vector3(-h, -h, 0), Vector3(h, -h, 0), Vector3(h, h, 0), Vector3(-h, h, 0)], uv, Vector3.BACK)
	return st.commit() if own else null


static func _quad(st: SurfaceTool, p: Array, uv: Rect2, n: Vector3) -> void:
	var e := 0.002
	var u0 := uv.position.x + e
	var u1 := uv.end.x - e
	var v0 := uv.position.y + e
	var v1 := uv.end.y - e
	var t := [Vector2(u0, v1), Vector2(u1, v1), Vector2(u1, v0), Vector2(u0, v0)]
	for i in [0, 2, 1, 0, 3, 2]:
		st.set_normal(n)
		st.set_uv(t[i])
		st.add_vertex(p[i])


## The star faces back at the shooter, the flame tongue runs out along the barrel (-Z). 1 unit = the star's width.
static func _flash_mesh(k: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_card(Rect2(k * 0.25, 0.0, 0.25, 0.25), 1.0, st)
	_strips(Rect2(0.0, 0.25, 0.5, 0.25), 0.55, 0.0, 1.25, Vector3.FORWARD, st)
	return st.commit()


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
	_update_shells(dt)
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
		h.material_override = m_hole
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(h)
		_holes.append(h)
	else:
		h = _holes[_hole_i]
		_hole_i = (_hole_i + 1) % HOLES
	h.visible = true
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	h.mesh = _hole_meshes[randi() % 4]
	h.look_at_from_position(pos + normal * 0.004, pos - normal, up)
	h.rotate_object_local(Vector3.BACK, randf() * TAU)
	h.scale = Vector3.ONE * randf_range(0.8, 1.15)
	return h


## What a bullet does depends on what it hit: metal throws long sparks, wood splinters, stone puffs dust.
func impact(pos: Vector3, normal: Vector3, surface: String) -> void:
	hole(pos, normal)
	match surface:
		"metal":
			sparks(pos, normal, 1.5, Color(1.0, 0.9, 0.7))
			pop(pos, normal, 0.24)
		"wood":
			sparks(pos, normal, 0.7, Color(0.07, 0.045, 0.025))
			dust(pos, normal, Color(0.5, 0.36, 0.22, 0.5))
		_:
			sparks(pos, normal, 0.8, Color(1.0, 0.72, 0.4))
			pop(pos, normal, 0.13)
			dust(pos, normal)


func pop(pos: Vector3, normal: Vector3, size: float) -> void:
	var q: MeshInstance3D
	if _pops.size() < POPS:
		q = MeshInstance3D.new()
		q.material_override = m_pop
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(q)
		_pops.append(q)
	else:
		q = _pops[_pop_i]
		_pop_i = (_pop_i + 1) % POPS
	q.mesh = _flash_meshes[randi() % 4]
	var up := Vector3.UP if absf(normal.dot(Vector3.UP)) < 0.98 else Vector3.FORWARD
	q.look_at_from_position(pos + normal * 0.02, pos + normal, up)       # flame tongue points off the wall
	q.scale = Vector3.ONE * size * randf_range(0.8, 1.2)
	q.visible = true
	_show_flash(q, 0.05)


## Switches `q` off after `t` seconds (a gun firing again before that just restarts the clock).
func _show_flash(q: Node3D, t: float) -> void:
	for f in _flashes:
		if is_same(f.node, q):
			f.t = t
			return
	_flashes.append({"node": q, "t": t})


func sparks(pos: Vector3, normal: Vector3, power := 1.0, tint := Color(1.0, 0.8, 0.5)) -> void:
	var p: CPUParticles3D
	if _sparks.size() < SPARKS:
		p = CPUParticles3D.new()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
		p.emitting = false
		p.one_shot = true
		p.amount = 10
		p.lifetime = 0.3
		p.explosiveness = 1.0
		p.spread = 35.0
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 5.0
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.2
		p.particle_flag_align_y = true       # streaks point the way they fly
		p.spread = 48.0
		var fade := Gradient.new()
		fade.set_color(0, Color(1, 1, 1, 1))
		fade.set_color(1, Color(1, 0.45, 0.2, 0))
		p.color_ramp = fade
		p.mesh = _spark_mesh
		p.material_override = m_spark
		add_child(p)
		_sparks.append(p)
	else:
		p = _sparks[_spark_i]
		_spark_i = (_spark_i + 1) % SPARKS
	p.initial_velocity_min = 2.0 * power
	p.initial_velocity_max = 6.5 * power
	p.color = tint
	p.direction = normal
	p.global_position = pos + normal * 0.02
	p.restart()
	p.emitting = true


func puff(pos: Vector3, normal: Vector3) -> void:
	var p: CPUParticles3D
	if _puffs.size() < PUFFS:
		p = CPUParticles3D.new()
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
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
static var _tints := {}
static func _tinted_flash(c: Color) -> StandardMaterial3D:
	if not _tints.has(c):
		var m := m_flash.duplicate() as StandardMaterial3D
		m.albedo_color = Color(c.r * 2.4 + 0.25, c.g * 2.4 + 0.25, c.b * 2.4 + 0.25, 1.0)
		_tints[c] = m
	return _tints[c]


func muzzle_flash(parent: Node3D, local_pos: Vector3, suppressed: bool, size_mult: float, tint := Color.TRANSPARENT) -> void:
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
	q.material_override = m_flash if tint.a == 0.0 else _tinted_flash(tint)     # a skin colours its own flash
	q.mesh = _flash_meshes[randi() % 4]
	q.scale = Vector3.ONE * (0.06 if suppressed else 0.13) * size_mult * randf_range(0.8, 1.2)
	q.position = local_pos
	q.rotation.z = randf() * TAU
	q.visible = true
	_show_flash(q, 0.04)
	if not suppressed:
		if _light == null:
			_light = OmniLight3D.new()
			_light.light_color = Color(1.0, 0.75, 0.45)
			_light.light_energy = 1.6
			_light.omni_range = 4.0
			_light.shadow_enabled = false
			_light.visible = false
			add_child(_light)
		_light.light_color = Color(1.0, 0.75, 0.45) if tint.a == 0.0 else tint
		_light.global_position = parent.global_transform * local_pos
		_light.visible = true
		_light_t = 0.04
		smoke(parent.global_transform * local_pos, -parent.global_transform.basis.z.normalized())


## A wisp of gun smoke that hangs where the shot was fired.
func smoke(pos: Vector3, dir: Vector3) -> void:
	var p: CPUParticles3D
	if _smokes.size() < SMOKES:
		p = _soft_burst(3, 0.6, 24.0, 0.2, 0.7, m_smoke, 0.08, 2.6, Color(0.6, 0.6, 0.63, 0.13))   # thin: it hangs right where you aim
		p.gravity = Vector3(0, 0.25, 0)
		_smokes.append(p)
	else:
		p = _smokes[_smoke_i]
		_smoke_i = (_smoke_i + 1) % SMOKES
	p.direction = dir
	p.global_position = pos
	p.restart()
	p.emitting = true


## Plaster dust kicked up where a bullet lands.
func dust(pos: Vector3, normal: Vector3, tint := Color(0.82, 0.74, 0.62, 0.42)) -> void:
	var p: CPUParticles3D
	if _dusts.size() < DUSTS:
		p = _soft_burst(5, 0.55, 65.0, 0.3, 1.1, m_dust, 0.1, 2.6, Color(0.82, 0.74, 0.62, 0.42))
		p.gravity = Vector3(0, -0.6, 0)
		_dusts.append(p)
	else:
		p = _dusts[_dust_i]
		_dust_i = (_dust_i + 1) % DUSTS
	p.color_ramp.set_color(0, tint)
	p.color_ramp.set_color(1, Color(tint, 0.0))
	p.direction = normal
	p.global_position = pos + normal * 0.03
	p.restart()
	p.emitting = true


## A bottleneck cartridge case turned on a lathe: rim, groove, body, shoulder, open neck.
static func _casing_mesh() -> ArrayMesh:
	var prof := [[0.0, 0.0], [0.0058, 0.0], [0.0058, 0.0016], [0.0046, 0.0026], [0.0058, 0.004], [0.0055, 0.024],
		[0.0038, 0.028], [0.0038, 0.034], [0.0028, 0.034], [0.0028, 0.026]]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 8
	for i in prof.size() - 1:
		var d := Vector2(prof[i + 1][0] - prof[i][0], prof[i + 1][1] - prof[i][1]).normalized()
		for k in seg:
			var v := []
			for c in [[i, k], [i, k + 1], [i + 1, k + 1], [i + 1, k]]:
				var an: float = TAU * float(c[1]) / seg
				var out := Vector3(cos(an), 0, sin(an))
				v.append([out * d.y + Vector3.DOWN * d.x, out * float(prof[c[0]][0]) + Vector3.UP * (float(prof[c[0]][1]) - 0.017)])
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_normal(v[t][0])
				st.add_vertex(v[t][1])
	return st.commit()


func _soft_burst(amount: int, life: float, spread: float, v_min: float, v_max: float, mat: Material, size: float,
		grow: float, tint: Color) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
	p.emitting = false
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.9
	p.spread = spread
	p.initial_velocity_min = v_min
	p.initial_velocity_max = v_max
	p.damping_min = 0.6
	p.damping_max = 1.2
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	p.mesh = q
	p.material_override = mat
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0 / grow))
	curve.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = curve
	p.scale_amount_min = grow
	p.scale_amount_max = grow * 1.3
	var g := Gradient.new()
	g.set_color(0, tint)
	g.set_color(1, Color(tint, 0.0))
	p.color_ramp = g
	add_child(p)
	return p


## A spent brass casing flies out of the gun and clatters on the floor. `size` 1 = rifle round.
func eject_shell(pos: Vector3, vel: Vector3, size: float) -> void:
	if _shell_free.is_empty():
		return
	var slot: int = _shell_free.pop_back()
	_shells.append({"pos": pos, "vel": vel, "rot": Vector3(randf() * TAU, randf() * TAU, 0.0),
		"spin": Vector3(randf_range(-30, 30), randf_range(-30, 30), randf_range(-20, 20)), "t": 0.0, "size": size, "slot": slot})


func _update_shells(dt: float) -> void:
	var i := _shells.size() - 1
	while i >= 0:
		var sh: Dictionary = _shells[i]
		sh.t += dt
		var v: Vector3 = sh.vel
		v.y -= 9.8 * dt
		var pos: Vector3 = sh.pos + v * dt
		var rot: Vector3 = sh.rot + (sh.spin as Vector3) * dt
		if pos.y < 0.012:
			pos.y = 0.012
			if absf(v.y) > 0.5:
				v.y = -v.y * 0.32
			else:
				v.y = 0.0
			v.x *= 0.55
			v.z *= 0.55
			sh.spin = (sh.spin as Vector3) * 0.4
		sh.vel = v
		sh.pos = pos
		sh.rot = rot
		var grow := minf(sh.t / 0.18, 1.0)
		var life_fade := clampf((3.5 - sh.t) / 0.5, 0.0, 1.0)
		var k: float = sh.size * (0.4 + 0.6 * grow) * life_fade
		_shell_mm.set_instance_transform(sh.slot, Transform3D(Basis.from_euler(rot).scaled(Vector3(k, k, k)), pos))
		if sh.t >= 3.5:
			_shell_mm.set_instance_transform(sh.slot, Transform3D(Basis().scaled(Vector3.ZERO), Vector3.ZERO))
			_shell_free.append(sh.slot)
			_shells.remove_at(i)
		i -= 1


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
	pool.pop(at.call(corner), cam.global_transform.basis.z, 0.02)
	pool.puff(at.call(corner), cam.global_transform.basis.z)
	pool.smoke(at.call(corner), cam.global_transform.basis.z)
	pool.dust(at.call(corner), cam.global_transform.basis.z)
	pool.eject_shell(at.call(corner), Vector3.ZERO, 0.2)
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
	if Efk.on():
		for path in [Efk.FIREWALL, Efk.FIREWALL_END]:
			var fx := Efk.emitter(holder, path, Vector3.ZERO)
			fx.scale = Vector3.ONE * 0.004
			fx.call("play")
	var t := cam.get_tree().create_timer(0.35)
	t.timeout.connect(func():
		if is_instance_valid(holder):
			holder.queue_free()
		if is_instance_valid(warm_hole):
			warm_hole.visible = false      # the warm-up decal must not stay floating in the air
	)
