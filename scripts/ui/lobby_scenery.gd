class_name LobbyScenery
extends RefCounted
## The lobby backdrop: an original dusk plaza. Sandstone paving with an inlaid ring, a stucco
## street front with lit windows either side of a tall arch, a slow turning emblem ring in the arch,
## string lights, lantern posts, planters and drifting dust. Built once per LobbyStage; everything is
## static apart from the emblem and the dust, and the whole set is a few dozen draw calls.

const STUCCO := ["stucco_cream", "stucco_terracotta", "stucco_lavender", "stucco_cream"]
const WARM := Color(1.0, 0.72, 0.4)
const AMBER := Color(1.0, 0.8, 0.45)


## Builds the set under `vp`. Returns {"ring": Node3D, "lights": Array[OmniLight3D]} for the stage to animate.
static func build(vp: Node) -> Dictionary:
	_environment(vp)
	_lights(vp)
	_floor(vp)
	_street_front(vp)
	_arch(vp)
	var ring := _emblem(vp)
	_side_walls(vp)
	_string_lights(vp)
	var lamps := _lanterns(vp)
	_planters(vp)
	_crates(vp)
	_dust(vp)
	return {"ring": ring, "lights": lamps}


# ------------------------------------------------------------------ environment and light

static func _environment(vp: Node) -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.07, 0.1, 0.26)
	sky_mat.sky_horizon_color = Color(0.95, 0.52, 0.34)
	sky_mat.ground_horizon_color = Color(0.45, 0.28, 0.26)
	sky_mat.ground_bottom_color = Color(0.08, 0.07, 0.1)
	sky_mat.sky_curve = 0.22
	sky_mat.sun_angle_max = 8.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_energy = 0.7
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.8
	e.glow_bloom = 0.08
	e.fog_enabled = true
	e.fog_light_color = Color(0.42, 0.28, 0.3)
	e.fog_density = 0.01    # lobby revamp: clearer air, the set reads further back
	var we := WorldEnvironment.new()
	we.environment = e
	vp.add_child(we)


static func _lights(vp: Node) -> void:
	# Low warm sun from the back left: long soft shadows across the plaza.
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-24, 150, 0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.72, 0.5)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 22.0
	vp.add_child(sun)
	# Cool fill from the front right so the agents' faces are never dark.
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, -25, 0)
	fill.light_energy = 0.55
	fill.light_color = Color(0.62, 0.74, 1.0)
	vp.add_child(fill)


# ------------------------------------------------------------------ ground and buildings

static func _tex(id: String, scale: float) -> BaseMaterial3D:
	var m: BaseMaterial3D = FoundryDressing.material(id).duplicate()
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	return m


static func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _floor(vp: Node) -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(44, 44)
	mi.mesh = pm
	mi.material_override = _tex("sandstone_tiles", 0.3)
	vp.add_child(mi)
	# Inlaid rings round the centre stage.
	for spec in [[3.6, 3.7], [4.4, 4.46]]:
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = float(spec[0])
		tm.outer_radius = float(spec[1])
		tm.rings = 64
		tm.ring_segments = 4
		ring.mesh = tm
		ring.position = Vector3(0, 0.012, -0.4)
		ring.scale = Vector3(1, 0.05, 1)
		ring.material_override = LobbyStage._emissive(AMBER.darkened(0.25), 1.1)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(ring)


## A row of three-to-four-storey stucco fronts across the back, with a gap in the middle for the arch.
static func _street_front(vp: Node) -> void:
	var lit := MultiMesh.new()
	lit.transform_format = MultiMesh.TRANSFORM_3D
	var dark := MultiMesh.new()
	dark.transform_format = MultiMesh.TRANSFORM_3D
	var wm := BoxMesh.new()
	wm.size = Vector3(0.8, 1.35, 0.06)
	lit.mesh = wm
	dark.mesh = wm
	var lit_t: Array[Transform3D] = []
	var dark_t: Array[Transform3D] = []
	var blocks := [[-13.0, 6.0, 8.6], [-7.0, 6.0, 10.4], [7.0, 6.0, 9.4], [13.0, 6.0, 7.6]]
	var z := -8.0
	var bi := 0
	for b in blocks:
		var bx: float = b[0]
		var bw: float = b[1]
		var bh: float = b[2]
		var mat := _tex(str(STUCCO[bi % STUCCO.size()]), 0.28)
		_box(vp, Vector3(bw, bh, 4.0), Vector3(bx, bh * 0.5, z), mat)
		# cornice and terracotta cap
		_box(vp, Vector3(bw + 0.5, 0.35, 4.5), Vector3(bx, bh + 0.1, z + 0.1), _tex("stucco_cream", 0.4))
		_box(vp, Vector3(bw + 0.2, 0.3, 3.9), Vector3(bx, bh + 0.43, z), _tex("roof_tiles", 0.5), false)
		# rows of windows on the front face
		var cols := int(floor(bw / 1.7))
		var rows := int(floor((bh - 1.2) / 2.4))
		for r in rows:
			for c in cols:
				var wx := bx - bw * 0.5 + (c + 0.5) * (bw / cols)
				var wy := 2.4 + r * 2.4
				var h := _hash(bx, wx, wy)
				var t := Transform3D(Basis.IDENTITY, Vector3(wx, wy, z + 2.03))
				if h > 0.42:
					lit_t.append(t)
				else:
					dark_t.append(t)
				# little balcony ledge under every second window
				if (r + c) % 2 == 0:
					_box(vp, Vector3(1.1, 0.1, 0.35), Vector3(wx, wy - 0.78, z + 2.15), _tex("stone_blocks", 0.5), false)
		bi += 1
	lit.instance_count = lit_t.size()
	for i in lit_t.size():
		lit.set_instance_transform(i, lit_t[i])
	dark.instance_count = dark_t.size()
	for i in dark_t.size():
		dark.set_instance_transform(i, dark_t[i])
	var lmi := MultiMeshInstance3D.new()
	lmi.multimesh = lit
	lmi.material_override = LobbyStage._emissive(WARM, 2.2)
	lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(lmi)
	var dmi := MultiMeshInstance3D.new()
	dmi.multimesh = dark
	dmi.material_override = LobbyStage._mat(Color(0.06, 0.08, 0.13), 0.5, 0.25)
	dmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(dmi)
	# Distant skyline and a low sun disc seen through the arch gap.
	var sun_d := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 2.4
	sm.height = 4.8
	sun_d.mesh = sm
	sun_d.position = Vector3(1.4, 3.6, -26)
	sun_d.material_override = LobbyStage._emissive(Color(1.0, 0.62, 0.34), 2.4)
	sun_d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(sun_d)
	var sil := LobbyStage._mat(Color(0.12, 0.09, 0.14), 0.0, 1.0)
	for spec in [[-6.0, 5.0, 2.4], [-3.4, 8.0, 1.8], [-1.2, 4.0, 2.2], [3.6, 6.5, 2.0], [6.0, 4.5, 2.6]]:
		_box(vp, Vector3(float(spec[2]), float(spec[1]), 2.0), Vector3(float(spec[0]), float(spec[1]) * 0.5, -24), sil, false)


static func _hash(a: float, b: float, c: float) -> float:
	var s := sin(a * 12.9898 + b * 78.233 + c * 37.719) * 43758.5453
	return s - floor(s)


## Tall arch in the gap: two pilasters and a ring of blocks forming the curve.
static func _arch(vp: Node) -> void:
	var stone := _tex("stone_blocks", 0.5)
	var cream := _tex("stucco_cream", 0.4)
	for sx in [-1.0, 1.0]:
		_box(vp, Vector3(1.1, 5.2, 1.5), Vector3(sx * 3.05, 2.6, -6.2), stone)
		_box(vp, Vector3(1.5, 0.3, 1.9), Vector3(sx * 3.05, 5.3, -6.2), cream)
	var seg := 13
	var r := 3.05
	for i in seg:
		var a := PI * (float(i) + 0.5) / seg
		var pos := Vector3(cos(a) * r, 5.4 + sin(a) * r * 0.95, -6.2)
		var bx := _box(vp, Vector3(1.1, 0.8, 1.5), pos, stone)
		bx.rotation.z = a - PI * 0.5
	# warm trim light along the inside of the curve
	for i in 7:
		var a2 := PI * (float(i) + 0.5) / 7.0
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		lamp.mesh = sm
		lamp.position = Vector3(cos(a2) * (r - 0.62), 5.4 + sin(a2) * (r - 0.62) * 0.95, -5.4)
		lamp.material_override = LobbyStage._emissive(AMBER, 3.0)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(lamp)


## The IRONX emblem: a thin ring with six lit blocks, turning slowly inside the arch.
static func _emblem(vp: Node) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(0, 3.9, -9.0)
	vp.add_child(root)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.5
	tm.outer_radius = 1.55
	tm.rings = 48
	tm.ring_segments = 6
	ring.mesh = tm
	ring.rotation_degrees.x = 90.0
	ring.material_override = LobbyStage._emissive(AMBER, 1.1)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ring)
	for i in 6:
		var a := TAU * i / 6.0
		var blk := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.4, 0.13, 0.1)
		blk.mesh = bm
		blk.position = Vector3(cos(a) * 1.52, sin(a) * 1.52, 0)
		blk.rotation.z = a
		blk.material_override = LobbyStage._emissive(Color(1.0, 0.45, 0.35) if i % 3 == 0 else Color(0.4, 0.8, 1.0), 1.8)
		blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(blk)
	# inner hexagon
	var hexm := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.9
	cm.bottom_radius = 0.9
	cm.height = 0.04
	cm.radial_segments = 6
	hexm.mesh = cm
	hexm.rotation_degrees.x = 90.0
	hexm.material_override = LobbyStage._emissive(AMBER.darkened(0.5), 0.5)
	hexm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(hexm)
	return root


static func _side_walls(vp: Node) -> void:
	var stone := _tex("stone_blocks", 0.5)
	var cap := _tex("sandstone_tiles", 0.5)
	for sx in [-1.0, 1.0]:
		_box(vp, Vector3(7.0, 1.5, 0.7), Vector3(sx * 7.6, 0.75, -4.4), stone)
		_box(vp, Vector3(7.3, 0.14, 1.0), Vector3(sx * 7.6, 1.57, -4.4), cap)
		# a taller pillar at the end of each wall
		_box(vp, Vector3(0.8, 2.3, 0.8), Vector3(sx * 4.2, 1.15, -4.4), stone)
		_box(vp, Vector3(1.0, 0.16, 1.0), Vector3(sx * 4.2, 2.38, -4.4), cap)


## Two strands of bulbs sagging across the plaza.
static func _string_lights(vp: Node) -> void:
	var bulbs := MultiMesh.new()
	bulbs.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.075
	sm.height = 0.15
	sm.radial_segments = 8
	sm.rings = 4
	bulbs.mesh = sm
	var wires := MultiMesh.new()
	wires.transform_format = MultiMesh.TRANSFORM_3D
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.012
	cyl.bottom_radius = 0.012
	cyl.height = 1.0
	cyl.radial_segments = 4
	cyl.rings = 1
	wires.mesh = cyl
	var strands := [[-3.4, 4.7, 3.7, 11.0], [-3.0, 5.1, 4.1, 11.0]]
	var n := 22
	var bt: Array[Transform3D] = []
	var wt: Array[Transform3D] = []
	for s in strands:
		var z: float = s[0]
		var top: float = s[1]
		var low: float = s[2]
		var half: float = s[3]
		var prev := Vector3.ZERO
		for i in n + 1:
			var f := float(i) / n
			var x := lerpf(-half, half, f)
			var y := top - (top - low) * (1.0 - pow(2.0 * f - 1.0, 2.0))
			var p := Vector3(x, y, z)
			if i % 2 == 1:
				bt.append(Transform3D(Basis.IDENTITY, p - Vector3(0, 0.08, 0)))
			if i > 0:
				var mid := (p + prev) * 0.5
				var d := p - prev
				var basis := Basis.looking_at(d.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, PI * 0.5)
				basis = basis.scaled_local(Vector3(1, d.length(), 1))
				wt.append(Transform3D(basis, mid))
			prev = p
	bulbs.instance_count = bt.size()
	for i in bt.size():
		bulbs.set_instance_transform(i, bt[i])
	wires.instance_count = wt.size()
	for i in wt.size():
		wires.set_instance_transform(i, wt[i])
	var bmi := MultiMeshInstance3D.new()
	bmi.multimesh = bulbs
	bmi.material_override = LobbyStage._emissive(Color(1.0, 0.82, 0.5), 3.2)
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(bmi)
	var wmi := MultiMeshInstance3D.new()
	wmi.multimesh = wires
	wmi.material_override = LobbyStage._mat(Color(0.05, 0.05, 0.06), 0.0, 0.9)
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vp.add_child(wmi)


static func _lanterns(vp: Node) -> Array:
	var out: Array = []
	var iron := LobbyStage._mat(Color(0.07, 0.07, 0.08), 0.6, 0.5)
	for sx in [-1.0, 1.0]:
		var x: float = sx * 5.6
		var post := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.05
		cm.bottom_radius = 0.09
		cm.height = 2.6
		post.mesh = cm
		post.position = Vector3(x, 1.3, -2.6)
		post.material_override = iron
		vp.add_child(post)
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.2
		sm.height = 0.4
		lamp.mesh = sm
		lamp.position = Vector3(x, 2.75, -2.6)
		lamp.material_override = LobbyStage._emissive(WARM, 3.4)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		vp.add_child(lamp)
		var cap := MeshInstance3D.new()
		var cap_m := CylinderMesh.new()
		cap_m.top_radius = 0.02
		cap_m.bottom_radius = 0.28
		cap_m.height = 0.2
		cap.mesh = cap_m
		cap.position = Vector3(x, 3.03, -2.6)
		cap.material_override = iron
		vp.add_child(cap)
		var light := OmniLight3D.new()
		light.position = Vector3(x, 2.6, -2.2)
		light.light_color = WARM
		light.light_energy = 1.3
		light.omni_range = 6.5
		vp.add_child(light)
		out.append(light)
	return out


static func _planters(vp: Node) -> void:
	var pot := _tex("terracotta_tiles", 0.8)
	var leaf := LobbyStage._mat(Color(0.16, 0.34, 0.18), 0.0, 0.9)
	var leaf2 := LobbyStage._mat(Color(0.24, 0.42, 0.2), 0.0, 0.9)
	for spec in [[-3.5, -3.7, 0.5], [3.5, -3.7, 0.5], [-8.6, -3.9, 0.65], [8.6, -3.9, 0.65]]:
		var x: float = spec[0]
		var z: float = spec[1]
		var s: float = spec[2]
		var p := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.42 * s * 1.5
		cm.bottom_radius = 0.3 * s * 1.5
		cm.height = 0.7 * s * 1.5
		p.mesh = cm
		p.position = Vector3(x, 0.35 * s * 1.5, z)
		p.material_override = pot
		vp.add_child(p)
		for k in 3:
			var b := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = (0.55 - k * 0.08) * s * 1.5
			sm.height = sm.radius * 1.7
			b.mesh = sm
			b.position = Vector3(x + (k - 1) * 0.22 * s, 0.85 * s * 1.5 + k * 0.1, z + (k % 2) * 0.1)
			b.material_override = leaf if k % 2 == 0 else leaf2
			vp.add_child(b)
	# two slim cypress trees beside the buildings
	for sx in [-1.0, 1.0]:
		var t := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.0
		tm.bottom_radius = 0.7
		tm.height = 5.0
		tm.radial_segments = 8
		t.mesh = tm
		t.position = Vector3(sx * 10.2, 2.5, -4.2)
		t.material_override = LobbyStage._mat(Color(0.1, 0.22, 0.14), 0.0, 0.95)
		vp.add_child(t)


static func _crates(vp: Node) -> void:
	var wood := _tex("wood_planks", 0.9)
	for spec in [[Vector3(-5.6, 0.45, -1.4), 0.9, 18.0], [Vector3(-6.7, 0.35, -1.0), 0.7, -12.0], [Vector3(-5.9, 1.2, -1.35), 0.6, 30.0],
			[Vector3(6.1, 0.5, -1.6), 1.0, -20.0]]:
		var c := _box(vp, Vector3.ONE * float(spec[1]), spec[0], wood)
		c.rotation_degrees.y = float(spec[2])


static func _dust(vp: Node) -> void:
	var p := CPUParticles3D.new()
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # particles never need the shadow pass
	p.amount = 46 if Settings.quality >= 1 else 24
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position = Vector3(0, 2.2, -1.0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(7.0, 2.2, 4.0)
	p.direction = Vector3(0.3, 0.4, 0)
	p.spread = 180.0
	p.initial_velocity_min = 0.03
	p.initial_velocity_max = 0.14
	p.gravity = Vector3.ZERO
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var qm := QuadMesh.new()
	qm.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.82, 0.55, 0.55)
	qm.material = m
	p.mesh = qm
	vp.add_child(p)
