class_name RangeDressing
extends RefCounted
## Turns the training range from a grey box into a facility that matches the match
## maps: textured, panelled surfaces (shaders/facility_surface.gdshader), wall
## pilasters with glowing strips, a steel light gantry over the lanes, painted lane
## floors and a city skyline beyond the walls. Everything here is visual only and
## merged into one mesh per material, so it costs a handful of draw calls.
## Quality 0 (Low) keeps the old flat-grid look.

const FACILITY := preload("res://shaders/facility_surface.gdshader")
const TEX := "res://assets/textures/%s/%s_%s.jpg"
const CYAN := Color(0.22, 0.85, 1.0)

## id: [texture set, tint, panel metres, texture scale, metallic, glow energy, roughness scale, tex keep]
const SURFACES := {
	"floor": ["concrete_floor_painted", Color(0.44, 0.47, 0.52), 2.0, 0.22, 0.0, 0.0, 0.9, 0.5],
	"wall": ["concrete_wall_003", Color(0.74, 0.72, 0.69), 3.0, 0.25, 0.0, 0.0, 1.0, 0.6],
	"dark": ["metal_plate", Color(0.2, 0.24, 0.3), 1.5, 0.5, 0.55, 2.4, 0.8, 0.4],
	"accent": ["metal_plate", Color(0.95, 0.36, 0.26), 1.0, 0.5, 0.2, 0.0, 0.7, 0.2],
	"accent2": ["metal_plate", Color(0.25, 0.78, 0.86), 1.0, 0.5, 0.2, 0.0, 0.7, 0.2],
	"wood": ["wood_planks", Color(0.74, 0.54, 0.36), 9.0, 0.6, 0.0, 0.0, 1.0, 0.9],
	"metal": ["metal_plate", Color(0.56, 0.6, 0.66), 1.0, 0.6, 0.7, 0.0, 0.75, 0.5],
	"concrete": ["concrete_wall_003", Color(0.56, 0.57, 0.6), 2.0, 0.3, 0.0, 0.0, 1.0, 0.6],
	"crate": ["painted_metal_shutter", Color(0.38, 0.46, 0.36), 9.0, 0.6, 0.3, 0.0, 0.9, 0.7],
	"steel": ["metal_plate", Color(0.16, 0.18, 0.22), 9.0, 0.8, 0.8, 0.0, 0.6, 0.3],
	"lane": ["concrete_floor_painted", Color(0.3, 0.33, 0.38), 9.0, 0.3, 0.0, 0.0, 0.8, 0.5],
}

static var _cache: Dictionary = {}


## The textured material for a range surface id, or null on Low (keep the flat look).
static func material(id: String) -> Material:
	if Settings.quality < 1 or not SURFACES.has(id):
		return null
	if _cache.has(id):
		return _cache[id]
	var s: Array = SURFACES[id]
	var m := ShaderMaterial.new()
	m.shader = FACILITY
	m.set_shader_parameter("albedo_tex", load(TEX % [s[0], s[0], "diff"]))
	m.set_shader_parameter("normal_tex", load(TEX % [s[0], s[0], "nor_gl"]))
	m.set_shader_parameter("arm_tex", load(TEX % [s[0], s[0], "arm"]))
	m.set_shader_parameter("base_color", s[1])
	m.set_shader_parameter("panel_size", s[2])
	m.set_shader_parameter("tex_scale", s[3])
	m.set_shader_parameter("metallic_value", s[4])
	m.set_shader_parameter("glow_energy", s[5])
	m.set_shader_parameter("rough_scale", s[6])
	m.set_shader_parameter("tex_keep", s[7])
	m.set_shader_parameter("glow_color", CYAN)
	_cache[id] = m
	return m


var _st: Dictionary = {}      # material id -> SurfaceTool
var _mats: Dictionary = {}    # material id -> Material
var root: Node3D


func _init(parent: Node3D, mats: Dictionary) -> void:
	root = Node3D.new()
	root.name = "RangeDressing"
	parent.add_child(root)
	_mats = mats


## A visual-only box merged into its material's mesh.
func box(key: String, c: Vector3, s: Vector3, rot_y := 0.0, col := Color.WHITE) -> void:
	if not _st.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[key] = st
	var st: SurfaceTool = _st[key]
	var b := Basis(Vector3.UP, deg_to_rad(rot_y))
	var h := s * 0.5
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = sgn
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = h[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = h[(axis + 2) % 3]
			var o := n * h[axis]
			var p := [o - u - v, o + u - v, o + u + v, o - u + v]
			var order := [0, 1, 2, 0, 2, 3] if sgn > 0 else [0, 2, 1, 0, 3, 2]
			for i in order:
				st.set_color(col)
				st.set_normal(b * n)
				st.add_vertex(c + b * p[i])


func commit() -> int:
	var n := 0
	for key in _st:
		var st: SurfaceTool = _st[key]
		var mi := MeshInstance3D.new()
		mi.name = "Dress_" + key
		mi.mesh = st.commit()
		mi.material_override = _mats[key]
		if key.begins_with("glow") or key in ["lamp", "tower"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		n += 1
	return n


## Builds the whole facility look. Returns stats for tests.
static func build(map: Node3D, mats: Dictionary) -> Dictionary:
	var all := mats.duplicate()
	all["steel"] = material("steel") if Settings.quality >= 1 else mats["dark"]
	all["lane"] = material("lane") if Settings.quality >= 1 else mats["dark"]
	var tower := ShaderMaterial.new()
	tower.shader = preload("res://shaders/city_tower.gdshader")
	all["tower"] = tower
	all["glow"] = WorldStyle.emissive(CYAN, 3.2)
	all["glow_warm"] = WorldStyle.emissive(Color(1.0, 0.72, 0.4), 2.6)
	all["lamp"] = WorldStyle.emissive(Color(0.95, 0.97, 1.0), 3.6)
	var d := RangeDressing.new(map, all)
	d._walls()
	d._gantry()
	d._floor_paint()
	if Settings.quality >= 1:
		d._skyline()
	var meshes := d.commit()
	if Settings.quality >= 2:
		var probe := ReflectionProbe.new()
		probe.name = "RangeProbe"
		probe.size = Vector3(90, 14, 90)
		probe.position = Vector3(0, 6, -20)
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.box_projection = true
		probe.ambient_mode = ReflectionProbe.AMBIENT_DISABLED
		d.root.add_child(probe)
	return {"dress_meshes": meshes}


# --- Pieces -----------------------------------------------------------------------------

## Outer walls: a steel skirting, a cap, and pilasters with glowing strips every 7.5 m.
func _walls() -> void:
	# [inner face centre, along axis, normal into the range, length]
	var walls := [
		[Vector3(0, 0, 24.5), Vector3.RIGHT, Vector3.BACK * -1.0, 90.0],
		[Vector3(0, 0, -64.5), Vector3.RIGHT, Vector3.BACK, 90.0],
		[Vector3(44.5, 0, -20), Vector3.BACK, Vector3.LEFT, 90.0],
		[Vector3(-44.5, 0, -20), Vector3.BACK, Vector3.RIGHT, 90.0],
	]
	for w in walls:
		var c: Vector3 = w[0]
		var along: Vector3 = w[1]
		var n: Vector3 = w[2]
		var length: float = w[3]
		var rot := 0.0 if absf(along.x) > 0.5 else 90.0
		box("steel", c + n * 0.06 + Vector3.UP * 0.32, Vector3(length, 0.64, 0.12), rot)      # skirting
		box("glow", c + n * 0.13 + Vector3.UP * 0.66, Vector3(length, 0.035, 0.02), rot)      # its light line
		box("steel", c + n * 0.1 + Vector3.UP * 5.85, Vector3(length, 0.3, 0.2), rot)        # cap
		var k := -length * 0.5 + 3.75
		while k < length * 0.5:
			var p := c + along * k
			box("steel", p + n * 0.16 + Vector3.UP * 3.0, Vector3(0.7, 6.0, 0.32), rot)
			box("glow", p + n * 0.33 + Vector3.UP * 3.05, Vector3(0.07, 4.6, 0.02), rot)
			k += 7.5


## Steel trusses across the lanes at 6.4 m with light bars underneath (out of reach:
## your feet stop at 4 m).
func _gantry() -> void:
	for z in [2.0, -14.0, -30.0, -46.0]:
		box("steel", Vector3(-4, 6.55, z), Vector3(42, 0.22, 0.32))
		box("steel", Vector3(-4, 6.95, z), Vector3(42, 0.16, 0.24))
		var x := -24.0
		while x <= 16.0:
			box("steel", Vector3(x, 6.75, z), Vector3(0.12, 0.4, 0.12))      # web posts
			x += 2.0
		for lx in [-14.0, -6.0, 2.0, 10.0]:
			box("steel", Vector3(lx, 6.36, z), Vector3(2.4, 0.14, 0.42))
			box("lamp", Vector3(lx, 6.28, z), Vector3(2.2, 0.03, 0.3))
	# The trusses hang off two rails along the lane walls.
	for x in [-25.0, 17.0]:
		box("steel", Vector3(x, 6.75, -22), Vector3(0.3, 0.6, 52))


## Painted lanes between the dividers, cyan lane edges, the spawn pad border.
func _floor_paint() -> void:
	box("lane", Vector3(-4, 0.004, -21), Vector3(17.6, 0.008, 46))
	for x in [-12.75, 4.75]:
		box("glow", Vector3(x, 0.012, -21), Vector3(0.05, 0.01, 46))
	for e in [[Vector3(0, 0.13, 1.0), Vector3(8.2, 0.02, 0.1)], [Vector3(0, 0.13, 7.0), Vector3(8.2, 0.02, 0.1)],
			[Vector3(-4.05, 0.13, 4), Vector3(0.1, 0.02, 6.1)], [Vector3(4.05, 0.13, 4), Vector3(0.1, 0.02, 6.1)]]:
		box("glow_warm", e[0], e[1])
	# Duel arena: floor ring line and a dark pad
	box("lane", Vector3(28, 0.004, -20), Vector3(24.6, 0.008, 30.6))
	box("glow", Vector3(28, 0.012, -20), Vector3(8.0, 0.01, 0.06))


const TOWER_TINTS := [Color(0.62, 0.5, 0.42), Color(0.46, 0.5, 0.58), Color(0.7, 0.64, 0.56), Color(0.4, 0.36, 0.4), Color(0.56, 0.42, 0.36)]


## A city beyond the walls, in two rows: a near one with stepped tops and rooftop clutter, and a taller, hazier
## one behind it. The facades come from shaders/city_tower.gdshader; everything is one mesh.
func _skyline() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731
	for row in 2:
		var far := row == 1
		var off := 34.0 if far else 0.0
		var sides := [      # [centre, along, outwards]
			[Vector3(0, 0, -82 - off), Vector3.RIGHT, Vector3.FORWARD],
			[Vector3(0, 0, 42 + off), Vector3.RIGHT, Vector3.BACK],
			[Vector3(62 + off, 0, -20), Vector3.BACK, Vector3.RIGHT],
			[Vector3(-62 - off, 0, -20), Vector3.BACK, Vector3.LEFT],
		]
		for s in sides:
			var k := -60.0 - off
			while k < 60.0 + off:
				var w := rng.randf_range(8.0, 15.0) * (1.3 if far else 1.0)
				var h := rng.randf_range(26.0, 52.0) if far else rng.randf_range(11.0, 27.0)
				_tower(rng, s[0] + s[1] * (k + w * 0.5) + s[2] * rng.randf_range(0.0, 9.0), s[1], w, h, far)
				k += w + rng.randf_range(0.5, 4.0)


func _tower(rng: RandomNumberGenerator, p: Vector3, along: Vector3, w: float, h: float, far: bool) -> void:
	var col: Color = TOWER_TINTS[rng.randi() % TOWER_TINTS.size()]
	col = col.lightened(rng.randf_range(0.0, 0.12))
	col.a = 0.5 if far else 0.14
	var dep := rng.randf_range(8.0, 13.0)
	var dims := func(a: float, y: float, d: float) -> Vector3:
		return Vector3(a, y, d) if absf(along.x) > 0.5 else Vector3(d, y, a)
	# Body, then one or two narrower steps.
	var y := h * rng.randf_range(0.55, 0.8) if rng.randf() < 0.7 else h
	box("tower", p + Vector3.UP * y * 0.5, dims.call(w, y, dep), 0.0, col)
	box("tower", p + Vector3.UP * (y + 0.2), dims.call(w + 0.5, 0.4, dep + 0.5), 0.0, col.darkened(0.25))
	var tw := w
	while y < h - 0.5:
		var step := minf(h - y, maxf(3.0, h * 0.2))
		tw *= 0.72
		dep *= 0.76
		box("tower", p + Vector3.UP * (y + step * 0.5), dims.call(tw, step, dep), 0.0, col)
		y += step
	if far:
		return
	# Rooftop: plant room, water tank, antenna with a warning light.
	var side := along * tw * 0.25
	box("tower", p + side + Vector3.UP * (y + 0.8), dims.call(tw * 0.3, 1.6, dep * 0.4), 0.0, col.darkened(0.35))
	if rng.randf() < 0.45:
		box("steel", p - side + Vector3.UP * (y + 2.3), Vector3(1.8, 1.8, 1.8))
		for lx in [-0.7, 0.7]:
			for lz in [-0.7, 0.7]:
				box("steel", p - side + Vector3(lx, y + 0.7, lz), Vector3(0.14, 1.4, 0.14))
	if rng.randf() < 0.35:
		box("steel", p + Vector3.UP * (y + 2.5), Vector3(0.2, 5.0, 0.2))
		box("glow_warm", p + Vector3.UP * (y + 5.1), Vector3(0.35, 0.3, 0.35))
