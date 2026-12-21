class_name LobbyFx
extends RefCounted
## Lobby revamp: the "life" on top of the plaza set (LobbyScenery). A neon IRONX sign, warm light shafts
## through the arch, team banners rippling on the arch, a gun turning on a lit showcase pedestal, rising
## embers, and the hologram on the empty centre pad ("choose a mode"). All cheap: unshaded quads,
## one small particle system, one spot light.

const NEON := Color(1.0, 0.36, 0.32)
const SHAFT_TEX_SIZE := 64


static func build(vp: Node) -> Dictionary:
	var out := {}
	out["sign"] = _neon_sign(vp)
	_light_shafts(vp)
	_banners(vp)
	out["showcase"] = _showcase(vp)
	_embers(vp)
	return out


# ------------------------------------------------------------------ neon sign on the right-hand front

static func _neon_sign(vp: Node) -> Node3D:
	var root := Node3D.new()
	root.name = "NeonSign"
	root.position = Vector3(5.7, 2.95, -5.88)
	root.scale = Vector3.ONE * 0.8
	vp.add_child(root)
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.3, 1.15, 0.08)
	back.mesh = bm
	back.material_override = LobbyStage._mat(Color(0.05, 0.05, 0.07), 0.6, 0.35)
	root.add_child(back)
	# Glowing frame (four thin bars).
	var frame_mat := LobbyStage._emissive(NEON, 3.2)
	for spec in [[Vector3(3.2, 0.05, 0.05), Vector3(0, 0.53, 0.06)], [Vector3(3.2, 0.05, 0.05), Vector3(0, -0.53, 0.06)],
			[Vector3(0.05, 1.06, 0.05), Vector3(-1.6, 0, 0.06)], [Vector3(0.05, 1.06, 0.05), Vector3(1.6, 0, 0.06)]]:
		var bar := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = spec[0]
		bar.mesh = b
		bar.position = spec[1]
		bar.material_override = frame_mat
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
	var txt := Label3D.new()
	txt.name = "Letters"
	txt.text = "IRONX"
	txt.font_size = 150
	txt.pixel_size = 0.0055
	txt.outline_size = 0
	txt.position = Vector3(0, 0, 0.07)
	txt.modulate = Color(NEON.r * 2.6, NEON.g * 2.6, NEON.b * 2.6)   # HDR: blooms with glow
	txt.shaded = false
	txt.double_sided = false
	root.add_child(txt)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0, 0, 0.9)
	glow.light_color = NEON
	glow.light_energy = 1.6
	glow.omni_range = 4.0
	root.add_child(glow)
	return root


# ------------------------------------------------------------------ light shafts through the arch

static func _shaft_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.5, Color(1, 1, 1, 1))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = SHAFT_TEX_SIZE
	t.height = 4
	return t


static func _light_shafts(vp: Node) -> void:
	if Settings.quality < 1:
		return
	var tex := _shaft_texture()
	for spec in [[Vector3(0.4, 2.6, -3.6), 1.6, 0.16, -8.0], [Vector3(-0.9, 2.4, -3.2), 1.0, 0.11, 6.0],
			[Vector3(1.5, 2.3, -3.4), 0.8, 0.09, -14.0]]:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(float(spec[1]), 6.4)
		q.mesh = qm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_texture = tex
		m.albedo_color = Color(1.0, 0.72, 0.45, float(spec[2]))
		m.disable_receive_shadows = true
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.position = spec[0]
		# Lean the beam forward and down, like late sun spilling through the arch.
		q.rotation_degrees = Vector3(-38.0, float(spec[3]), 0.0)
		vp.add_child(q)


# ------------------------------------------------------------------ team banners on the arch

static func _banners(vp: Node) -> void:
	var sh := load("res://shaders/flag_wave.gdshader")
	for spec in [[-3.05, Color(0.18, 0.62, 0.9), Color(0.85, 0.95, 1.0)], [3.05, Color(0.86, 0.26, 0.24), Color(1.0, 0.82, 0.5)]]:
		var q := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(0.95, 2.6)
		pm.subdivide_depth = 12
		pm.subdivide_width = 3
		pm.orientation = PlaneMesh.FACE_Z
		q.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("cloth", spec[1])
		m.set_shader_parameter("trim", spec[2])
		q.material_override = m
		q.position = Vector3(float(spec[0]), 3.35, -5.38)
		vp.add_child(q)
		var rod := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.03
		cm.bottom_radius = 0.03
		cm.height = 1.2
		rod.mesh = cm
		rod.rotation_degrees.z = 90
		rod.position = Vector3(float(spec[0]), 4.68, -5.38)
		rod.material_override = LobbyStage._mat(Color(0.75, 0.6, 0.3), 0.9, 0.3)
		vp.add_child(rod)


# ------------------------------------------------------------------ gun on a showcase pedestal

static func _showcase(vp: Node) -> Node3D:
	var base := Node3D.new()
	base.name = "Showcase"
	base.position = Vector3(2.85, 0, -1.1)
	vp.add_child(base)
	var ped := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.38
	cm.bottom_radius = 0.46
	cm.height = 0.85
	cm.radial_segments = 8
	ped.mesh = cm
	ped.position.y = 0.425
	ped.material_override = LobbyStage._mat(Color(0.12, 0.12, 0.15), 0.7, 0.3)
	base.add_child(ped)
	var lip := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.34
	tm.outer_radius = 0.4
	tm.rings = 24
	tm.ring_segments = 6
	lip.mesh = tm
	lip.position.y = 0.86
	lip.scale = Vector3(1, 0.4, 1)
	lip.material_override = LobbyStage._emissive(Color(1.0, 0.6, 0.3), 2.6)
	base.add_child(lip)
	var pivot := Node3D.new()
	pivot.name = "GunPivot"
	pivot.position.y = 1.32
	base.add_child(pivot)
	var gun := ModelFactory.weapon_for(GameData.weapon("kestrel"))
	ViewmodelLook.apply(gun, "kestrel")
	gun.scale = Vector3.ONE * 1.55
	gun.rotation_degrees = Vector3(0, 90, 0)
	pivot.add_child(gun)
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 3.0, 0.6)
	spot.rotation_degrees.x = -80
	spot.spot_angle = 18
	spot.light_energy = 4.0
	spot.light_color = Color(1.0, 0.92, 0.82)
	spot.spot_range = 5.0
	base.add_child(spot)
	return pivot


# ------------------------------------------------------------------ embers rising round the stage

static func _embers(vp: Node) -> void:
	var p := CPUParticles3D.new()
	p.name = "Embers"
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.amount = 40 if Settings.quality >= 1 else 16
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.position = Vector3(0.4, 0.1, -0.2)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(3.6, 0.1, 1.6)
	p.direction = Vector3(0, 1, 0)
	p.spread = 14.0
	p.initial_velocity_min = 0.25
	p.initial_velocity_max = 0.6
	p.gravity = Vector3(0.05, 0.02, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.35, 0.0))
	g.add_point(0.15, Color(1.0, 0.6, 0.25, 1.0))
	g.set_color(1, Color(1.0, 0.3, 0.15, 0.0))
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.03, 0.03)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(2.2, 1.6, 1.0)
	qm.material = m
	p.mesh = qm
	vp.add_child(p)


# ------------------------------------------------------------------ hologram on the empty centre pad

## Nobody picked yet: a beam of light, two turning hex rings and "CHOOSE A MODE" over the centre pad.
static func empty_hologram(slot: Node3D, text := "CHOOSE A MODE") -> Node3D:
	var root := Node3D.new()
	root.name = "Hologram"
	slot.add_child(root)
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.42
	cm.bottom_radius = 0.66
	cm.height = 2.2
	cm.radial_segments = 24
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	beam.position.y = 1.22
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.55))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 64
	bmat.albedo_texture = gt
	bmat.albedo_color = Color(0.4, 0.85, 1.0, 0.16)
	beam.material_override = bmat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	for i in 2:
		var ring := MeshInstance3D.new()
		ring.name = "HoloRing%d" % i
		var tm := TorusMesh.new()
		tm.inner_radius = 0.48 + i * 0.12
		tm.outer_radius = 0.52 + i * 0.12
		tm.rings = 6
		tm.ring_segments = 4
		ring.mesh = tm
		ring.position.y = 0.6 + i * 0.9
		ring.material_override = LobbyStage._emissive(Color(0.45, 0.9, 1.0), 3.0)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ring)
	if text == "":
		return root
	var lbl := Label3D.new()
	lbl.name = "HoloText"
	lbl.text = text
	lbl.font_size = 48
	lbl.pixel_size = 0.004
	lbl.outline_size = 10
	lbl.outline_modulate = Color(0, 0.15, 0.25, 0.8)
	lbl.modulate = Color(0.75, 0.95, 1.4)
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.position.y = 1.35
	root.add_child(lbl)
	return root
