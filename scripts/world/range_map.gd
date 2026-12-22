class_name RangeMap
extends Node3D
## Builds the practice-range map in code: shooting lanes with distance markers,
## strafing targets, a penetration-test wall section, a duel arena with cover,
## and an elevated platform. Original layout.

const SURFACE_SHADER := preload("res://shaders/proto_surface.gdshader")
## Height barrier: your feet can't rise above this (chained Highglides used to leave the map).
## Eyes stay under the 6 m outer walls, and there is still room to jump on the 3.1 m platform.
const HEIGHT_LIMIT := 4.0
const LEDGES := [[-12.0, -2.0], [12.0, -10.0], [-30.0, -28.0], [30.0, -40.0]]
const LEDGE_SIZE := Vector3(3.0, 2.8, 3.0)
const SURFACE_OF := {"wood": "wood", "crate": "wood", "metal": "metal", "dark": "metal"}

var player_spawn := Transform3D(Basis(), Vector3(0, 0.05, 4))
var lane_bots: Array[TrainingBot] = []
var strafe_bots: Array[TrainingBot] = []
var duel_bot: TrainingBot
var sun: DirectionalLight3D

var _mats: Dictionary = {}
var dressing_stats: Dictionary = {}
var _crates: Array = []            # [centre, size] of every wooden crate box, for FoundryCover.build_range


func build() -> void:
	FoundryCover.clear_solids()
	_environment()
	_materials()

	# Ground and outer walls
	_box(Vector3(0, -0.5, -20), Vector3(90, 1, 90), "floor")
	for w in [
		[Vector3(0, 3, 25), Vector3(90, 6, 1)], [Vector3(0, 3, -65), Vector3(90, 6, 1)],
		[Vector3(45, 3, -20), Vector3(1, 6, 90)], [Vector3(-45, 3, -20), Vector3(1, 6, 90)],
	]:
		_box(w[0], w[1], "wall")

	_spawn_area()
	# Ledges to practise Foresight and Zap Rift on: you can only get up there by teleporting.
	for pr in LEDGES:
		var ledge := Perch.make(self, Vector2(pr[0], pr[1]), LEDGE_SIZE)
		FoundryCover.add_solid(Vector3(pr[0], LEDGE_SIZE.y * 0.5, pr[1]), LEDGE_SIZE, "metal")
		if Settings.quality >= 1:
			(ledge.get_node("PerchBody") as MeshInstance3D).scale = Vector3(0.96, 1.0, 0.96)
	_spray_wall()
	_lanes()
	_penetration_section()
	_duel_arena()
	_platform()
	_decor()
	dressing_stats = RangeDressing.build(self, _mats)
	if Settings.quality >= 1:
		FoundryCover.build_range(self, _crates, LEDGES, LEDGE_SIZE)


# --- Environment ------------------------------------------------------------------

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	# Late-afternoon sky, same family as the match maps: deep top, warm haze at the horizon.
	sky_mat.sky_top_color = Color(0.13, 0.33, 0.72)
	sky_mat.sky_horizon_color = Color(0.93, 0.84, 0.76)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.82, 0.74, 0.7)
	sky_mat.ground_bottom_color = Color(0.22, 0.22, 0.26)
	sky_mat.sun_angle_max = 20.0
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = Color(0.6, 0.66, 0.82)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	env.glow_enabled = Settings.quality >= 1
	env.glow_intensity = 0.5
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.82, 0.78)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.12
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.16
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52, -38, 0)
	sun.light_energy = 1.7
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.2
	add_child(sun)


func _mat(color: Color, tile := 1.0, line := 0.18, rough := 0.8, metal := 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SURFACE_SHADER
	m.set_shader_parameter("base_color", color)
	m.set_shader_parameter("tile_size", tile)
	m.set_shader_parameter("line_strength", line)
	m.set_shader_parameter("roughness_value", rough)
	m.set_shader_parameter("metallic_value", metal)
	return m


func _materials() -> void:
	_mats["floor"] = _mat(Color(0.42, 0.44, 0.47), 1.0, 0.25)
	_mats["wall"] = _mat(Color(0.74, 0.72, 0.68), 2.0, 0.14)
	_mats["dark"] = _mat(Color(0.2, 0.22, 0.26), 1.0, 0.15, 0.6)
	_mats["accent"] = _mat(Color(0.95, 0.38, 0.28), 1.0, 0.05, 0.55)
	_mats["accent2"] = _mat(Color(0.25, 0.75, 0.8), 1.0, 0.05, 0.55)
	_mats["wood"] = _mat(Color(0.66, 0.48, 0.3), 0.5, 0.25, 0.85)
	_mats["metal"] = _mat(Color(0.5, 0.55, 0.6), 0.5, 0.2, 0.35, 0.6)
	_mats["concrete"] = _mat(Color(0.52, 0.53, 0.56), 1.0, 0.12, 0.95)
	_mats["crate"] = _mat(Color(0.36, 0.42, 0.33), 0.6, 0.3, 0.8)
	var emis := StandardMaterial3D.new()
	emis.albedo_color = Color(1.0, 0.9, 0.75)
	emis.emission_enabled = true
	emis.emission = Color(1.0, 0.85, 0.6)
	emis.emission_energy_multiplier = 2.5
	_mats["light"] = emis
	# Medium/High: real texture sets, panel seams, glowing strips (see RangeDressing).
	for k in _mats.keys():
		var tm := RangeDressing.material(k)
		if tm != null:
			_mats[k] = tm


func _box(pos: Vector3, size: Vector3, mat_key: String, penetrable := false, rot_y := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = pos
	body.rotation.y = deg_to_rad(rot_y)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mats[mat_key]
	if SURFACE_OF.has(mat_key):
		FoundryCover.add_solid(pos, size, SURFACE_OF[mat_key])
	if mat_key == "crate":
		_crates.append([pos, size])
	if mat_key == "crate" and Settings.quality >= 1:
		mi.free()                      # FoundryCover builds the crates (merged, one mesh per material)
	else:
		body.add_child(mi)
	if penetrable:
		body.set_meta("penetrable", true)
	add_child(body)
	return body


func _ramp(pos: Vector3, size: Vector3, angle_deg: float, mat_key: String) -> void:
	var body := _box(pos, size, mat_key)
	body.rotation.x = deg_to_rad(angle_deg)


func _label(text: String, pos: Vector3, size := 64, color := Color.WHITE, flat := true) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 8
	l.modulate = color
	l.position = pos
	if flat:
		l.rotation_degrees.x = -90
	l.pixel_size = 0.01
	add_child(l)
	return l


func _bot(pos: Vector3, mode: TrainingBot.Mode, bot_name: String) -> TrainingBot:
	var b := TrainingBot.new()
	b.mode = mode
	b.bot_name = bot_name
	b.position = pos
	add_child(b)
	return b


# --- Areas --------------------------------------------------------------------------

func _spawn_area() -> void:
	_box(Vector3(0, 0.06, 4), Vector3(8, 0.12, 6), "dark")
	_label("IRONX  •  PRACTICE RANGE", Vector3(0, 4.2, 20.5), 120, Color(1, 1, 1), false).rotation_degrees.y = 180
	# Weapon bench (visual)
	_box(Vector3(-3.4, 0.5, 6.2), Vector3(1.2, 1.0, 2.4), "metal")
	_box(Vector3(3.4, 0.5, 6.2), Vector3(1.2, 1.0, 2.4), "metal")


func _spray_wall() -> void:
	# Plain wall 10 m from spawn: hold FIRE and the bullet holes show each gun's spray pattern.
	var z := -6.0
	_box(Vector3(10.0, 1.75, z), Vector3(4.5, 3.5, 0.3), "wall")
	_box(Vector3(10.0, 1.6, z + 0.16), Vector3(0.08, 0.08, 0.02), "accent")
	_label("SPRAY WALL  10 m", Vector3(10.0, 3.8, z + 0.2), 56, Color(1, 0.85, 0.4), false)
	_label("aim at the red dot, hold fire", Vector3(10.0, 0.03, z + 2.0), 40, Color(1, 1, 1, 0.8))


func _lanes() -> void:
	# Lane floor stripes and dividers, targets at 10/20/30/50 m.
	var distances := [10, 20, 30, 50]
	for i in distances.size():
		var d: int = distances[i]
		var z := 4.0 - d
		_box(Vector3(-4, 0.015, z), Vector3(17.5, 0.03, 0.15), "accent2")
		_label("%d m" % d, Vector3(-12.5, 0.03, z + 0.6), 90, Color(1, 1, 1, 0.9))
		for x in [-10.0, -6.0, -2.0, 2.0]:
			var b := _bot(Vector3(x, 0.0, z - 0.8), TrainingBot.Mode.STATIONARY, "Bot %dm" % d)
			lane_bots.append(b)
	# Strafing targets
	for z in [-11.0, -21.0]:
		var sb := _bot(Vector3(-4, 0.0, z), TrainingBot.Mode.STRAFE, "Strafer")
		sb.strafe_width = 5.0
		strafe_bots.append(sb)
	# Lane dividers (low walls you can crouch behind)
	for x in [-13.0, 5.0]:
		_box(Vector3(x, 0.55, -21), Vector3(0.4, 1.1, 46), "concrete")
	# Back stop
	_box(Vector3(-4, 2.5, -52), Vector3(20, 5, 1.0), "dark")
	_box(Vector3(-4, 5.05, -51.4), Vector3(20.4, 0.12, 0.25), "accent2")


func _penetration_section() -> void:
	# Left side: three wall types with targets behind them.
	var base_x := -28.0
	_label("WALL PENETRATION TEST", Vector3(base_x, 3.6, -9.2), 72, Color(1, 0.8, 0.5), false)
	var walls := [
		["WOOD 0.2 m (all guns)", 0.2, "wood", true],
		["METAL 0.45 m (medium+high)", 0.45, "metal", true],
		["CONCRETE 1 m (blocks all)", 1.0, "concrete", false],
	]
	for i in walls.size():
		var x := base_x - 8.0 + i * 8.0
		var spec: Array = walls[i]
		_box(Vector3(x, 1.4, -14), Vector3(6, 2.8, spec[1]), spec[2], spec[3])
		_label(spec[0], Vector3(x, 0.03, -11.5), 46, Color.WHITE)
		var b := _bot(Vector3(x, 0.0, -17.5), TrainingBot.Mode.STATIONARY, "Wall Bot")
		lane_bots.append(b)
	_box(Vector3(base_x, 2.5, -22), Vector3(26, 5, 1), "wall")


func _duel_arena() -> void:
	var cx := 28.0
	var cz := -20.0
	# Arena walls with an entrance on the spawn side
	_box(Vector3(cx, 2.0, cz - 16), Vector3(26, 4, 1), "wall")
	_box(Vector3(cx + 13, 2.0, cz), Vector3(1, 4, 32), "wall")
	_box(Vector3(cx - 13, 2.0, cz - 6), Vector3(1, 4, 20), "wall")
	_box(Vector3(cx + 4.5, 2.0, cz + 16), Vector3(17, 4, 1), "wall")
	_label("DUEL ARENA", Vector3(cx - 4, 4.6, cz + 16.6), 96, Color(1, 0.4, 0.35), false).rotation_degrees.y = 180
	# Cover
	_box(Vector3(cx - 4, 0.6, cz + 6), Vector3(2.4, 1.2, 1.2), "crate")
	_box(Vector3(cx + 5, 1.0, cz + 4), Vector3(1.6, 2.0, 1.6), "crate")
	_box(Vector3(cx, 0.6, cz - 2), Vector3(3.5, 1.2, 1.0), "concrete")
	_box(Vector3(cx - 7, 1.4, cz - 6), Vector3(1.0, 2.8, 3.0), "dark")
	_box(Vector3(cx + 7, 0.6, cz - 9), Vector3(2.0, 1.2, 2.0), "crate")
	_box(Vector3(cx + 7, 1.6, cz - 9), Vector3(1.2, 0.8, 1.2), "crate")
	duel_bot = _bot(Vector3(cx + 2, 0.0, cz - 12), TrainingBot.Mode.STRAFE, "Duel Bot")
	duel_bot.shoots_back = true
	duel_bot.strafe_width = 3.0
	duel_bot.strafe_speed = 3.2
	duel_bot.armor_kind = "light"


func _platform() -> void:
	# Elevated platform with stairs and a ramp, back-left of spawn.
	var px := -24.0
	var pz := 10.0
	_box(Vector3(px, 1.5, pz), Vector3(10, 3, 8), "concrete")
	_box(Vector3(px, 3.05, pz), Vector3(10, 0.1, 8), "dark")
	for i in 6:
		_box(Vector3(px + 7.5, 0.25 + i * 0.5, pz - 3 + i * 1.0), Vector3(3, 0.5 + i * 1.0, 1.0), "wall")
	_ramp(Vector3(px - 1.0, 1.4, pz - 7.4), Vector3(4, 0.3, 7.5), 22.0, "metal")
	# Jump boxes
	_box(Vector3(-14, 0.5, 12), Vector3(1.2, 1.0, 1.2), "crate")
	_box(Vector3(-11.5, 0.9, 12), Vector3(1.2, 1.8, 1.2), "crate")
	_box(Vector3(-9, 1.3, 12), Vector3(1.2, 2.6, 1.2), "crate")


func _decor() -> void:
	# Light posts along the walkway (emissive, no real lights: cheap on phones).
	for z in [0.0, -14.0, -28.0, -42.0]:
		for x in [-15.0, 7.0]:
			_box(Vector3(x, 1.6, z), Vector3(0.18, 3.2, 0.18), "dark")
			var lamp := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.5, 0.12, 0.3)
			lamp.mesh = bm
			lamp.material_override = _mats["light"]
			lamp.position = Vector3(x, 3.2, z)
			add_child(lamp)
	# Accent stripes on outer walls
	_box(Vector3(0, 0.5, 24.45), Vector3(90, 0.25, 0.1), "accent")
	_box(Vector3(44.45, 0.5, -20), Vector3(0.1, 0.25, 90), "accent")
	_box(Vector3(-44.45, 0.5, -20), Vector3(0.1, 0.25, 90), "accent")
	# Stacked crates scattered
	for c in [Vector3(12, 0.6, 8), Vector3(13.3, 0.6, 8), Vector3(12.6, 1.8, 8), Vector3(-38, 0.6, -40), Vector3(36, 0.6, 14)]:
		_box(c, Vector3(1.2, 1.2, 1.2), "crate")
