class_name Vfx
extends RefCounted
## Layered visual effects for abilities: flame, smoke, ice, sparks, shock rings and explosions.
## Textures are drawn once in code (a few KB, no files), then shared by every effect. Each look is
## several layers: a ground decal, the main particles, secondary particles (embers / mist / dust)
## and a light, because one orange disc and some squares never read as fire or ice.
## Everything here is visual only; gameplay stays in the effect classes.

static var _cache := {}


# --- Textures -----------------------------------------------------------------------------

const KINDS := ["soft", "flame", "smoke", "spark", "ring", "fire_floor", "scorch", "frost_floor", "shard", "toxic"]


static func tex(kind: String) -> Texture2D:
	if _cache.has(kind):
		return _cache[kind]
	var t: Texture2D
	match kind:
		"soft": t = _make("soft", 64, 64)
		"flame": t = _make("flame", 64, 96)
		"smoke": t = _make("smoke", 64, 64)
		"spark": t = _make("spark", 32, 32)
		"ring": t = _make("ring", 128, 128)
		"fire_floor": t = _make("fire_floor", 128, 128)
		"scorch": t = _make("scorch", 128, 128)
		"frost_floor": t = _make("frost_floor", 128, 128)
		"shard": t = _make("shard", 32, 64)
		"toxic": t = _make("toxic", 64, 64)
		_: t = _make("soft", 64, 64)
	_cache[kind] = t
	return t


static func _noise(freq: float, kind := FastNoiseLite.TYPE_SIMPLEX_SMOOTH, seed_v := 1) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = kind
	n.frequency = freq
	n.seed = seed_v
	return n


static func _make(kind: String, w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var fbm := _noise(0.05, FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 7)
	fbm.fractal_type = FastNoiseLite.FRACTAL_FBM
	fbm.fractal_octaves = 3
	var cells := _noise(0.045, FastNoiseLite.TYPE_CELLULAR, 11)
	cells.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	for y in h:
		for x in w:
			var u := (float(x) + 0.5) / float(w) * 2.0 - 1.0          # -1..1 across
			var vy := (float(y) + 0.5) / float(h) * 2.0 - 1.0          # -1..1 down
			var r := sqrt(u * u + vy * vy)
			var col := Color(1, 1, 1, 0)
			match kind:
				"soft":
					col.a = clampf(exp(-r * r * 3.2) * (1.0 - smoothstep(0.8, 1.0, r)), 0.0, 1.0)
				"smoke":
					var n := fbm.get_noise_2d(float(x) * 1.6, float(y) * 1.6) * 0.5 + 0.5
					var mask := 1.0 - smoothstep(0.35, 1.0, r)
					col.a = clampf((n * 1.5 - 0.25) * mask, 0.0, 1.0)
					var shade := 0.72 + 0.28 * n
					col.r = shade
					col.g = shade
					col.b = shade
				"spark":
					var core := exp(-r * r * 22.0)
					var cross := maxf(exp(-u * u * 260.0) * (1.0 - absf(vy)), exp(-vy * vy * 260.0) * (1.0 - absf(u)))
					col.a = clampf(maxf(core, cross * 0.8) * (1.0 - smoothstep(0.85, 1.0, r)), 0.0, 1.0)
				"ring":
					var d := (r - 0.9) / 0.075
					col.a = clampf(exp(-d * d) + 0.14 * (1.0 - r) * (1.0 - smoothstep(0.9, 1.0, r)), 0.0, 1.0)
				"flame":
					# A tall teardrop: round at the bottom, drawn out to a licking tip.
					var up := 1.0 - float(y) / float(h)                 # 0 at the bottom, 1 at the tip
					var half := (1.0 - pow(up, 1.35)) * minf(1.0, up * 5.0 + 0.4) * 0.9
					var wob := fbm.get_noise_2d(float(x) * 1.8, float(y) * 1.2) * 0.22 * up
					var edge := 1.0 - absf(u - wob) / maxf(half, 0.001)
					var n := fbm.get_noise_2d(float(x) * 1.5 + 40.0, float(y) * 1.5) * 0.5 + 0.5
					var a := clampf(edge, 0.0, 1.0)
					a = pow(a, 1.1) * (0.62 + 0.45 * n)
					col.a = clampf(a * smoothstep(0.0, 0.05, up), 0.0, 1.0)
					# Hot pale core, orange body: the particle colour then cools it over its life.
					var core := clampf(pow(a, 2.2) * (1.15 - up * 0.7), 0.0, 1.0)
					col.r = 1.0
					col.g = lerpf(0.45, 0.97, core)
					col.b = lerpf(0.08, 0.7, core * core)
				"fire_floor":
					var heat := 1.0 - pow(clampf(r, 0.0, 1.0), 2.2)
					var c := cells.get_noise_2d(float(x), float(y))
					var n := fbm.get_noise_2d(float(x) * 1.2, float(y) * 1.2) * 0.5 + 0.5
					var crack := 1.0 - smoothstep(0.0, 0.2, c)
					var v := heat * (0.12 + 0.3 * n + 0.8 * crack)
					col.a = clampf(v, 0.0, 1.0)
					col.r = 1.0
					col.g = lerpf(0.35, 0.85, clampf(crack * 0.8 + heat * 0.35, 0.0, 1.0))
					col.b = lerpf(0.04, 0.3, crack * heat)
				"scorch":
					var n := fbm.get_noise_2d(float(x) * 1.4, float(y) * 1.4) * 0.5 + 0.5
					var edge := 1.0 - smoothstep(0.55 + 0.25 * n, 1.0, r)
					col.a = clampf(edge * 0.8, 0.0, 1.0)
					col.r = 0.025
					col.g = 0.02
					col.b = 0.018
				"frost_floor":
					var c := cells.get_noise_2d(float(x), float(y))
					var line := 1.0 - smoothstep(0.0, 0.1, c)
					var n := fbm.get_noise_2d(float(x) * 1.1, float(y) * 1.1) * 0.5 + 0.5
					var edge := (1.0 - smoothstep(0.82, 1.0, r)) * (0.7 + 0.3 * n)
					# Cracked sheet ice: pale body, white crack lines, a thin bright rim.
					var rim := exp(-pow((r - 0.9) / 0.05, 2.0)) * 0.5
					col.a = clampf((0.28 + 0.4 * n + 0.55 * line) * edge + rim, 0.0, 1.0)
					var white := clampf(line * 0.9 + rim, 0.0, 1.0)
					col.r = lerpf(0.5, 0.97, white)
					col.g = lerpf(0.78, 1.0, white)
					col.b = lerpf(0.97, 1.0, white)
				"shard":
					# A tall faceted crystal in profile: bright left face, darker right face.
					var up := 1.0 - float(y) / float(h)
					var half := (1.0 - pow(up, 1.6)) * 0.85
					var inside := 1.0 - absf(u) / maxf(half, 0.001)
					col.a = clampf(inside * 3.0, 0.0, 1.0) * smoothstep(0.0, 0.03, up)
					var face := 0.75 if u < 0.0 else 0.5
					col.r = face * 0.8
					col.g = face * 0.95 + 0.15
					col.b = 1.0
				"toxic":
					var n := fbm.get_noise_2d(float(x) * 1.7, float(y) * 1.7) * 0.5 + 0.5
					var mask := 1.0 - smoothstep(0.3, 1.0, r)
					col.a = clampf((n * 1.6 - 0.3) * mask, 0.0, 1.0)
					col.r = 0.55 + 0.2 * n
					col.g = 1.0
					col.b = 0.3
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# --- Materials ----------------------------------------------------------------------------

## A particle or decal material: unshaded, drawn from a texture, tinted by the particle colour.
static func mat(texture: Texture2D, additive := true, billboard := true, tint := Color.WHITE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = texture
	m.albedo_color = tint
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
	return m


static func ramp(stops: Array) -> Gradient:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s in stops:
		offs.append(float(s[0]))
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	return g


static func curve(points: Array) -> Curve:
	var c := Curve.new()
	for p in points:
		c.add_point(Vector2(float(p[0]), float(p[1])))
	return c


# --- Building blocks ----------------------------------------------------------------------

## One particle emitter. Keys: tex, additive, amount, life, size (Vector2), shape (sphere|disc|box|point),
## radius, extents, dir, spread, vel (Vector2 min,max), gravity, colors (Gradient), scale (Vector2 min,max),
## scale_curve, one_shot, burst, spin (deg/s), pos, damping, preprocess.
static func emitter(parent: Node3D, o: Dictionary) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = int(o.get("amount", 16))
	p.lifetime = float(o.get("life", 1.0))
	p.one_shot = bool(o.get("one_shot", false))
	p.explosiveness = float(o.get("burst", 0.0))
	p.randomness = 0.6
	p.local_coords = bool(o.get("local", false))
	var shape := str(o.get("shape", "point"))
	match shape:
		"sphere":
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			p.emission_sphere_radius = float(o.get("radius", 1.0))
		"disc":
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
			p.emission_ring_axis = Vector3.UP
			p.emission_ring_height = 0.05
			p.emission_ring_radius = float(o.get("radius", 1.0))
			p.emission_ring_inner_radius = float(o.get("inner", 0.0))
		"box":
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
			p.emission_box_extents = o.get("extents", Vector3.ONE)
		_:
			p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINT
	p.direction = o.get("dir", Vector3.UP)
	p.spread = float(o.get("spread", 20.0))
	var v: Vector2 = o.get("vel", Vector2(0.5, 1.5))
	p.initial_velocity_min = v.x
	p.initial_velocity_max = v.y
	p.gravity = o.get("gravity", Vector3.ZERO)
	p.damping_min = float(o.get("damping", 0.0))
	p.damping_max = float(o.get("damping", 0.0))
	var sc: Vector2 = o.get("scale", Vector2(0.8, 1.2))
	p.scale_amount_min = sc.x
	p.scale_amount_max = sc.y
	if o.has("scale_curve"):
		p.scale_amount_curve = o.scale_curve
	if o.has("colors"):
		p.color_ramp = o.colors
	var sp := float(o.get("spin", 0.0))
	if sp != 0.0:
		p.angle_min = -180.0
		p.angle_max = 180.0
		p.angular_velocity_min = -sp
		p.angular_velocity_max = sp
	var q := QuadMesh.new()
	q.size = o.get("size", Vector2(1, 1))
	p.mesh = q
	p.material_override = mat(o.get("tex", tex("soft")), bool(o.get("additive", true)))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.position = o.get("pos", Vector3.ZERO)
	parent.add_child(p)
	return p


## A flat textured quad lying on the floor (decals, shock rings).
static func ground_quad(parent: Node3D, texture: Texture2D, radius: float, color: Color, additive := true,
		y := 0.04, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = q
	mi.rotation = Vector3(-PI * 0.5, 0.0, rot)
	mi.position.y = y
	mi.material_override = mat(texture, additive, false, color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Expanding ring on the floor that fades as it grows.
static func shock_ring(parent: Node3D, radius: float, color: Color, time := 0.55, y := 0.1, from := 0.15) -> void:
	var mi := ground_quad(parent, tex("ring"), 1.0, color, true, y)
	mi.scale = Vector3(radius * from, radius * from, 1.0)
	var m := mi.material_override as StandardMaterial3D
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, radius, 1.0), time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(m, "albedo_color:a", 0.0, time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(mi.queue_free)


## A light that flickers (fire) or holds steady (cold), and fades with the effect.
class Glow extends OmniLight3D:
	var base := 2.0
	var flicker := 0.3
	var speed := 11.0
	var fade_in := 0.25
	var life := 0.0                 # 0 = until freed
	var _t := 0.0
	var _seed := randf() * 100.0

	func _ready() -> void:
		shadow_enabled = false
		light_energy = 0.0

	func _process(dt: float) -> void:
		_t += dt
		var k := minf(_t / maxf(fade_in, 0.01), 1.0)
		if life > 0.0:
			k = minf(k, clampf((life - _t) / 0.5, 0.0, 1.0))
		var f := 1.0 + flicker * (sin(_t * speed + _seed) * 0.5 + sin(_t * speed * 2.3 + _seed * 1.7) * 0.5)
		light_energy = base * k * f


static func glow(parent: Node3D, color: Color, energy: float, rng: float, y := 0.8, flicker := 0.3, life := 0.0) -> Glow:
	var g := Glow.new()
	g.light_color = color
	g.base = energy
	g.omni_range = rng
	g.flicker = flicker
	g.life = life
	g.position.y = y
	parent.add_child(g)
	return g


# --- Complete looks -----------------------------------------------------------------------

## A burning patch of ground: scorch mark, glowing cracks, flames, embers, smoke and a flickering light.
static func fire_patch(parent: Node3D, radius: float, life: float) -> void:
	var scorch := ground_quad(parent, tex("scorch"), radius * 1.08, Color(1, 1, 1, 0.0), false, 0.03)
	scorch.create_tween().tween_property(scorch.material_override, "albedo_color:a", 1.0, 0.8)
	var floor_glow := ground_quad(parent, tex("fire_floor"), radius * 1.02, Color(1.0, 0.62, 0.35, 0.8), true, 0.045)
	floor_glow.add_child(Pulse.new(floor_glow.material_override, 0.8, 0.2, 7.0))
	glow(parent, Color(1.0, 0.55, 0.2), 2.6, radius * 1.6, 1.0, 0.28, life)
	if Efk.on():
		Efk.play(parent, Efk.GROUND_FIRE, Vector3.ONE * (radius / Efk.FIRE_RADIUS), life)
		return
	var n_flames := clampi(int(radius * 14.0), 28, 80)
	var flame_colors := ramp([[0.0, Color(1.0, 1.0, 1.0, 0.0)], [0.12, Color(1.0, 0.95, 0.8, 0.95)],
		[0.45, Color(1.0, 0.55, 0.2, 0.85)], [0.8, Color(0.55, 0.1, 0.02, 0.4)], [1.0, Color(0.2, 0.02, 0.0, 0.0)]])
	emitter(parent, {"tex": tex("flame"), "amount": n_flames, "life": 0.95, "size": Vector2(1.25, 1.9),
		"shape": "disc", "radius": radius * 0.95, "dir": Vector3.UP, "spread": 8.0, "vel": Vector2(1.2, 2.6),
		"gravity": Vector3(0, 1.2, 0), "scale": Vector2(0.75, 1.35), "scale_curve": curve([[0, 0.55], [0.25, 1.0], [1, 0.25]]),
		"colors": flame_colors, "spin": 0.0, "pos": Vector3(0, 0.05, 0)})
	# A second, lower layer of flame for density at the edges.
	emitter(parent, {"tex": tex("soft"), "amount": int(n_flames * 0.5), "life": 0.7, "size": Vector2(1, 1),
		"shape": "disc", "radius": radius, "dir": Vector3.UP, "spread": 20.0, "vel": Vector2(0.2, 0.7),
		"scale": Vector2(0.6, 1.2), "scale_curve": curve([[0, 0.8], [1, 0.2]]),
		"colors": ramp([[0.0, Color(1.0, 0.5, 0.15, 0.0)], [0.2, Color(1.0, 0.45, 0.1, 0.5)], [1.0, Color(0.6, 0.1, 0.0, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})
	emitter(parent, {"tex": tex("spark"), "amount": clampi(int(radius * 4.0), 8, 22), "life": 1.4, "size": Vector2(0.18, 0.18),
		"shape": "disc", "radius": radius * 0.85, "dir": Vector3.UP, "spread": 35.0, "vel": Vector2(1.5, 4.0),
		"gravity": Vector3(0, -1.5, 0), "scale": Vector2(0.5, 1.2), "damping": 0.4,
		"colors": ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [0.6, Color(1.0, 0.5, 0.15, 0.9)], [1.0, Color(1.0, 0.2, 0.05, 0.0)]]),
		"pos": Vector3(0, 0.2, 0)})
	emitter(parent, {"tex": tex("smoke"), "additive": false, "amount": clampi(int(radius * 3.0), 8, 18), "life": 2.6,
		"size": Vector2(1.6, 1.6), "shape": "disc", "radius": radius * 0.7, "dir": Vector3.UP, "spread": 10.0,
		"vel": Vector2(0.6, 1.2), "gravity": Vector3(0, 0.6, 0), "scale": Vector2(0.9, 1.6), "spin": 25.0,
		"scale_curve": curve([[0, 0.5], [1, 1.5]]),
		"colors": ramp([[0.0, Color(0.1, 0.09, 0.09, 0.0)], [0.2, Color(0.12, 0.11, 0.1, 0.4)], [1.0, Color(0.2, 0.19, 0.19, 0.0)]]),
		"pos": Vector3(0, 1.2, 0)})


## Cracked ice, growing crystals, cold mist and drifting sparkles.
static func frost_patch(parent: Node3D, radius: float, life: float) -> void:
	var sheet := ground_quad(parent, tex("frost_floor"), radius * 1.04, Color(0.55, 0.75, 0.95, 0.0), false, 0.035, randf() * TAU)
	sheet.create_tween().tween_property(sheet.material_override, "albedo_color:a", 0.82, 0.45)
	var sheen := ground_quad(parent, tex("frost_floor"), radius, Color(0.5, 0.8, 1.0, 0.16), true, 0.05, randf() * TAU)
	sheen.add_child(Pulse.new(sheen.material_override, 0.16, 0.08, 2.2))
	# Crystals: a ring of tall ones near the rim, shorter ones scattered inside.
	var shard_mat := StandardMaterial3D.new()
	shard_mat.albedo_color = Color(0.42, 0.72, 1.0, 0.62)
	shard_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shard_mat.roughness = 0.08
	shard_mat.metallic = 0.25
	shard_mat.metallic_specular = 1.0
	shard_mat.rim_enabled = true
	shard_mat.rim = 1.0
	shard_mat.rim_tint = 0.4
	shard_mat.emission_enabled = true
	shard_mat.emission = Color(0.25, 0.55, 0.95)
	shard_mat.emission_energy_multiplier = 0.55
	shard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = int(radius * 1000.0) + 17
	var count := clampi(int(radius * 4.0) + 8, 14, 34)
	for i in count:
		var rim_shard := i < count / 2
		var ang := rng.randf() * TAU
		var dist := radius * (rng.randf_range(0.78, 0.97) if rim_shard else sqrt(rng.randf()) * 0.75)
		var h := rng.randf_range(0.9, 2.3) if rim_shard else rng.randf_range(0.4, 1.3)
		h *= clampf(radius / 4.0, 0.7, 1.4)
		var w := h * rng.randf_range(0.14, 0.24)
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = w
		cone.height = h
		cone.radial_segments = rng.randi_range(5, 6)
		cone.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cone
		mi.material_override = shard_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(cos(ang) * dist, 0.0, sin(ang) * dist)
		# Lean outward, a little random, so the ring looks grown rather than placed.
		var lean := Vector3(cos(ang), 0, sin(ang)).cross(Vector3.UP).normalized()
		mi.rotate(lean, deg_to_rad(rng.randf_range(4.0, 22.0)) * (1.0 if rim_shard else rng.randf_range(-1.0, 1.0)))
		mi.rotate_object_local(Vector3.UP, rng.randf() * TAU)
		parent.add_child(mi)
		# They push up out of the ground one after another.
		mi.position.y = -h * 0.5
		mi.scale = Vector3(1, 0.05, 1)
		var tw := mi.create_tween()
		tw.tween_interval(rng.randf() * 0.45)
		tw.set_parallel(true)
		tw.tween_property(mi, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(mi, "position:y", h * 0.5 - 0.02, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	emitter(parent, {"tex": tex("smoke"), "additive": false, "amount": clampi(int(radius * 3.0), 10, 26), "life": 3.0,
		"size": Vector2(2.0, 2.0), "shape": "disc", "radius": radius * 0.9, "dir": Vector3.UP, "spread": 5.0,
		"vel": Vector2(0.05, 0.25), "gravity": Vector3(0.12, 0.05, 0.0), "scale": Vector2(0.8, 1.5), "spin": 12.0,
		"scale_curve": curve([[0, 0.5], [1, 1.2]]),
		"colors": ramp([[0.0, Color(0.7, 0.88, 1.0, 0.0)], [0.25, Color(0.78, 0.92, 1.0, 0.32)], [1.0, Color(0.85, 0.95, 1.0, 0.0)]]),
		"pos": Vector3(0, 0.25, 0)})
	emitter(parent, {"tex": tex("spark"), "amount": clampi(int(radius * 4.0), 10, 28), "life": 2.2, "size": Vector2(0.14, 0.14),
		"shape": "disc", "radius": radius * 0.9, "dir": Vector3.UP, "spread": 60.0, "vel": Vector2(0.1, 0.5),
		"gravity": Vector3(0, 0.1, 0), "scale": Vector2(0.5, 1.4),
		"colors": ramp([[0.0, Color(0.8, 0.95, 1.0, 0.0)], [0.3, Color(0.9, 1.0, 1.0, 1.0)], [1.0, Color(0.6, 0.85, 1.0, 0.0)]]),
		"pos": Vector3(0, 0.4, 0)})
	glow(parent, Color(0.5, 0.78, 1.0), 1.1, radius * 1.4, 1.2, 0.05, life)


## Rolling green mist with rising bubbles, for Shifa's Blight Field.
static func toxic_patch(parent: Node3D, radius: float, life: float) -> void:
	var sheet := ground_quad(parent, tex("fire_floor"), radius * 1.02, Color(0.3, 0.75, 0.12, 0.0), false, 0.04)
	sheet.add_child(Pulse.new(sheet.material_override, 0.5, 0.1, 3.0))
	ground_quad(parent, tex("ring"), radius, Color(0.4, 0.8, 0.2, 0.35), false, 0.06)
	glow(parent, Color(0.5, 1.0, 0.3), 0.9, radius * 1.2, 1.0, 0.05, life)
	if Efk.on():
		var k := radius / Efk.BLIGHT_RADIUS
		Efk.play(parent, Efk.BLIGHT, Vector3(k, lerpf(1.0, k, 0.25), k), life)
		return
	emitter(parent, {"tex": tex("toxic"), "additive": false, "amount": clampi(int(radius * 3.0), 14, 40), "life": 3.2,
		"size": Vector2(2.2, 2.2), "shape": "disc", "radius": radius * 0.9, "dir": Vector3.UP, "spread": 5.0,
		"vel": Vector2(0.1, 0.4), "scale": Vector2(0.8, 1.5), "spin": 15.0, "scale_curve": curve([[0, 0.5], [1, 1.3]]),
		"colors": ramp([[0.0, Color(0.5, 1.0, 0.3, 0.0)], [0.25, Color(0.55, 1.0, 0.3, 0.38)], [1.0, Color(0.4, 0.8, 0.2, 0.0)]]),
		"pos": Vector3(0, 0.4, 0)})
	emitter(parent, {"tex": tex("soft"), "amount": clampi(int(radius * 2.5), 12, 30), "life": 2.0, "size": Vector2(0.2, 0.2),
		"shape": "disc", "radius": radius * 0.9, "dir": Vector3.UP, "spread": 15.0, "vel": Vector2(0.4, 1.1),
		"gravity": Vector3(0, 0.2, 0), "scale": Vector2(0.5, 1.4),
		"colors": ramp([[0.0, Color(0.7, 1.0, 0.4, 0.0)], [0.2, Color(0.8, 1.0, 0.5, 0.9)], [1.0, Color(0.6, 1.0, 0.3, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})


## Billowing edge for a smoke ball: soft puffs that roll over the surface.
static func smoke_billow(parent: Node3D, radius: float, color: Color) -> CPUParticles3D:
	var light := color.lightened(0.3)
	return emitter(parent, {"tex": tex("smoke"), "additive": false, "amount": clampi(int(radius * 6.0), 16, 42), "life": 3.4,
		"size": Vector2(radius * 0.9, radius * 0.9), "shape": "sphere", "radius": radius * 0.92,
		"dir": Vector3.UP, "spread": 180.0, "vel": Vector2(0.05, 0.25), "scale": Vector2(0.8, 1.3), "spin": 18.0,
		"scale_curve": curve([[0, 0.6], [0.3, 1.0], [1, 1.1]]),
		"colors": ramp([[0.0, Color(light, 0.0)], [0.2, Color(light, 0.55)], [0.8, Color(light, 0.5)], [1.0, Color(light, 0.0)]]),
		"pos": Vector3(0, radius * 0.55, 0)})


static func _blast_particles(parent: Node3D, scale: float, hot: Color) -> void:
	emitter(parent, {"tex": tex("flame"), "amount": 26, "life": 0.9, "size": Vector2(1.4, 2.0), "one_shot": true, "burst": 0.95,
		"shape": "sphere", "radius": scale * 0.25, "dir": Vector3.UP, "spread": 70.0, "vel": Vector2(scale * 0.8, scale * 2.2),
		"gravity": Vector3(0, 2.0, 0), "scale": Vector2(0.9, 1.7), "damping": 1.2,
		"scale_curve": curve([[0, 0.5], [0.3, 1.0], [1, 0.4]]),
		"colors": ramp([[0.0, Color(1.0, 1.0, 0.9, 0.0)], [0.08, Color(1.0, 0.95, 0.75, 1.0)], [0.4, Color(hot, 0.85)], [0.8, Color(0.6, 0.12, 0.03, 0.4)], [1.0, Color(0.2, 0.03, 0.0, 0.0)]]),
		"pos": Vector3(0, 0.3, 0)})
	emitter(parent, {"tex": tex("smoke"), "additive": false, "amount": 20, "life": 2.4, "size": Vector2(2.2, 2.2), "one_shot": true,
		"burst": 0.8, "shape": "sphere", "radius": scale * 0.3, "dir": Vector3.UP, "spread": 60.0,
		"vel": Vector2(scale * 0.3, scale * 1.0), "gravity": Vector3(0, 0.8, 0), "scale": Vector2(1.0, 2.0), "spin": 40.0, "damping": 0.8,
		"scale_curve": curve([[0, 0.4], [1, 1.5]]),
		"colors": ramp([[0.0, Color(0.15, 0.13, 0.12, 0.0)], [0.15, Color(0.13, 0.12, 0.11, 0.7)], [1.0, Color(0.25, 0.24, 0.23, 0.0)]]),
		"pos": Vector3(0, 0.5, 0)})
	emitter(parent, {"tex": tex("spark"), "amount": 34, "life": 1.0, "size": Vector2(0.22, 0.22), "one_shot": true, "burst": 1.0,
		"shape": "sphere", "radius": scale * 0.1, "dir": Vector3.UP, "spread": 80.0, "vel": Vector2(scale * 1.2, scale * 3.5),
		"gravity": Vector3(0, -9.0, 0), "scale": Vector2(0.4, 1.3), "damping": 0.5,
		"colors": ramp([[0.0, Color(1.0, 0.95, 0.7, 1.0)], [0.5, Color(hot, 0.9)], [1.0, Color(1.0, 0.3, 0.1, 0.0)]]),
		"pos": Vector3(0, 0.3, 0)})


## Blast: fireball, smoke, sparks, a shock ring and a flash. `scale` is the blast radius in metres.
static func explosion(parent: Node3D, scale: float, hot := Color(1.0, 0.6, 0.2), flash := true) -> void:
	if Efk.on():
		Efk.play(parent, Efk.BLAST, Vector3.ONE * (scale / Efk.BLAST_RADIUS))
	else:
		_blast_particles(parent, scale, hot)
	shock_ring(parent, scale, Color(1.0, 0.85, 0.6, 0.9), 0.5, 0.12)
	shock_ring(parent, scale * 1.35, Color(hot, 0.5), 0.8, 0.1, 0.4)
	if flash:
		var g := glow(parent, Color(1.0, 0.85, 0.6), 9.0, scale * 2.5, 1.0, 0.0, 0.7)
		g.fade_in = 0.03


## A soft white-blue pop for the stun grenade: bright core, expanding ring, sparks.
static func flash_pop(parent: Node3D, scale: float, color := Color(0.9, 0.95, 1.0)) -> void:
	emitter(parent, {"tex": tex("soft"), "amount": 6, "life": 0.35, "size": Vector2(1, 1), "one_shot": true, "burst": 1.0,
		"shape": "point", "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(0.0, 0.2), "scale": Vector2(scale * 1.4, scale * 2.4),
		"scale_curve": curve([[0, 0.3], [1, 1.0]]),
		"colors": ramp([[0.0, Color(color, 1.0)], [1.0, Color(color, 0.0)]]), "pos": Vector3(0, 0.6, 0)})
	emitter(parent, {"tex": tex("spark"), "amount": 28, "life": 0.7, "size": Vector2(0.25, 0.25), "one_shot": true, "burst": 1.0,
		"shape": "point", "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(scale * 1.5, scale * 3.5), "damping": 2.0,
		"scale": Vector2(0.5, 1.5), "colors": ramp([[0.0, Color(color, 1.0)], [1.0, Color(color, 0.0)]]), "pos": Vector3(0, 0.6, 0)})
	shock_ring(parent, scale, Color(color, 0.9), 0.45, 0.12)


## Rising sparkles in a colour: healing, boosts, revives.
static func rise(parent: Node3D, radius: float, color: Color, life := 1.6, amount := 28) -> void:
	emitter(parent, {"tex": tex("spark"), "amount": amount, "life": life, "size": Vector2(0.4, 0.4), "one_shot": true, "burst": 0.3,
		"shape": "disc", "radius": radius * 0.9, "dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.8, 2.6),
		"scale": Vector2(0.6, 1.6), "colors": ramp([[0.0, Color(color, 0.0)], [0.2, Color(color, 1.0)], [1.0, Color(color, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})
	emitter(parent, {"tex": tex("soft"), "amount": int(amount * 0.4), "life": life, "size": Vector2(1.6, 1.6), "one_shot": true,
		"burst": 0.2, "shape": "disc", "radius": radius * 0.8, "dir": Vector3.UP, "spread": 5.0, "vel": Vector2(0.4, 1.2),
		"scale": Vector2(0.6, 1.2), "colors": ramp([[0.0, Color(color, 0.0)], [0.3, Color(color, 0.4)], [1.0, Color(color, 0.0)]]),
		"pos": Vector3(0, 0.2, 0)})


## Gentle brightness wobble for a decal's material, so a flat disc looks alive.
class Pulse extends Node:
	var m: StandardMaterial3D
	var base := 1.0
	var amp := 0.2
	var speed := 5.0
	var _t := randf() * 10.0
	var _age := 0.0

	func _init(material: StandardMaterial3D, b: float, a: float, s: float) -> void:
		m = material
		base = b
		amp = a
		speed = s

	func _process(dt: float) -> void:
		_t += dt
		var c := m.albedo_color
		var fade := clampf(_age / 0.6, 0.0, 1.0)
		_age += dt
		c.a = clampf((base + amp * (sin(_t * speed) * 0.5 + sin(_t * speed * 2.7) * 0.5)) * fade, 0.0, 1.0)
		m.albedo_color = c
