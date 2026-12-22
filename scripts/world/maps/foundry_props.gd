class_name FoundryProps
extends RefCounted
## Landmarks and set dressing for Foundry. Everything here is visual only (no collision),
## except the tiger statue, whose collision lives in FoundryMap.COVER like any other cover.
## Boxes are merged per texture; glowing parts are merged per colour, so the whole set adds
## only a handful of draw calls.
##   A site  - furnace hall: furnace with glowing mouth, chimneys, molten channel, gantry + crucible
##   B site  - loading dock: rolling shutter, roof trusses, containers stacked beyond the wall
##   Mid     - library: tiger statue on a marble plinth, floor medallion, chandelier, desk lamps
##   Halls / spawns - wall lamps, floodlights, control-room screens

const SKY := "res://assets/sky/sky_foundry.jpg"
const TIGER := "res://assets/props/tiger_statue.res"
const SKYLINE := "res://assets/sky/skyline_foundry.png"
const SKYLINE_RADIUS := 170.0
const SKYLINE_HEIGHT := 100.0
const GLOW := {
	"orange": [Color(1.0, 0.45, 0.12), 5.0], "warm": [Color(1.0, 0.78, 0.5), 3.0],
	"blue": [Color(0.25, 0.6, 1.0), 1.1], "red": [Color(1.0, 0.2, 0.15), 3.0], "hazard": [Color(1.0, 0.75, 0.1), 0.6],
}


## The furnace hall / loading dock / library props were built for the old industrial look; this maps their
## materials onto the sunny-town set (stone oven, timber beams, terracotta).
const RESKIN := {
	"rusty_metal_02": "stone_blocks", "rusty_metal_sheet": "dark_wood", "green_metal_rust": "stone_blocks",
	"metal_grate_rusty": "dark_wood", "metal_plate": "stone_blocks", "painted_metal_shutter": "wood_planks",
	"corrugated_iron": "stucco_cream", "red_brick_03": "stucco_terracotta", "concrete_wall_003": "stucco_cream",
}


static func _skin(tex: String) -> String:
	if FoundryMap.MAP_ID != "foundry":   # (Monsoon keeps its brick and metal)
		return tex
	if tex.begins_with("far_"):
		return "far_" + str(RESKIN.get(tex.substr(4), tex.substr(4)))
	return str(RESKIN.get(tex, tex))


static func _box(batches: Dictionary, tex: String, center: Vector3, size: Vector3) -> void:
	tex = _skin(tex)
	FoundryDressing.uv_box(FoundryDressing._batch(batches, tex), center, size, FoundryDressing.TILE.get(tex.trim_prefix("far_"), 2.0) * (3.0 if tex.begins_with("far_") else 1.0))


static func _glow(batches: Dictionary, col: String, center: Vector3, size: Vector3) -> void:
	FoundryDressing.uv_box(FoundryDressing._batch(batches, "glow_" + col), center, size, 1.0)


static func _cyl(root: Node3D, tex: String, pos: Vector3, r: float, h: float, sides := 12) -> MeshInstance3D:
	tex = _skin(tex)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.material_override = FoundryDressing.material(tex)
	root.add_child(mi)
	return mi


## Wall lamp: a wrought-iron lantern (a plain glowing plate on Low).
static func _wall_lamp(b: Dictionary, at: Vector3, plate: Vector3) -> void:
	if FoundryKit.on():
		var n := Vector3(-signf(at.x), 0, 0)
		# Which way the wall faces: the side that is open floor.
		if not FoundryMap.is_walkable_point(at.x + n.x * 0.5, at.z):
			n = -n
		FoundryKit.lantern(Vector3(roundf(at.x), at.y, at.z), n)
	else:
		_glow(b, "warm", at, plate)


static func _light(root: Node3D, pos: Vector3, col: Color, energy: float, rng: float) -> void:
	if Settings.quality < 1:
		return
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.4
	l.shadow_enabled = false
	root.add_child(l)


static func build(map: FoundryMap, root: Node3D) -> void:
	var b := {}
	var props := Node3D.new()
	props.name = "Props"
	root.add_child(props)
	if FoundryMap.LAYOUT.props == "monsoon":
		_monsoon(b, props)
	else:
		_furnace_hall(b, props)
		_loading_dock(b, props)
		_library(b, props)
		_halls_and_spawns(b, props)
	_surroundings(b, props)
	for key in b:
		var batch: FoundryDressing.Batch = b[key]
		if batch.count == 0:
			continue
		batch.st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = "props__" + str(key)
		mi.mesh = batch.st.commit()
		var k := str(key)
		if k.begins_with("glow_"):
			var g: Array = GLOW[k.substr(5)]
			mi.material_override = WorldStyle.emissive(g[0], g[1])
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif k.begins_with("far_"):
			var fm := FoundryDressing.material(k.substr(4)).duplicate() as BaseMaterial3D
			fm.albedo_color = Color(0.86, 0.82, 0.92)
			mi.material_override = fm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			mi.material_override = FoundryDressing.material(k)
		props.add_child(mi)


# ------------------------------------------------------------------ A: furnace hall
static func _furnace_hall(b: Dictionary, root: Node3D) -> void:
	# Furnace set into the north wall of A (wall face z = -28), x -40..-32.
	_box(b, "rusty_metal_02", Vector3(-36, 2.6, -28.1), Vector3(8.0, 5.2, 0.4))
	_box(b, "red_brick_03", Vector3(-36, 5.6, -29.0), Vector3(9.0, 1.2, 2.4))         # hood above the wall line
	_glow(b, "orange", Vector3(-36, 1.4, -27.88), Vector3(3.2, 1.8, 0.05))            # furnace mouth
	for i in 7:                                                                       # grill bars over the mouth
		_box(b, "rusty_metal_02", Vector3(-37.4 + i * 0.47, 1.4, -27.84), Vector3(0.08, 1.9, 0.06))
	# Chimneys behind the wall: the landmark you see from across the map.
	for x in [-38.5, -33.5]:
		_cyl(root, "red_brick_03", Vector3(x, 10.0, -31.5), 1.1, 14.0)
		_glow(b, "orange", Vector3(x, 17.05, -31.5), Vector3(1.4, 0.1, 1.4))
	# Molten channel along the back of the site (between wall and plant zone), with steel lips.
	_glow(b, "orange", Vector3(-35.5, 0.015, -27.45), Vector3(9.0, 0.03, 0.5))
	_box(b, "metal_plate", Vector3(-35.5, 0.03, -27.12), Vector3(9.0, 0.06, 0.16))
	_box(b, "metal_plate", Vector3(-35.5, 0.03, -27.85), Vector3(9.0, 0.06, 0.16))
	# Gantry beam across the hall with a hanging crucible (high above head height).
	_box(b, "rusty_metal_02", Vector3(-32, 7.2, -19), Vector3(21.0, 0.6, 0.5))
	for x in [-42.3, -21.7]:
		_box(b, "rusty_metal_02", Vector3(x, 6.0, -19), Vector3(0.5, 2.4, 0.5))
	for dx in [-0.35, 0.35]:
		_box(b, "metal_grate_rusty", Vector3(-30 + dx, 6.4, -19), Vector3(0.05, 1.6, 0.05))
	_cyl(root, "rusty_metal_02", Vector3(-30, 5.15, -19), 0.75, 1.1, 14)
	_glow(b, "orange", Vector3(-30, 5.72, -19), Vector3(1.0, 0.04, 1.0))
	# Pipes running along the west wall.
	for y in [3.6, 4.3]:
		_box(b, "rusty_metal_sheet", Vector3(-41.9, y, -17), Vector3(0.22, 0.22, 21.5))
	_light(root, Vector3(-36, 2.0, -26.5), Color(1.0, 0.5, 0.2), 3.0, 11.0)
	_light(root, Vector3(-30, 4.5, -19), Color(1.0, 0.55, 0.25), 1.5, 8.0)
	if Settings.quality >= 1:
		root.add_child(_sparks(Vector3(-36, 1.2, -27.6)))


static func _sparks(pos: Vector3) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
	p.position = pos
	p.amount = 24 if Settings.quality >= 2 else 12
	p.lifetime = 1.4
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3(0, 1, 1)
	pm.spread = 35.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 3.5
	pm.gravity = Vector3(0, -4.0, 0)
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1.4, 0.6, 0.05)
	pm.scale_min = 0.6
	pm.scale_max = 1.2
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.05)
	var m := WorldStyle.emissive(Color(1.0, 0.6, 0.2), 6.0)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = m
	p.draw_pass_1 = q
	p.visibility_aabb = AABB(Vector3(-3, -2, -1), Vector3(6, 5, 5))
	return p


# ------------------------------------------------------------------ B: loading dock
static func _loading_dock(b: Dictionary, root: Node3D) -> void:
	# Big rolling shutter in the north wall (z = -28), x 32..40, with a steel frame.
	_box(b, "painted_metal_shutter", Vector3(36, 2.3, -28.05), Vector3(7.0, 4.6, 0.1))
	_box(b, "green_metal_rust", Vector3(36, 4.75, -28.1), Vector3(7.8, 0.5, 0.3))
	for x in [32.35, 39.65]:
		_box(b, "green_metal_rust", Vector3(x, 2.4, -28.1), Vector3(0.4, 4.8, 0.3))
	_glow(b, "hazard", Vector3(36, 0.03, -27.3), Vector3(7.0, 0.02, 0.35))
	# Roof trusses over the dock, with hanging lamps.
	for z in [-24.0, -18.0, -12.0]:
		_box(b, "green_metal_rust", Vector3(32, 7.0, z), Vector3(21.0, 0.45, 0.35))
		_box(b, "metal_grate_rusty", Vector3(32, 6.55, z), Vector3(20.0, 0.12, 0.12))
		for x in [27.0, 37.0]:
			_box(b, "metal_grate_rusty", Vector3(x, 6.3, z), Vector3(0.04, 1.0, 0.04))
			_glow(b, "warm", Vector3(x, 5.75, z), Vector3(0.6, 0.12, 0.6))
	for x in [21.7, 42.3]:
		for z in [-24.0, -12.0]:
			_box(b, "green_metal_rust", Vector3(x, 6.0, z), Vector3(0.4, 2.2, 0.4))
	# Containers stacked beyond the east wall (on the wall tops), seen over the wall.
	var cols := ["green_metal_rust", "corrugated_iron", "green_metal_rust"]
	for i in 3:
		_box(b, cols[i], Vector3(46.5, 5.0 + 1.3 + i * 2.6, -20.0 + (i % 2) * 1.5), Vector3(2.5, 2.6, 6.0))
	_box(b, "corrugated_iron", Vector3(46.5, 6.3, -12.0), Vector3(2.5, 2.6, 6.0))
	_light(root, Vector3(32, 5.2, -18), Color(0.75, 0.85, 1.0), 1.8, 14.0)


## The statue's pedestal: moulded courses of dark green marble with sunk panels and bronze name plates.
static func _plinth() -> MeshInstance3D:
	var stone := FoundryDressing.Batch.new()
	for c in [[0.0, 0.16, 3.2], [0.16, 0.1, 3.06], [0.26, 0.05, 2.94], [0.31, 0.8, 2.72], [1.11, 0.05, 2.86], [1.16, 0.07, 2.98], [1.23, 0.17, 3.1]]:
		FoundryDressing.uv_box(stone, Vector3(0, c[0] + c[1] * 0.5, 0), Vector3(c[2], c[1], c[2]), 1.6)
	var metal := FoundryDressing.Batch.new()
	for side in 4:
		var n := Vector3(0, 0, 1).rotated(Vector3.UP, side * PI * 0.5).round()
		var t := Vector3(n.z, 0, -n.x)
		var sz := func(w: float, h: float, d: float) -> Vector3: return t.abs() * w + Vector3.UP * h + n.abs() * d
		for k in [[-1.2, 0.71, 0.16, 0.8], [1.2, 0.71, 0.16, 0.8], [0.0, 0.37, 2.24, 0.12], [0.0, 1.05, 2.24, 0.12]]:      # frame round the panel
			FoundryDressing.uv_box(stone, n * 1.385 + t * k[0] + Vector3.UP * k[1], sz.call(k[2], k[3], 0.07), 1.6)
		FoundryDressing.uv_box(metal, n * 1.375 + Vector3.UP * 0.71, sz.call(1.1, 0.3, 0.03), 1.0)
		FoundryDressing.uv_box(metal, n * 1.51 + Vector3.UP * 1.195, sz.call(3.0, 0.025, 0.02), 1.0)
		for c in [-0.5, 0.5]:
			FoundryDressing.uv_box(metal, n * 1.395 + t * c + Vector3.UP * 0.71, sz.call(0.035, 0.24, 0.02), 1.0)
	var mi := MeshInstance3D.new()
	mi.name = "TigerPlinth"
	stone.st.generate_tangents()
	mi.mesh = metal.st.commit(stone.st.commit())
	var marble := FoundryDressing.material("marble_01").duplicate() as BaseMaterial3D
	marble.albedo_color = Color(0.2, 0.29, 0.27)
	marble.roughness = 0.45
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.72, 0.47, 0.2)
	bronze.metallic = 0.9
	bronze.roughness = 0.32
	mi.mesh.surface_set_material(0, marble)
	mi.mesh.surface_set_material(1, bronze)
	return mi


# ------------------------------------------------------------------ Mid: library
static func _library(b: Dictionary, root: Node3D) -> void:
	# Marble plinth (collision is in FoundryMap.COVER) and the bronze tiger.
	root.add_child(_plinth())
	var tiger := MeshInstance3D.new()
	tiger.name = "TigerStatue"
	tiger.mesh = load(TIGER)
	tiger.position = Vector3(0, 1.4, 0)
	tiger.rotation.y = 0.0                     # faces mid bottom (attackers come from there)
	root.add_child(tiger)
	# Floor medallion around the plinth.
	var med := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.2
	cm.bottom_radius = 4.2
	cm.height = 0.02
	cm.radial_segments = 64
	cm.rings = 1
	med.mesh = cm
	med.position = Vector3(0, 0.012, 0)
	med.material_override = FoundryDressing.material("marble_01")
	med.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(med)
	# Chandelier ring high above the statue.
	for i in 12:
		var a := TAU * i / 12.0
		_glow(b, "warm", Vector3(cos(a) * 2.2, 6.6, sin(a) * 2.2), Vector3(0.18, 0.28, 0.18))
	_box(b, "dark_wood", Vector3(0, 6.85, 0), Vector3(4.8, 0.1, 0.12))
	_box(b, "dark_wood", Vector3(0, 6.85, 0), Vector3(0.12, 0.1, 4.8))
	_box(b, "metal_grate_rusty", Vector3(0, 7.6, 0), Vector3(0.05, 1.5, 0.05))
	# Roof beams over the library.
	for x in [-6.0, 0.0, 6.0]:
		_box(b, "dark_wood", Vector3(x, 7.4 if x != 0.0 else 8.4, 0), Vector3(0.4, 0.5, 20.4))
	# Reading desks: green-shaded lamps on top of the two wooden cover blocks.
	for p in [Vector3(-7, 1.5, 1), Vector3(7, 1.5, -1)]:
		_box(b, "rusty_metal_02", p + Vector3(0, 0.15, 0), Vector3(0.06, 0.3, 0.06))
		_glow(b, "warm", p + Vector3(0, 0.33, 0), Vector3(0.36, 0.08, 0.2))
	_light(root, Vector3(0, 6.2, 0), Color(1.0, 0.78, 0.5), 2.6, 16.0)


# ------------------------------------------------------------------ halls and spawns
static func _halls_and_spawns(b: Dictionary, root: Node3D) -> void:
	# Wall lamps in the mid halls (on both walls, every 6 m).
	for z in [14.0, 20.0, 26.0, 32.0, -14.0, -20.0, -26.0]:
		for x in [-3.93, 3.93]:
			_wall_lamp(b, Vector3(x, 2.6, z), Vector3(0.12, 0.35, 0.5))
	# Attacker spawn: floodlights on the wall tops.
	for x in [-8.0, 8.0]:
		_box(b, "rusty_metal_sheet", Vector3(x, 6.0, 48.6), Vector3(0.2, 2.0, 0.2))
		_glow(b, "warm", Vector3(x, 7.05, 48.3), Vector3(1.0, 0.4, 0.2))
	# Defender spawn: control room screens + lockers on the back wall (z = -48).
	for i in 4:
		_glow(b, "blue", Vector3(-5.4 + i * 3.6, 2.4, -47.92), Vector3(2.6, 1.3, 0.04))
		_box(b, "rusty_metal_sheet", Vector3(-5.4 + i * 3.6, 2.4, -47.97), Vector3(2.8, 1.5, 0.06))
	for i in 6:
		_box(b, "green_metal_rust", Vector3(-9.85, 1.0, -46.0 + i * 0.8), Vector3(0.3, 2.0, 0.75))
	_light(root, Vector3(0, 3.0, -45), Color(0.5, 0.8, 1.0), 1.4, 12.0)
	_light(root, Vector3(0, 4.0, 45), Color(1.0, 0.75, 0.5), 1.2, 12.0)


# ------------------------------------------------------------------ Monsoon
## Monsoon's lamps and spawn rooms: warm wall lamps down the long streets and the canal, strip lights in the
## garage, the same spawn-room kit as Foundry (floodlights, control screens, lockers).
static func _monsoon(b: Dictionary, root: Node3D) -> void:
	for z in [20.0, 8.0, -4.0]:          # A long, west wall
		_wall_lamp(b, Vector3(-45.93, 2.7, z), Vector3(0.12, 0.35, 0.5))
	for z in [22.0, 12.0]:               # B main, east wall
		_wall_lamp(b, Vector3(41.93, 2.7, z), Vector3(0.12, 0.35, 0.5))
	for z in [-14.0, -20.0, -26.0, -32.0]:   # canal walk, both walls
		for x in [-3.93, 3.93]:
			_wall_lamp(b, Vector3(x, 2.6, z), Vector3(0.12, 0.35, 0.5))
	for z in [18.0, 24.0]:               # market lane
		for x in [4.07, 11.93]:
			_wall_lamp(b, Vector3(x, 2.6, z), Vector3(0.12, 0.35, 0.5))
	for spec in [[-11.93, 10.0], [-11.93, -4.0], [11.93, 8.0], [11.93, -5.0]]:   # market walls
		_wall_lamp(b, Vector3(spec[0], 3.0, spec[1]), Vector3(0.12, 0.4, 0.6))
	for x in [29.0, 34.0, 39.0]:          # garage strip lights under the roof
		_glow(b, "blue", Vector3(x, 4.85, 0.0), Vector3(2.4, 0.08, 0.25))
	# Attacker spawn: floodlights on the wall tops.
	for x in [-6.0, 6.0]:
		_box(b, "rusty_metal_sheet", Vector3(x, 6.0, 48.6), Vector3(0.2, 2.0, 0.2))
		_glow(b, "warm", Vector3(x, 7.05, 48.3), Vector3(1.0, 0.4, 0.2))
	# Defender spawn: control room screens + lockers on the back wall (z = -48).
	for i in 4:
		_glow(b, "blue", Vector3(-5.4 + i * 3.6, 2.4, -47.92), Vector3(2.6, 1.3, 0.04))
		_box(b, "rusty_metal_sheet", Vector3(-5.4 + i * 3.6, 2.4, -47.97), Vector3(2.8, 1.5, 0.06))
	for i in 6:
		_box(b, "green_metal_rust", Vector3(-7.85, 1.0, -46.0 + i * 0.8), Vector3(0.3, 2.0, 0.75))
	_light(root, Vector3(0, 3.0, -45), Color(0.5, 0.8, 1.0), 1.4, 12.0)
	_light(root, Vector3(0, 4.0, 45), Color(1.0, 0.75, 0.5), 1.2, 12.0)
	_light(root, Vector3(-2, 3.4, 4), Color(1.0, 0.72, 0.45), 1.2, 14.0)     # market
	_light(root, Vector3(34, 4.0, 0), Color(0.6, 0.8, 1.0), 1.0, 10.0)      # garage


# ------------------------------------------------------------------ beyond the walls
## Distant town, hills and mountains, rendered in 3D per map: one image wrapped on a ring far outside the map (one draw call, unlit).
static func skyline_ring(picture := "") -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 96
	var y0 := -4.0
	var y1 := y0 + SKYLINE_HEIGHT
	for i in seg:
		var a0 := TAU * i / seg
		var a1 := TAU * (i + 1) / seg
		# The image starts due south (+Z) and runs west, north, east (tools/art/make_skyline.py).
		var p0 := Vector3(-sin(a0), 0, cos(a0)) * SKYLINE_RADIUS
		var p1 := Vector3(-sin(a1), 0, cos(a1)) * SKYLINE_RADIUS
		var u0 := float(i) / seg
		var u1 := float(i + 1) / seg
		var quad := [[p0 + Vector3(0, y0, 0), Vector2(u0, 1)], [p1 + Vector3(0, y0, 0), Vector2(u1, 1)],
			[p1 + Vector3(0, y1, 0), Vector2(u1, 0)], [p0 + Vector3(0, y1, 0), Vector2(u0, 0)]]
		for k in [0, 2, 1, 0, 3, 2]:
			st.set_normal(-p0.normalized())
			st.set_uv(quad[k][1])
			st.add_vertex(quad[k][0])
	var mi := MeshInstance3D.new()
	mi.name = "Skyline"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(picture if picture != "" else str(FoundryMap.LAYOUT.light.get("skyline", SKYLINE)))
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA      # soft roof edges against the sky
	m.render_priority = -100             # before smoke, glass and decals
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true                 # the image already has its own haze layers
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 10.0
	return mi


static func _cone(root: Node3D, tex: String, pos: Vector3, r: float, h: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	var m := FoundryDressing.material(tex).duplicate() as BaseMaterial3D
	m.albedo_color = Color(0.9, 0.84, 0.92)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)


static func _surroundings(b: Dictionary, root: Node3D) -> void:
	root.add_child(skyline_ring())
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(420, 420)
	g.mesh = pm
	g.position = Vector3(0, -0.02, 0)
	var gm := FoundryDressing.material("sandstone_tiles").duplicate() as BaseMaterial3D
	gm.uv1_scale = Vector3(60, 60, 1)
	gm.albedo_color = FoundryMap.LAYOUT.light.ground
	g.material_override = gm
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(g)


# ------------------------------------------------------------------ sky, sun, fog
static func lighting(map: FoundryMap) -> void:
	var we: WorldEnvironment = null
	for c in map.get_children():
		if c is WorldEnvironment:
			we = c
	if we == null:
		return
	var env := we.environment
	var L: Dictionary = FoundryMap.LAYOUT.light
	var sky_mat := PanoramaSkyMaterial.new()
	sky_mat.panorama = load(str(L.get("sky", SKY)))
	sky_mat.energy_multiplier = float(L.sky_energy)
	env.sky.sky_material = sky_mat
	# Ambient: half from the sky (blue from above, warm bounce from below, so shapes read in the shade),
	# half the layout's cool tint: warm sun against cool shadows.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.5
	env.ambient_light_color = L.ambient
	env.ambient_light_energy = float(L.ambient_energy)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = float(L.exposure)
	env.fog_enabled = true
	env.fog_light_color = L.fog
	# Light haze only: enough for depth far away, not a pink veil over the near street (graphics loop 1).
	env.fog_density = float(L.fog_density) * 0.4
	env.fog_sky_affect = 0.0
	env.glow_enabled = Settings.quality >= 2
	env.glow_intensity = 0.4
	env.glow_hdr_threshold = 1.1
	env.adjustment_enabled = true
	env.adjustment_saturation = float(L.saturation)
	env.adjustment_contrast = float(L.contrast) + 0.1   # crisper, like Valorant's clean high-contrast look
	# Sun: high and warm, but low enough that walls still throw readable shadows.
	var az := deg_to_rad(float(L.sun_az))
	var el := deg_to_rad(float(L.sun_el))
	var to_sun := Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el))
	var sun := map.sun
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = L.sun_color
	sun.light_energy = float(L.sun_energy) * 1.15
	Settings.apply_sun(sun)
	interior_probes(map)


## High quality: a reflection probe in every covered room. Indoors gets its own dimmer, warmer ambient
## (instead of open-sky light leaking under the roof) and box-projected reflections of the room itself.
## Rendered once when the map loads.
const PROBE_GROUP := "map_probes"

static func interior_probes(map: FoundryMap) -> void:
	if Settings.quality < 2:
		return
	var L: Dictionary = FoundryMap.LAYOUT.light
	var amb: Color = (L.ambient as Color).lerp(L.sun_color, 0.35)
	for area in FoundryMap.ROOFED:
		if not FoundryMap.AREAS.has(area):
			continue
		var r: Array = FoundryMap.AREAS[area]
		var p := ReflectionProbe.new()
		p.name = "Probe_" + area
		p.size = Vector3(float(r[1]) - float(r[0]), 4.6, float(r[3]) - float(r[2])) + Vector3(0.6, 0, 0.6)
		p.position = Vector3((float(r[0]) + float(r[1])) * 0.5, 2.3, (float(r[2]) + float(r[3])) * 0.5)
		p.box_projection = true
		p.interior = true
		p.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		p.ambient_color = amb
		p.ambient_color_energy = float(L.ambient_energy) * 1.3   # agents in covered rooms must stay readable
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.max_distance = 24.0
		p.blend_distance = 1.0
		p.add_to_group(PROBE_GROUP)
		map.add_child(p)
