class_name AbilityModels
extends RefCounted
## Procedural models for ability items, in the hand and flying in the world: the recon drone, Scout's
## recon launcher and bolt, Blaze's fireball. Forward is -Z for everything (like the guns).

static func metal(col: Color, metallic := 0.75, rough := 0.34) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	return m


static func glow_mat(col: Color, energy := 0.95, additive := false) -> StandardMaterial3D:
	return AbilityWorld.mat_unshaded(col, energy, additive)


static func part(parent: Node3D, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m


static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func cyl(r_top: float, r_bottom: float, h: float, seg := 12) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bottom
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


static func ball(r: float, seg := 14) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = seg / 2
	return s


static func torus(inner: float, outer: float) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = 16
	t.ring_segments = 8
	return t


## Recon drone: a camera quadcopter with a domed hull, a gimbal camera, ducted rotors and skids.
## meta "rotors" = the spinning discs, meta "lamp" = the blinking beacon.
static func drone() -> Node3D:
	var root := Node3D.new()
	var shell := metal(Color(0.15, 0.17, 0.21))
	var trim := metal(Color(0.32, 0.35, 0.4), 0.6, 0.4)
	var cyan := Color(0.35, 0.9, 1.0)
	part(root, box(Vector3(0.2, 0.06, 0.3)), shell)
	var dome := part(root, ball(0.1), trim, Vector3(0, 0.03, 0.02))
	dome.scale = Vector3(1.0, 0.45, 1.25)
	# Camera gimbal under the nose: a ball with a glowing lens.
	part(root, ball(0.05), shell, Vector3(0, -0.055, -0.11))
	part(root, ball(0.026), glow_mat(cyan), Vector3(0, -0.06, -0.152))
	part(root, torus(0.026, 0.036), trim, Vector3(0, -0.06, -0.148), Vector3(90, 0, 0))
	# Status strips along the hull sides.
	for sx in [-1.0, 1.0]:
		part(root, box(Vector3(0.006, 0.014, 0.16)), glow_mat(cyan, 0.9), Vector3(sx * 0.102, 0.005, 0.0))
	var rotors := []
	for ox in [-1.0, 1.0]:
		for oz in [-1.0, 1.0]:
			var arm := part(root, box(Vector3(0.2, 0.022, 0.03)), shell, Vector3(ox * 0.13, 0.0, oz * 0.13))
			arm.rotation.y = ox * oz * 0.785
			var tip := Vector3(ox * 0.225, 0.012, oz * 0.225)
			part(root, cyl(0.026, 0.03, 0.05, 10), trim, tip + Vector3(0, -0.012, 0))
			part(root, torus(0.098, 0.116), shell, tip + Vector3(0, 0.0, 0))      # the duct round the rotor
			var disc := part(root, cyl(0.1, 0.1, 0.004, 14), AbilityWorld.mat_unshaded(Color(0.75, 0.88, 1.0), 0.22, true),
				tip + Vector3(0, 0.026, 0))
			part(disc, box(Vector3(0.19, 0.003, 0.02)), glow_mat(Color(0.9, 0.95, 1.0), 0.5), Vector3.ZERO)
			rotors.append(disc)
	for sx in [-1.0, 1.0]:
		part(root, box(Vector3(0.012, 0.012, 0.26)), shell, Vector3(sx * 0.07, -0.085, 0.0))
		for sz in [-1.0, 1.0]:
			part(root, box(Vector3(0.012, 0.05, 0.012)), shell, Vector3(sx * 0.07, -0.058, sz * 0.09))
	part(root, cyl(0.004, 0.004, 0.1, 6), shell, Vector3(0.06, 0.1, 0.12))
	var lamp := part(root, ball(0.016, 8), glow_mat(Color(1.0, 0.3, 0.25)), Vector3(0.06, 0.155, 0.12))
	root.set_meta("rotors", rotors)
	root.set_meta("lamp", lamp)
	return root


## Recon bolt: a dart with a glowing ring behind the head and three fins, nose toward -Z.
static func recon_bolt(scale := 1.0) -> Node3D:
	var root := Node3D.new()
	var shaft := metal(Color(0.2, 0.22, 0.27))
	var blue := Color(0.4, 0.82, 1.0)
	part(root, cyl(0.011, 0.011, 0.34, 8), shaft, Vector3(0, 0, 0.0), Vector3(-90, 0, 0))
	part(root, cyl(0.0, 0.026, 0.1, 10), metal(Color(0.75, 0.8, 0.88), 0.9, 0.2), Vector3(0, 0, -0.22), Vector3(-90, 0, 0))
	part(root, torus(0.02, 0.03), glow_mat(blue), Vector3(0, 0, -0.14), Vector3(90, 0, 0))
	part(root, ball(0.016, 8), glow_mat(Color(0.85, 0.97, 1.0)), Vector3(0, 0, 0.18))
	for i in 3:
		var fin := part(root, box(Vector3(0.004, 0.05, 0.085)), shaft)
		fin.rotation_degrees.z = i * 120.0
		fin.position = Vector3(0, 0, 0.13) + Vector3(0, 0.026, 0).rotated(Vector3.BACK, deg_to_rad(i * 120.0))
	root.scale = Vector3.ONE * scale
	return root


## Scout's recon launcher as held in the hand: grip under a squat receiver, a long barrel with a glowing
## muzzle ring, a lens on top and a loaded bolt resting along the rail. The hand wraps GripR (the grip).
static func recon_launcher() -> Node3D:
	var root := Node3D.new()
	var body := metal(Color(0.16, 0.18, 0.22))
	var plate := metal(Color(0.34, 0.37, 0.42), 0.65, 0.38)
	var blue := Color(0.4, 0.85, 1.0)
	part(root, box(Vector3(0.036, 0.1, 0.05)), body, Vector3(0, -0.085, 0.045), Vector3(-12, 0, 0))     # grip
	part(root, box(Vector3(0.062, 0.075, 0.24)), body, Vector3(0, -0.01, -0.04))                          # receiver
	part(root, box(Vector3(0.066, 0.02, 0.1)), plate, Vector3(0, 0.03, -0.01))
	part(root, cyl(0.02, 0.02, 0.3, 10), plate, Vector3(0, -0.005, -0.26), Vector3(90, 0, 0))             # barrel
	part(root, cyl(0.03, 0.03, 0.06, 12), body, Vector3(0, -0.005, -0.4), Vector3(90, 0, 0))              # muzzle shroud
	part(root, torus(0.026, 0.034), glow_mat(blue), Vector3(0, -0.005, -0.432), Vector3(90, 0, 0))
	part(root, cyl(0.022, 0.022, 0.07, 10), body, Vector3(0, 0.07, -0.05), Vector3(90, 0, 0))            # scope tube
	part(root, ball(0.02, 8), glow_mat(blue), Vector3(0, 0.07, -0.088))
	var bolt := recon_bolt(0.62)
	bolt.position = Vector3(0, 0.044, -0.2)
	root.add_child(bolt)
	for sx in [-1.0, 1.0]:
		part(root, box(Vector3(0.004, 0.012, 0.11)), glow_mat(blue, 0.85), Vector3(sx * 0.033, -0.01, -0.05))
	part(root, box(Vector3(0.03, 0.03, 0.03)), plate, Vector3(0, -0.04, 0.08))                            # stock stub
	return root


## Fireball for Blaze's Flames: a hot core with a ragged flame body and a trail of embers.
static func fireball(radius := 0.14) -> Node3D:
	var root := Node3D.new()
	part(root, ball(radius * 0.4, 12), glow_mat(Color(1.0, 0.9, 0.6)))
	part(root, ball(radius * 0.8, 12), glow_mat(Color(1.0, 0.45, 0.1), 0.35, true))
	var flame := Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.15, Color(1.0, 0.9, 0.6, 0.95)], [0.5, Color(1.0, 0.5, 0.15, 0.8)],
		[1.0, Color(0.4, 0.06, 0.01, 0.0)]])
	Vfx.emitter(root, {"tex": Vfx.tex("flame"), "amount": 12, "life": 0.4, "size": Vector2(0.32, 0.5), "shape": "sphere",
		"radius": radius * 0.6, "dir": Vector3.UP, "spread": 25.0, "vel": Vector2(0.1, 0.5), "gravity": Vector3(0, 1.4, 0),
		"scale": Vector2(0.8, 1.3), "scale_curve": Vfx.curve([[0, 0.7], [0.3, 1.0], [1, 0.2]]), "colors": flame})
	Vfx.emitter(root, {"tex": Vfx.tex("spark"), "amount": 16, "life": 0.7, "size": Vector2(0.1, 0.1), "shape": "sphere",
		"radius": radius * 0.5, "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(0.2, 0.9), "gravity": Vector3(0, -2.0, 0),
		"scale": Vector2(0.5, 1.2),
		"colors": Vfx.ramp([[0.0, Color(1.0, 0.9, 0.5, 1.0)], [0.6, Color(1.0, 0.5, 0.15, 0.9)], [1.0, Color(1.0, 0.2, 0.05, 0.0)]])})
	Vfx.glow(root, Color(1.0, 0.55, 0.2), 0.8, 3.0, 0.0, 0.3)
	return root


## Blaze's fire held in an open palm: licking flames over a bright core, embers and a wisp of smoke,
## all particles (no solid ball). hot = Flashorb: a whiter, fiercer ball of fire that throbs.
static func hand_fire(hot := false) -> Node3D:
	var root := Node3D.new()
	root.set_meta("open_hand", true)
	var base := Vector3(0, -0.075, 0.0)     # just above the palm (the hand sits under GripR)
	if hot:
		# Flashorb: a small white-hot heart inside the flames.
		Vfx.emitter(root, {"tex": Vfx.tex("soft"), "amount": 5, "life": 0.22, "size": Vector2(0.045, 0.045), "shape": "sphere",
			"radius": 0.008, "vel": Vector2(0.0, 0.02), "scale": Vector2(0.8, 1.2), "local": true, "pos": base + Vector3(0, 0.03, 0),
			"colors": Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.3, Color(1.0, 0.95, 0.8, 0.75)], [1.0, Color(1.0, 0.7, 0.3, 0.0)]])})
	var flame := Vfx.ramp([[0.0, Color(1.0, 0.8, 0.4, 0.0)], [0.15, Color(1.0, 0.72, 0.28, 0.7)], [0.45, Color(1.0, 0.42, 0.08, 0.65)],
		[0.8, Color(0.75, 0.15, 0.02, 0.4)], [1.0, Color(0.3, 0.04, 0.0, 0.0)]])
	if hot:
		flame = Vfx.ramp([[0.0, Color(1.0, 0.9, 0.6, 0.0)], [0.15, Color(1.0, 0.85, 0.5, 0.75)], [0.45, Color(1.0, 0.55, 0.15, 0.7)],
			[0.8, Color(0.9, 0.25, 0.03, 0.45)], [1.0, Color(0.4, 0.05, 0.0, 0.0)]])
	Vfx.emitter(root, {"tex": Vfx.tex("flame"), "amount": 26 if hot else 22, "life": 0.5, "size": Vector2(0.075, 0.12),
		"shape": "sphere", "radius": 0.03 if hot else 0.022, "dir": Vector3.UP, "spread": 20.0 if hot else 12.0,
		"vel": Vector2(0.08, 0.22), "gravity": Vector3(0, 0.35, 0), "scale": Vector2(0.7, 1.3),
		"scale_curve": Vfx.curve([[0, 0.5], [0.25, 1.0], [1, 0.1]]), "colors": flame, "local": true, "spin": 40.0, "pos": base})
	Vfx.emitter(root, {"tex": Vfx.tex("spark"), "amount": 10, "life": 0.8, "size": Vector2(0.012, 0.012), "shape": "sphere",
		"radius": 0.03, "dir": Vector3.UP, "spread": 35.0, "vel": Vector2(0.06, 0.24), "gravity": Vector3(0, 0.12, 0),
		"scale": Vector2(0.6, 1.4), "local": true, "pos": base,
		"colors": Vfx.ramp([[0.0, Color(1.0, 0.85, 0.45, 1.0)], [0.6, Color(1.0, 0.45, 0.12, 0.8)], [1.0, Color(1.0, 0.2, 0.05, 0.0)]])})
	Vfx.emitter(root, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 4, "life": 0.8, "size": Vector2(0.07, 0.07),
		"shape": "sphere", "radius": 0.015, "dir": Vector3.UP, "spread": 10.0, "vel": Vector2(0.06, 0.12), "scale": Vector2(0.8, 1.6),
		"local": true, "pos": base + Vector3(0, 0.08, 0),
		"colors": Vfx.ramp([[0.0, Color(0.2, 0.15, 0.12, 0.0)], [0.3, Color(0.2, 0.15, 0.12, 0.3)], [1.0, Color(0.2, 0.18, 0.16, 0.0)]])})
	var light := Vfx.glow(root, Color(1.0, 0.55, 0.2) if not hot else Color(1.0, 0.7, 0.4), 1.0 if hot else 0.8, 2.0, -0.05, 0.45)
	light.fade_in = 0.1
	return root


## Vatic's teleport hand: a clenched fist wrapped in creeping purple shadow (no device).
static func shadow_fist() -> Node3D:
	var root := Node3D.new()
	Vfx.emitter(root, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 22, "life": 0.8, "size": Vector2(0.12, 0.12),
		"shape": "sphere", "radius": 0.055, "dir": Vector3.UP, "spread": 60.0, "vel": Vector2(0.02, 0.1), "spin": 60.0,
		"scale": Vector2(0.7, 1.5), "scale_curve": Vfx.curve([[0, 0.5], [0.3, 1.0], [1, 0.3]]), "local": true,
		"colors": Vfx.ramp([[0.0, Color(0.1, 0.02, 0.16, 0.0)], [0.25, Color(0.13, 0.03, 0.2, 0.75)], [1.0, Color(0.05, 0.0, 0.08, 0.0)]])})
	Vfx.emitter(root, {"tex": Vfx.tex("soft"), "amount": 10, "life": 0.6, "size": Vector2(0.05, 0.05), "shape": "sphere",
		"radius": 0.06, "vel": Vector2(0.0, 0.05), "scale": Vector2(0.6, 1.2), "local": true,
		"colors": Vfx.ramp([[0.0, Color(0.6, 0.25, 1.0, 0.0)], [0.4, Color(0.65, 0.3, 1.0, 0.8)], [1.0, Color(0.4, 0.1, 0.8, 0.0)]])})
	Vfx.glow(root, Color(0.55, 0.25, 1.0), 0.6, 1.4, 0.0, 0.25)
	return root


## Aria's smoke, Jett style: a small swirl of cloud cupped in the palm, thrown with a flick.
static func cloud_wisp() -> Node3D:
	var root := Node3D.new()
	root.set_meta("open_hand", true)
	Vfx.emitter(root, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 20, "life": 0.9, "size": Vector2(0.08, 0.08),
		"shape": "sphere", "radius": 0.04, "dir": Vector3.UP, "spread": 70.0, "vel": Vector2(0.02, 0.08), "spin": 90.0,
		"scale": Vector2(0.8, 1.5), "scale_curve": Vfx.curve([[0, 0.4], [0.3, 1.0], [1, 0.5]]), "local": true,
		"pos": Vector3(0, -0.06, 0),
		"colors": Vfx.ramp([[0.0, Color(0.92, 0.95, 1.0, 0.0)], [0.25, Color(0.92, 0.95, 1.0, 0.85)], [1.0, Color(0.85, 0.9, 1.0, 0.0)]])})
	Vfx.emitter(root, {"tex": Vfx.tex("soft"), "amount": 6, "life": 0.5, "size": Vector2(0.06, 0.06), "shape": "sphere",
		"radius": 0.03, "local": true, "pos": Vector3(0, -0.06, 0), "vel": Vector2(0.0, 0.03),
		"colors": Vfx.ramp([[0.0, Color(0.7, 0.9, 1.0, 0.0)], [0.4, Color(0.75, 0.92, 1.0, 0.6)], [1.0, Color(0.7, 0.9, 1.0, 0.0)]])})
	return root


## Major's Molotov: a green glass bottle, half full, with a rag stuffed in the neck and burning.
static func molotov(scale := 1.0) -> Node3D:
	var root := Node3D.new()
	var glass := metal(Color(0.06, 0.16, 0.07, 0.72), 0.1, 0.06)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.rim_enabled = true
	glass.rim = 0.7
	var fuel := metal(Color(0.62, 0.34, 0.07), 0.0, 0.25)
	fuel.emission_enabled = true
	fuel.emission = Color(0.35, 0.15, 0.02)
	var cloth := metal(Color(0.72, 0.66, 0.54), 0.0, 0.95)
	var label := metal(Color(0.55, 0.47, 0.33), 0.0, 0.9)
	part(root, cyl(0.0275, 0.0275, 0.052, 16), fuel, Vector3(0, -0.032, 0))
	part(root, cyl(0.031, 0.031, 0.092, 18), glass, Vector3(0, -0.015, 0))
	part(root, cyl(0.012, 0.031, 0.032, 18), glass, Vector3(0, 0.047, 0))
	part(root, cyl(0.0115, 0.012, 0.034, 14), glass, Vector3(0, 0.08, 0))
	part(root, cyl(0.0145, 0.0145, 0.007, 14), glass, Vector3(0, 0.095, 0))
	part(root, cyl(0.0316, 0.0316, 0.034, 18), label, Vector3(0, -0.012, 0))
	part(root, cyl(0.0092, 0.0088, 0.05, 8), cloth, Vector3(0, 0.088, 0))
	part(root, cyl(0.005, 0.0105, 0.03, 7), cloth, Vector3(0.007, 0.122, 0.003), Vector3(8, 0, -24))
	part(root, cyl(0.003, 0.008, 0.04, 6), cloth, Vector3(-0.016, 0.094, 0.006), Vector3(0, 0, 148))
	var tip := Vector3(0.012, 0.135, 0.003)
	Vfx.emitter(root, {"tex": Vfx.tex("flame"), "amount": 14, "life": 0.38, "size": Vector2(0.05, 0.085), "shape": "sphere", "radius": 0.007,
		"dir": Vector3.UP, "spread": 10.0, "vel": Vector2(0.08, 0.2), "gravity": Vector3(0, 0.3, 0), "scale": Vector2(0.6, 1.2),
		"scale_curve": Vfx.curve([[0, 0.5], [0.25, 1.0], [1, 0.1]]), "local": true, "spin": 40.0, "pos": tip,
		"colors": Vfx.ramp([[0.0, Color(1.0, 0.85, 0.5, 0.0)], [0.15, Color(1.0, 0.78, 0.35, 0.8)], [0.5, Color(1.0, 0.42, 0.08, 0.7)], [1.0, Color(0.3, 0.04, 0.0, 0.0)]])})
	Vfx.emitter(root, {"tex": Vfx.tex("spark"), "amount": 5, "life": 0.6, "size": Vector2(0.008, 0.008), "shape": "sphere", "radius": 0.01,
		"dir": Vector3.UP, "spread": 35.0, "vel": Vector2(0.08, 0.26), "scale": Vector2(0.6, 1.4), "local": true, "pos": tip,
		"colors": Vfx.ramp([[0.0, Color(1.0, 0.85, 0.45, 1.0)], [1.0, Color(1.0, 0.25, 0.05, 0.0)]])})
	Vfx.glow(root, Color(1.0, 0.55, 0.2), 0.6, 1.6, 0.12, 0.4)
	root.scale = Vector3.ONE * scale
	return root


## Major's Stun Grenade: a stubby flashbang canister — dark body, vented top, an electric-blue
## band, the spoon (lever) down one side and the pull ring on top. Origin at the canister's centre.
static func stun_grenade(scale := 1.0) -> Node3D:
	var root := Node3D.new()
	var body := metal(Color(0.2, 0.22, 0.25), 0.7, 0.38)
	var steel := metal(Color(0.62, 0.65, 0.7), 0.9, 0.25)
	var blue := Color(0.45, 0.8, 1.0)
	part(root, cyl(0.036, 0.036, 0.1, 14), body)
	for y in [-0.03, 0.03]:
		part(root, cyl(0.0375, 0.0375, 0.008, 14), steel, Vector3(0, y, 0))
	part(root, cyl(0.0378, 0.0378, 0.016, 14), glow_mat(blue), Vector3(0, 0.0, 0))
	part(root, cyl(0.026, 0.034, 0.022, 12), steel, Vector3(0, 0.061, 0))
	part(root, box(Vector3(0.012, 0.1, 0.006)), steel, Vector3(0.039, 0.025, 0), Vector3(0, 0, -6))
	part(root, torus(0.012, 0.017), steel, Vector3(-0.016, 0.082, 0), Vector3(90, 0, 0))
	root.scale = Vector3.ONE * scale
	root.set_meta("band_color", blue)
	return root


## Scout's Seeker before it flies: a stubby missile with a glass nose and four fins.
static func seeker_missile() -> Node3D:
	var root := Node3D.new()
	var shell := metal(Color(0.24, 0.27, 0.24), 0.6, 0.4)
	var dark := metal(Color(0.09, 0.1, 0.11), 0.7, 0.4)
	part(root, cyl(0.032, 0.032, 0.12, 14), shell)
	part(root, cyl(0.014, 0.032, 0.03, 14), dark, Vector3(0, 0.075, 0))
	part(root, ball(0.017), glow_mat(Color(1.0, 0.32, 0.22)), Vector3(0, 0.09, 0))
	part(root, cyl(0.0335, 0.0335, 0.012, 14), glow_mat(Color(1.0, 0.45, 0.2)), Vector3(0, 0.035, 0))
	part(root, cyl(0.024, 0.02, 0.022, 12), dark, Vector3(0, -0.07, 0))
	for k in 4:
		var fin := part(root, box(Vector3(0.034, 0.045, 0.005)), dark)
		var turn := Basis(Vector3.UP, TAU * (k + 0.5) / 4.0)
		fin.transform = Transform3D(turn, turn * Vector3(0.044, -0.048, 0))
	return root


## A ball of light over the open palm: Shifa's Healing Orb, or (dark) the dread Vatic is about to send.
static func hand_orb(col: Color, dark := false) -> Node3D:
	var root := Node3D.new()
	root.set_meta("open_hand", true)
	var at := Vector3(0, -0.02, 0)
	part(root, ball(0.034), glow_mat(Color(0.06, 0.01, 0.1) if dark else col.lerp(Color.WHITE, 0.55), 0.95), at)
	part(root, ball(0.046), glow_mat(col, 0.35, true), at)
	Vfx.emitter(root, {"tex": Vfx.tex("smoke" if dark else "soft"), "additive": not dark, "amount": 16, "life": 0.8, "size": Vector2(0.075, 0.075) if dark else Vector2(0.03, 0.03),
		"shape": "sphere", "radius": 0.05, "dir": Vector3.UP, "spread": 60.0, "vel": Vector2(0.02, 0.09), "spin": 60.0, "scale": Vector2(0.7, 1.4), "local": true, "pos": at,
		"colors": Vfx.ramp([[0.0, Color(col, 0.0)], [0.3, Color(col.darkened(0.6), 0.6) if dark else Color(col, 0.8)], [1.0, Color(col, 0.0)]])})
	Vfx.glow(root, col, 0.7, 1.6, 0.0, 0.3)
	return root


## Tremor's wall charges: a squat drum with three claws and a lit face.
static func wall_charge(col: Color) -> Node3D:
	var root := Node3D.new()
	var steel := metal(Color(0.34, 0.33, 0.31), 0.8, 0.38)
	var dark := metal(Color(0.1, 0.1, 0.1), 0.6, 0.5)
	part(root, cyl(0.05, 0.05, 0.055, 16), dark)
	for y in [-0.026, 0.026]:
		part(root, cyl(0.054, 0.054, 0.009, 16), steel, Vector3(0, y, 0))
	part(root, cyl(0.051, 0.051, 0.012, 16), glow_mat(col))
	part(root, cyl(0.03, 0.036, 0.016, 14), steel, Vector3(0, 0.038, 0))
	part(root, cyl(0.02, 0.02, 0.008, 12), glow_mat(col), Vector3(0, 0.048, 0))
	for k in 3:
		var turn := Basis(Vector3.UP, TAU * k / 3.0)
		var claw := part(root, box(Vector3(0.013, 0.07, 0.016)), steel)
		claw.transform = Transform3D(turn * Basis(Vector3.BACK, 0.25), turn * Vector3(0.055, 0.03, 0))
	return root


## Tremor's Fault Spike; `big`: glowing hot, for Rolling Thunder.
static func fault_spike(big := false) -> Node3D:
	var root := Node3D.new()
	var steel := metal(Color(0.42, 0.4, 0.37), 0.85, 0.32)
	var grip := metal(Color(0.12, 0.1, 0.09), 0.1, 0.8)
	var hot := glow_mat(Color(1.0, 0.45, 0.12))
	part(root, cyl(0.017, 0.017, 0.11, 10), grip)
	part(root, cyl(0.036, 0.03, 0.03, 8), steel, Vector3(0, 0.068, 0))
	part(root, cyl(0.026, 0.026, 0.008, 8), hot, Vector3(0, 0.086, 0))
	part(root, cyl(0.034, 0.024, 0.02, 6), steel, Vector3(0, -0.064, 0))
	part(root, cyl(0.028, 0.002, 0.15, 6), steel, Vector3(0, -0.148, 0))
	part(root, cyl(0.0305, 0.026, 0.012, 6), hot, Vector3(0, -0.084, 0))
	if big:
		for k in 3:
			var turn := Basis(Vector3.UP, TAU * k / 3.0)
			var rib := part(root, box(Vector3(0.006, 0.11, 0.006)), hot)
			rib.transform = Transform3D(turn * Basis(Vector3.BACK, -0.19), turn * Vector3(0.02, -0.14, 0))
		Vfx.emitter(root, {"tex": Vfx.tex("spark"), "amount": 12, "life": 0.6, "size": Vector2(0.012, 0.012), "shape": "sphere", "radius": 0.04,
			"dir": Vector3.UP, "spread": 60.0, "vel": Vector2(0.05, 0.25), "scale": Vector2(0.6, 1.4), "local": true, "pos": Vector3(0, -0.1, 0),
			"colors": Vfx.ramp([[0.0, Color(1.0, 0.8, 0.4, 1.0)], [1.0, Color(1.0, 0.25, 0.05, 0.0)]])})
		Vfx.glow(root, Color(1.0, 0.5, 0.15), 0.8, 1.8, 0.0, 0.35)
	return root
