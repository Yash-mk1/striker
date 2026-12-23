class_name SkinFx
extends Node3D
## The living part of an epic or legendary skin, added to a first-person gun (also in the Armory and SHOP previews):
## Nightmare Tangle breathes smoke, Magma Blast drips lava, Galaxy sheds stars, Royal Tiger gold dust. Equipping the gun
## heats its paint for a moment, and a kill makes the glow surge with a burst of the skin's colour.
## Everything starts from points on the gun's own surface, so it fits every gun. Hidden while you aim.

static var _points := {}          # gun id -> {all, top, bottom}: surface points

var mats: Array[ShaderMaterial] = []
var tint := Color.WHITE
var _surge := 0.0
var _heat := 0.0
var _burst: CPUParticles3D
var _loops: Array[CPUParticles3D] = []
var _drips: MultiMeshInstance3D
var _drop: Array = []             # per drop: [point, time, hang time, size]
var _low: PackedVector3Array


## Returns null for skins without effects, and on Low graphics (skins don't show there).
static func attach(gun: Node3D, gun_id: String, finish: String) -> SkinFx:
	var info: Dictionary = GunSkins.FINISHES.get(finish, {})
	if Settings.quality < 1 or not info.has("fx"):
		return null
	var s := SkinFx.new()
	s.name = "SkinFx"
	s.tint = info.get("fx_color", Color.WHITE)
	for n in gun.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for i in (mi.mesh.get_surface_count() if mi.mesh else 0):
			var m := mi.get_surface_override_material(i) as ShaderMaterial
			if m and not (m in s.mats):
				s.mats.append(m)
	gun.add_child(s)
	s._build(str(info.fx), s._surface(gun, gun_id))
	return s


func _surface(gun: Node3D, gun_id: String) -> Dictionary:
	if _points.has(gun_id):
		return _points[gun_id]
	var all := PackedVector3Array()
	var body := ViewmodelLook._body_mesh(gun)
	if body:
		var x := SkinsPanel._rel(gun, body)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in body.mesh.get_surface_count():
			var v: PackedVector3Array = body.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
			for k in mini(v.size(), 700):
				all.append(x * v[rng.randi() % v.size()])
	if all.is_empty():
		all.append(Vector3.ZERO)
	# The lowest and highest point of each slice along the barrel
	var lo := {}
	var hi := {}
	for p in all:
		var c := int(floor(p.z / 0.035))
		if not lo.has(c) or p.y < lo[c].y:
			lo[c] = p
		if not hi.has(c) or p.y > hi[c].y:
			hi[c] = p
	_points[gun_id] = {"all": all, "bottom": PackedVector3Array(lo.values()), "top": PackedVector3Array(hi.values())}
	return _points[gun_id]


func _loop(points: PackedVector3Array, o: Dictionary) -> void:
	o.local = true
	o.preprocess = 1.0
	if Settings.quality < 2:
		o.amount = int(o.amount * 0.6)
	var p := Vfx.emitter(self, o)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = points
	_loops.append(p)


func _build(kind: String, pt: Dictionary) -> void:
	var puff := Vfx.curve([[0.0, 0.35], [0.5, 0.9], [1.0, 1.25]])
	match kind:
		"nightmare":
			_loop(pt.all, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 30, "life": 1.8, "size": Vector2(0.16, 0.16), "dir": Vector3(0, 1, 0.35),
				"spread": 90.0, "vel": Vector2(0.01, 0.07), "gravity": Vector3(0, 0.03, 0.03), "spin": 40.0, "scale_curve": puff,
				"colors": Vfx.ramp([[0.0, Color(0.16, 0.03, 0.27, 0.0)], [0.25, Color(0.20, 0.05, 0.34, 0.42)], [1.0, Color(0.05, 0.01, 0.09, 0.0)]])})
			_loop(pt.all, {"tex": Vfx.tex("smoke"), "amount": 20, "life": 1.5, "size": Vector2(0.12, 0.12), "dir": Vector3(0, 1, 0.3), "spread": 90.0,
				"vel": Vector2(0.02, 0.08), "gravity": Vector3(0, 0.04, 0.02), "spin": 70.0, "scale_curve": puff,
				"colors": Vfx.ramp([[0.0, Color(0.55, 0.15, 1.0, 0.0)], [0.3, Color(0.55, 0.16, 1.0, 0.34)], [1.0, Color(0.3, 0.05, 0.7, 0.0)]])})
			_motes(pt.all, 10, Color(0.85, 0.5, 1.0))
		"magma":
			_loop(pt.top, {"tex": Vfx.tex("flame"), "amount": 16, "life": 0.5, "size": Vector2(0.04, 0.07), "spread": 14.0, "vel": Vector2(0.01, 0.05),
				"gravity": Vector3(0, 0.06, 0.03), "colors": Vfx.ramp([[0.0, Color(1.6, 1.0, 0.3, 0.0)], [0.2, Color(1.8, 0.9, 0.24, 0.95)], [1.0, Color(0.9, 0.12, 0.02, 0.0)]])})
			_motes(pt.top, 9, Color(1.6, 0.6, 0.14))
			_make_drips(pt.bottom)
		"galaxy":
			_motes(pt.all, 18, Color(0.9, 0.92, 1.4), 0.018)
			_loop(pt.all, {"tex": Vfx.tex("soft"), "amount": 8, "life": 2.2, "size": Vector2(0.13, 0.13), "spread": 180.0, "vel": Vector2(0.01, 0.04),
				"colors": Vfx.ramp([[0.0, Color(0.35, 0.2, 1.0, 0.0)], [0.4, Color(0.35, 0.22, 1.0, 0.15)], [1.0, Color(0.1, 0.4, 1.0, 0.0)]])})
		"tiger":
			_motes(pt.all, 18, Color(1.5, 1.0, 0.36), 0.013)
	_burst = Vfx.emitter(self, {"tex": Vfx.tex("soft"), "amount": 26, "life": 0.7, "one_shot": true, "burst": 0.9, "size": Vector2(0.032, 0.032), "spread": 180.0,
		"vel": Vector2(0.15, 0.6), "damping": 0.7, "gravity": Vector3(0, 0.1, 0), "local": true, "colors": Vfx.ramp([[0.0, Color(tint * 1.6, 1.0)], [1.0, Color(tint, 0.0)]])})
	_burst.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_burst.emission_points = pt.all
	_burst.emitting = false


func _motes(points: PackedVector3Array, n: int, col: Color, size_ := 0.012) -> void:
	_loop(points, {"tex": Vfx.tex("soft"), "amount": n, "life": 1.4, "size": Vector2(size_, size_), "spread": 60.0, "vel": Vector2(0.03, 0.14),
		"gravity": Vector3(0, 0.05, 0), "colors": Vfx.ramp([[0.0, Color(col, 0.0)], [0.2, Color(col, 1.0)], [0.7, Color(col, 0.8)], [1.0, Color(col, 0.0)]])})


# ------------------------------------------------------------------ lava drops

const HANG := 0.75                # a drop swells and stretches this long before it lets go
const FALL := 0.62
const G := 1.9

func _make_drips(points: PackedVector3Array) -> void:
	_low = points
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	sp.radial_segments = 8
	sp.rings = 5
	mm.mesh = sp
	mm.instance_count = 9 if Settings.quality >= 2 else 6
	_drips = MultiMeshInstance3D.new()
	_drips.multimesh = mm
	_drips.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	_drips.material_override = m
	add_child(_drips)
	for i in mm.instance_count:
		_drop.append([_low[randi() % _low.size()], randf() * (HANG + FALL), randf_range(0.8, 1.25), randf_range(0.009, 0.015)])


func _drip(dt: float) -> void:
	# Lava falls to the real floor, whichever way the gun points.
	var down := (global_basis.orthonormalized().inverse() * Vector3.DOWN).normalized()
	var b := Basis(Quaternion(Vector3.UP, -down)) if down.y < 0.999 else Basis(Vector3.RIGHT, PI)
	for i in _drop.size():
		var d: Array = _drop[i]
		d[1] += dt
		var hang: float = HANG * d[2]
		if d[1] > hang + FALL:
			d[0] = _low[randi() % _low.size()]
			d[1] = 0.0
		var t: float = d[1]
		var r: float = d[3]
		var len_ := 1.0
		var off := 0.0
		var hot := 1.0
		if t < hang:
			var k := t / hang
			r *= 0.35 + 0.65 * k
			len_ = 1.0 + 1.7 * k * k
			off = r * len_ * 0.35
		else:
			var f := t - hang
			off = r + 0.5 * G * f * f
			len_ = 1.5 + f * 2.4
			r *= 1.0 - 0.55 * f / FALL
			hot = 1.0 - 0.6 * f / FALL
		_drips.multimesh.set_instance_transform(i, Transform3D(b.scaled_local(Vector3(r, r * len_, r)), d[0] + down * off))
		_drips.multimesh.set_instance_color(i, Color(2.4, 0.95 * hot, 0.16 * hot * hot))


# ------------------------------------------------------------------ moments

## The gun comes up: its paint starts glowing hot and cools into place.
func on_equip() -> void:
	_heat = 1.0
	_burst.restart()
	_burst.emitting = true


func on_kill() -> void:
	_surge = 1.0
	_burst.restart()
	_burst.emitting = true


## Aiming: nothing may float in front of the sight.
func set_aiming(on: bool) -> void:
	if visible == on:
		visible = not on


func _process(dt: float) -> void:
	if not is_visible_in_tree():
		return
	if _drips:
		_drip(dt)
	if _surge > 0.0 or _heat > 0.0:
		_surge = move_toward(_surge, 0.0, dt / 0.9)
		_heat = move_toward(_heat, 0.0, dt / 0.55)
		for m in mats:
			m.set_shader_parameter("surge", _surge * _surge)
			m.set_shader_parameter("heat", _heat * _heat)


# ------------------------------------------------------------------ how the gun moves

## Extra pose [position, rotation in degrees] while the gun comes up; p runs 0..1 and both ends are zero, so the timing
## and the aim are exactly those of any other gun.
static func equip_pose(style: String, p: float) -> Array:
	var q := 1.0 - p
	var fade := q * smoothstep(0.0, 0.12, p)
	match style:
		"bite":      # Devil's Fang: lunges in and snaps twice, like jaws
			var snap := absf(sin(p * PI * 2.5)) * fade
			return [Vector3(0, 0.05 * snap, -0.17 * sin(p * PI) * q), Vector3(26.0 * snap, 0, -14.0 * fade)]
		"slam":      # Magma Blast: swung up high, dropped hard, shudders
			var up := sin(clampf(p / 0.55, 0.0, 1.0) * PI) * 0.17
			var hit := sin((p - 0.55) * 62.0) * exp(-(p - 0.55) * 11.0) if p > 0.55 else 0.0
			return [Vector3(0, up - 0.035 * hit, 0), Vector3(up * 170.0 - 9.0 * hit, 0, 4.0 * hit) * (1.0 - smoothstep(0.92, 1.0, p))]
		"drift":     # Nightmare Tangle: floats in from the side, swaying like smoke
			return [Vector3(-0.13 * fade, 0.05 * sin(p * PI * 2.0) * q, 0.05 * fade), Vector3(8.0 * sin(p * PI * 2.0) * q, -26.0 * fade, 34.0 * sin(p * PI * 1.5) * q)]
		"glitch":    # Neon Circuit: jumps between poses, then locks
			var st := floorf(p * 11.0)
			var k := q if p < 0.75 else 0.0
			return [Vector3(sin(st * 12.9), sin(st * 78.2), 0) * 0.035 * k, Vector3(sin(st * 37.7) * 9.0, sin(st * 51.3) * 12.0, sin(st * 9.1) * 16.0) * k]
		"roar":      # Dragon Scale: rears up and shakes its head
			var up2 := sin(p * PI) * q
			return [Vector3(0, 0.05 * up2, 0.05 * up2), Vector3(44.0 * up2, sin(p * 34.0) * 9.0 * up2, sin(p * 34.0) * 7.0 * up2)]
		"orbit":     # Galaxy: one slow circle into the hand
			return [Vector3(cos(p * TAU) - 1.0, sin(p * TAU), 0) * 0.07 * smoothstep(0.0, 0.2, p) * q, Vector3(0, 20.0 * sin(p * TAU) * q, 40.0 * sin(p * PI) * q)]
		"pounce":    # Royal Tiger: crouches back, then springs forward
			var back := sin(clampf(p / 0.5, 0.0, 1.0) * PI)
			var leap := sin(clampf((p - 0.42) / 0.58, 0.0, 1.0) * PI)
			return [Vector3(0, -0.03 * back + 0.03 * leap, 0.10 * back - 0.13 * leap), Vector3(-15.0 * back + 12.0 * leap, 0, 11.0 * back)]
	return [Vector3.ZERO, Vector3.ZERO]


## The same for a reload (t 0..1): each skin carries the gun its own way while the magazine is out, and closes with its
## own snap. Zero at both ends.
static func reload_pose(style: String, t: float) -> Array:
	var mid := smoothstep(0.08, 0.28, t) * (1.0 - smoothstep(0.66, 0.84, t))
	var end := sin(clampf((t - 0.8) / 0.2, 0.0, 1.0) * PI)
	match style:
		"bite":
			return [Vector3(0, 0, -0.07 * end), Vector3(10.0 * mid + 15.0 * end * absf(cos(t * 40.0)), 0, -20.0 * mid)]
		"slam":
			return [Vector3(0, 0.05 * mid - 0.05 * end, 0), Vector3(20.0 * mid - 11.0 * end, 0, 0)]
		"drift":
			return [Vector3(0.02 * sin(t * 9.0), 0.025 * sin(t * 7.0), 0) * mid, Vector3(5.0 * sin(t * 8.0), 11.0 * sin(t * 6.0), 13.0 * sin(t * 7.0)) * mid]
		"glitch":
			var st := floorf(t * 16.0)
			return [Vector3(sin(st * 12.9), sin(st * 78.2), 0) * 0.012 * mid, Vector3(sin(st * 37.7), sin(st * 51.3), sin(st * 9.1)) * 6.0 * mid]
		"roar":
			return [Vector3.ZERO, Vector3(16.0 * mid + 13.0 * end, 0, sin(t * 60.0) * 4.0 * end)]
		"orbit":
			return [Vector3(cos(t * TAU), sin(t * TAU), 0) * 0.022 * mid, Vector3(0, 12.0 * sin(t * TAU) * mid, -22.0 * mid)]
		"pounce":
			return [Vector3(0, 0, 0.05 * mid - 0.08 * end), Vector3(-8.0 * mid + 9.0 * end, 0, 10.0 * mid)]
	return [Vector3.ZERO, Vector3.ZERO]
