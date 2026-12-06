class_name LockFx
extends RefCounted
## Visual effects that go with each agent's lock-in pose in the agent-select stage: fire in Blaze's
## hand, thrusters under Aria, Shifa's ice shell, Scout's two drones, Vatic's dark wisps and the
## shockwaves behind Tremor's fist slam. Everything here is parented to the pad's slot (or a hand
## bone) so it disappears with the line-up. Visual only.

const ACCENT_DEFAULT := Color(0.8, 0.9, 1.0)


## Builds the effect for `agent_id`. Returns {"nodes": [...], "float": bool} for the stage.
static func spawn(agent_id: String, body: Node3D, slot: Node3D, skel: Skeleton3D, accent: Color) -> Dictionary:
	var out := {"float": false, "drones": [], "follow": []}
	match agent_id:
		"blaze": out["follow"] = [_blaze(slot, skel, accent)]
		"aria":
			_aria(slot, accent)
			out["float"] = true
		"major": _major(slot, accent)
		"shifa": _shifa(slot, accent)
		"scout": out["drones"] = _scout(slot, accent)
		"vatic": out["follow"] = [_vatic(slot, skel, accent)]
		"deon": _deon(slot, accent)
		"tremor": _tremor(slot, accent)
	return out


## Small rising glints around the pad (kept small and few: bloom turns big additive quads to white).
static func _sparks(parent: Node3D, radius: float, color: Color, n: int) -> void:
	Vfx.emitter(parent, {"tex": Vfx.tex("spark"), "amount": n, "life": 1.8, "size": Vector2(0.1, 0.1), "one_shot": false,
		"shape": "disc", "radius": radius, "dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.3, 0.9),
		"scale": Vector2(0.6, 1.4),
		"colors": Vfx.ramp([[0.0, Color(color, 0.0)], [0.25, Color(color, 0.75)], [1.0, Color(color, 0.0)]]), "pos": Vector3(0, 0.1, 0)})


## A node that sits on `bone` of `skel`. It lives under `slot`, not under the skeleton (particles and
## lights parented into a skinned rig render as blocks), and the stage moves it to the bone every frame.
static func _follower(slot: Node3D, skel: Skeleton3D, bone: String, offset := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	slot.add_child(n)
	var ba := BoneAttachment3D.new()      # only used to read where the bone is each frame
	ba.bone_name = bone
	skel.add_child(ba)
	n.set_meta("ba", ba)
	n.set_meta("offset", offset)
	return n


## Moves every follower to its bone (called by the stage each frame).
static func track(followers: Array) -> void:
	for n in followers:
		if not is_instance_valid(n):
			continue
		var ba := n.get_meta("ba") as Node3D
		if ba == null or not is_instance_valid(ba):
			continue
		(n as Node3D).global_position = ba.global_position + n.get_meta("offset")


static func _mat(c: Color, a: float, emit: float, metal := 0.0, rough := 0.3) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c, a)
	m.metallic = metal
	m.roughness = rough
	if a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


# --- Blaze: a flame lights in the palm ---------------------------------------------------------

static func _blaze(slot: Node3D, skel: Skeleton3D, _accent: Color) -> Node3D:
	var fire := _follower(slot, skel, "hand_r", Vector3(0, 0.03, 0))
	Vfx.emitter(fire, {"tex": Vfx.tex("flame"), "amount": 9, "life": 0.55, "size": Vector2(0.17, 0.26), "shape": "sphere", "radius": 0.04,
		"dir": Vector3.UP, "spread": 14.0, "vel": Vector2(0.1, 0.3), "scale": Vector2(0.7, 1.3), "local": false, "additive": false,
		"scale_curve": Vfx.curve([[0, 0.5], [0.3, 1.0], [1, 0.1]]),
		"colors": Vfx.ramp([[0.0, Color(1, 0.95, 0.6, 0.0)], [0.15, Color(1, 0.75, 0.3, 0.6)], [0.6, Color(1, 0.35, 0.06, 0.4)], [1.0, Color(0.5, 0.1, 0.0, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})
	Vfx.emitter(fire, {"tex": Vfx.tex("spark"), "amount": 10, "life": 1.1, "size": Vector2(0.035, 0.035), "shape": "sphere", "radius": 0.06,
		"dir": Vector3.UP, "spread": 35.0, "vel": Vector2(0.3, 0.9), "gravity": Vector3(0, 0.4, 0), "scale": Vector2(0.6, 1.4),
		"colors": Vfx.ramp([[0.0, Color(1, 0.9, 0.4, 0.0)], [0.2, Color(1, 0.7, 0.2, 1.0)], [1.0, Color(1, 0.3, 0.0, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})
	Vfx.glow(fire, Color(1.0, 0.55, 0.2), 1.1, 2.4, 0.1, 0.35)
	var core := Node3D.new()
	slot.add_child(core)
	Vfx.ground_quad(core, Vfx.tex("fire_floor"), 1.25, Color(1.0, 0.55, 0.25, 0.3), true, 0.15)
	Vfx.shock_ring(slot, 2.0, Color(1.0, 0.6, 0.25, 0.5), 0.7, 0.16)
	return fire


# --- Aria: lifts off the pad ---------------------------------------------------------------------

static func _aria(slot: Node3D, accent: Color) -> void:
	var c := accent.lerp(Color(0.4, 0.95, 1.0), 0.6)
	var thrust := Node3D.new()
	slot.add_child(thrust)
	Vfx.emitter(thrust, {"tex": Vfx.tex("soft"), "amount": 12, "life": 0.9, "size": Vector2(0.4, 0.4), "shape": "disc", "radius": 0.28,
		"dir": Vector3.DOWN, "spread": 22.0, "vel": Vector2(0.5, 1.1), "scale": Vector2(0.5, 1.0), "additive": false,
		"scale_curve": Vfx.curve([[0, 0.4], [1, 1.2]]),
		"colors": Vfx.ramp([[0.0, Color(c, 0.0)], [0.2, Color(c, 0.22)], [1.0, Color(c, 0.0)]]), "pos": Vector3(0, 0.55, 0)})
	Vfx.emitter(thrust, {"tex": Vfx.tex("spark"), "amount": 10, "life": 1.0, "size": Vector2(0.05, 0.05), "shape": "disc", "radius": 0.5,
		"dir": Vector3.UP, "spread": 10.0, "vel": Vector2(0.3, 1.0), "scale": Vector2(0.6, 1.4),
		"colors": Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.3, Color(c, 1.0)], [1.0, Color(c, 0.0)]]), "pos": Vector3(0, 0.2, 0)})
	Vfx.shock_ring(slot, 2.2, Color(c, 0.5), 0.8, 0.17)


# --- Major: a gold glint at the brow ---------------------------------------------------------------

static func _major(slot: Node3D, accent: Color) -> void:
	var gold := Color(1.0, 0.85, 0.4).lerp(accent, 0.2)
	Vfx.shock_ring(slot, 2.0, Color(gold, 0.5), 0.6, 0.16)
	var flare := Node3D.new()
	flare.position = Vector3(0.0, 1.62, 0.2)
	slot.add_child(flare)
	Vfx.emitter(flare, {"tex": Vfx.tex("spark"), "amount": 3, "life": 0.7, "size": Vector2(0.22, 0.22), "one_shot": true, "burst": 1.0,
		"shape": "point", "dir": Vector3.UP, "spread": 180.0, "vel": Vector2(0.0, 0.05), "scale": Vector2(0.8, 1.4),
		"colors": Vfx.ramp([[0.0, Color(gold, 0.0)], [0.15, Color(gold, 0.8)], [1.0, Color(gold, 0.0)]]), "pos": Vector3(0.25, 0.05, 0.25)})
	_sparks(slot, 0.9, gold, 12)


# --- Shifa: an ice shell grows around her -------------------------------------------------------------

static func _shifa(slot: Node3D, accent: Color) -> void:
	var ice := Color(0.62, 0.86, 1.0)
	Vfx.frost_patch(slot, 1.5, 6.0)
	var shell := Node3D.new()
	slot.add_child(shell)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shard_mat := _mat(ice, 0.55, 0.6, 0.1, 0.12)
	for i in 22:
		var ang := float(i) / 22.0 * TAU + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(0.42, 0.62)
		var h := rng.randf_range(0.7, 1.7) * (1.0 if i % 3 != 0 else 1.35)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = rng.randf_range(0.06, 0.12)
		cm.height = h
		cm.radial_segments = 4
		mi.mesh = cm
		mi.material_override = shard_mat
		mi.position = Vector3(cos(ang) * r, h * 0.5, sin(ang) * r)
		mi.rotation = Vector3(cos(ang) * 0.35 * -1.0 + rng.randf_range(-0.1, 0.1), rng.randf() * TAU, sin(ang) * 0.35 + rng.randf_range(-0.1, 0.1))
		mi.scale = Vector3(1, 0.01, 1)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		shell.add_child(mi)
		mi.create_tween().tween_property(mi, "scale", Vector3.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.15 + rng.randf() * 0.4)
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.62
	sm.height = 1.85
	dome.mesh = sm
	dome.material_override = _mat(ice, 0.14, 0.35, 0.0, 0.05)
	dome.position.y = 0.95
	dome.scale = Vector3.ONE * 0.2
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(dome)
	dome.create_tween().tween_property(dome, "scale", Vector3.ONE, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	Vfx.emitter(shell, {"tex": Vfx.tex("smoke"), "amount": 18, "life": 1.8, "size": Vector2(0.9, 0.9), "shape": "disc", "radius": 0.7,
		"dir": Vector3.UP, "spread": 12.0, "vel": Vector2(0.05, 0.25), "scale": Vector2(0.8, 1.4),
		"colors": Vfx.ramp([[0.0, Color(ice, 0.0)], [0.3, Color(ice, 0.28)], [1.0, Color(ice, 0.0)]]), "pos": Vector3(0, 0.1, 0)})
	Vfx.emitter(shell, {"tex": Vfx.tex("shard"), "amount": 8, "life": 1.6, "size": Vector2(0.06, 0.12), "shape": "sphere", "radius": 0.7,
		"dir": Vector3.UP, "spread": 60.0, "vel": Vector2(0.05, 0.3), "spin": 90.0, "scale": Vector2(0.6, 1.2),
		"colors": Vfx.ramp([[0.0, Color(1, 1, 1, 0.0)], [0.25, Color(ice, 0.7)], [1.0, Color(ice, 0.0)]]), "pos": Vector3(0, 1.0, 0)})
	Vfx.glow(shell, ice, 0.9, 2.6, 1.0, 0.1)
	Vfx.shock_ring(slot, 2.4, Color(ice, 0.5), 0.8, 0.16)


# --- Scout: two drones come out of the air on either side ---------------------------------------------

static func _scout(slot: Node3D, accent: Color) -> Array:
	var drones := []
	for s in [-1, 1]:
		var d := _drone(accent)
		d.position = Vector3(s * 0.2, 1.3, 0.05)
		d.scale = Vector3.ONE * 0.05
		slot.add_child(d)
		var tw := d.create_tween().set_parallel(true)
		tw.tween_property(d, "position", Vector3(s * 0.85, 1.55, 0.3), 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.25)
		tw.tween_property(d, "scale", Vector3.ONE * 1.35, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(0.25)
		var pop := Node3D.new()
		pop.position = Vector3(s * 0.85, 1.55, 0.3)
		slot.add_child(pop)
		_pop_later(pop)
		drones.append(d)
	Vfx.shock_ring(slot, 2.0, Color(accent, 0.5), 0.6, 0.16)
	return drones


static func _pop_later(parent: Node3D) -> void:
	var t := Timer.new()
	t.one_shot = true
	t.wait_time = 0.3
	parent.add_child(t)
	t.timeout.connect(func(): Vfx.flash_pop(parent, 0.7, Color(0.75, 0.95, 1.0)))
	t.start()


static func _drone(accent: Color) -> Node3D:
	var d := Node3D.new()
	var shell := _mat(Color(0.2, 0.22, 0.26), 1.0, 0.0, 0.7, 0.35)
	var body := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.1
	bm.height = 0.13
	body.mesh = bm
	body.material_override = shell
	d.add_child(body)
	var eye := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.035
	em.height = 0.07
	eye.mesh = em
	eye.material_override = _mat(Color(0.35, 0.95, 1.0), 1.0, 3.0)
	eye.position = Vector3(0, 0.005, 0.085)
	d.add_child(eye)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var arm := MeshInstance3D.new()
			var am := BoxMesh.new()
			am.size = Vector3(0.2, 0.014, 0.014)
			arm.mesh = am
			arm.material_override = shell
			arm.position = Vector3(sx * 0.1, 0.0, sz * 0.1)
			arm.rotation.y = PI * 0.25 * sx * sz
			d.add_child(arm)
			var rotor := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.085
			cm.bottom_radius = 0.085
			cm.height = 0.004
			rotor.mesh = cm
			rotor.material_override = _mat(Color(0.6, 0.9, 1.0), 0.35, 0.8)
			rotor.position = Vector3(sx * 0.18, 0.025, sz * 0.18)
			rotor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			d.add_child(rotor)
	Vfx.glow(d, Color(0.4, 0.9, 1.0), 0.5, 1.4, 0.0, 0.1)
	return d


# --- Vatic: dark wisps coil around the raised fist ----------------------------------------------------------

static func _vatic(slot: Node3D, skel: Skeleton3D, accent: Color) -> Node3D:
	var dark := Color(0.55, 0.2, 0.85).lerp(accent, 0.25)
	var aura := _follower(slot, skel, "hand_r")
	Vfx.emitter(aura, {"tex": Vfx.tex("smoke"), "amount": 10, "life": 1.3, "size": Vector2(0.38, 0.38), "shape": "sphere", "radius": 0.07,
		"dir": Vector3.UP, "spread": 70.0, "vel": Vector2(0.1, 0.45), "scale": Vector2(0.7, 1.4), "spin": 60.0, "additive": false,
		"colors": Vfx.ramp([[0.0, Color(0.12, 0.02, 0.2, 0.0)], [0.25, Color(0.25, 0.05, 0.4, 0.45)], [1.0, Color(0.05, 0.0, 0.1, 0.0)]]),
		"pos": Vector3(0, 0.08, 0)})
	Vfx.emitter(aura, {"tex": Vfx.tex("spark"), "amount": 12, "life": 1.0, "size": Vector2(0.08, 0.08), "shape": "sphere", "radius": 0.1,
		"dir": Vector3.UP, "spread": 90.0, "vel": Vector2(0.15, 0.6), "scale": Vector2(0.6, 1.4),
		"colors": Vfx.ramp([[0.0, Color(dark, 0.0)], [0.3, Color(dark.lightened(0.3), 0.7)], [1.0, Color(dark, 0.0)]]), "pos": Vector3(0, 0.08, 0)})
	Vfx.glow(aura, dark, 1.3, 2.4, 0.05, 0.25)
	var ground := Node3D.new()
	slot.add_child(ground)
	Vfx.emitter(ground, {"tex": Vfx.tex("smoke"), "amount": 14, "life": 2.0, "size": Vector2(1.2, 1.2), "shape": "disc", "radius": 0.9,
		"dir": Vector3.UP, "spread": 8.0, "vel": Vector2(0.05, 0.2), "scale": Vector2(0.8, 1.5), "additive": false,
		"colors": Vfx.ramp([[0.0, Color(0.1, 0.0, 0.16, 0.0)], [0.3, Color(0.2, 0.04, 0.32, 0.55)], [1.0, Color(0.05, 0.0, 0.1, 0.0)]]),
		"pos": Vector3(0, 0.1, 0)})
	Vfx.ground_quad(slot, Vfx.tex("ring"), 1.0, Color(dark, 0.4), true, 0.16)
	Vfx.shock_ring(slot, 2.2, Color(dark, 0.5), 0.8, 0.17)
	return aura


# --- Deon: a cool shock ring and a few sparks, he doesn't need more ------------------------------------------

static func _deon(slot: Node3D, accent: Color) -> void:
	var c := accent.lerp(Color(1.0, 0.8, 0.3), 0.3)
	Vfx.shock_ring(slot, 2.2, Color(c, 0.5), 0.7, 0.16)
	_sparks(slot, 0.8, c, 12)
	var cut := Node3D.new()
	cut.position = Vector3(0, 1.0, 0.8)
	slot.add_child(cut)
	Vfx.emitter(cut, {"tex": Vfx.tex("spark"), "amount": 2, "life": 0.5, "size": Vector2(0.4, 0.4), "one_shot": true, "burst": 1.0,
		"shape": "point", "dir": Vector3.UP, "spread": 0.0, "vel": Vector2(0.0, 0.01), "scale": Vector2(0.8, 1.2),
		"colors": Vfx.ramp([[0.0, Color(c, 0.0)], [0.2, Color(1, 1, 1, 0.8)], [1.0, Color(c, 0.0)]]), "pos": Vector3(-0.15, 0.78, -0.45)})


# --- Tremor: the ground answers every slam -------------------------------------------------------------------------

static func _tremor(slot: Node3D, accent: Color) -> void:
	Vfx.ground_quad(slot, Vfx.tex("fire_floor"), 1.35, Color(1.0, 0.5, 0.2, 0.0), true, 0.16)
	Vfx.shock_ring(slot, 2.0, Color(accent, 0.6), 0.5, 0.16)


## One slam: dust, a ring along the floor, a flash of heat.
static func tremor_impact(slot: Node3D, accent: Color) -> void:
	Vfx.shock_ring(slot, 2.6, Color(1.0, 0.65, 0.3, 0.6), 0.5, 0.17, 0.3)
	var dust := Node3D.new()
	dust.position = Vector3(0.0, 0.12, 0.0)
	slot.add_child(dust)
	Vfx.emitter(dust, {"tex": Vfx.tex("smoke"), "amount": 14, "life": 0.9, "size": Vector2(0.8, 0.8), "one_shot": true, "burst": 0.95,
		"shape": "disc", "radius": 0.5, "dir": Vector3.UP, "spread": 25.0, "vel": Vector2(0.6, 1.6), "gravity": Vector3(0, -0.8, 0),
		"scale": Vector2(0.6, 1.2), "additive": false,
		"colors": Vfx.ramp([[0.0, Color(0.7, 0.62, 0.55, 0.0)], [0.15, Color(0.7, 0.62, 0.55, 0.6)], [1.0, Color(0.5, 0.45, 0.4, 0.0)]])})
	Vfx.emitter(dust, {"tex": Vfx.tex("spark"), "amount": 16, "life": 0.7, "size": Vector2(0.08, 0.08), "one_shot": true, "burst": 1.0,
		"shape": "sphere", "radius": 0.15, "dir": Vector3.UP, "spread": 60.0, "vel": Vector2(1.2, 3.0), "gravity": Vector3(0, -6.0, 0),
		"scale": Vector2(0.6, 1.4),
		"colors": Vfx.ramp([[0.0, Color(1, 0.8, 0.4, 0.0)], [0.1, Color(1, 0.7, 0.3, 1.0)], [1.0, Color(1, 0.3, 0.1, 0.0)]]), "pos": Vector3(0, 0.9, 0.35)})
	var g := Vfx.glow(slot, Color(1.0, 0.55, 0.25), 1.8, 3.0, 1.0, 0.0, 0.5)
	g.fade_in = 0.03
	dust.get_tree().create_timer(1.6).timeout.connect(dust.queue_free)
