class_name ModelFactory
extends RefCounted
## Loads generated/imported models, with a simple primitive fallback so the
## game still runs if a model file is missing.

const WEAPON_DIR := "res://models/weapons/"


static func weapon_model(model_name: String) -> Node3D:
	var path := WEAPON_DIR + model_name + ".glb"
	if model_name != "" and ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		var inst := scene.instantiate() as Node3D
		_no_shadows(inst)
		return inst
	return _fallback_weapon()


## A weapon's model with its attachments (assault rifles and SMGs get the reflex sight).
static func weapon_for(def: Dictionary) -> Node3D:
	var m := weapon_model(def.get("model", ""))
	var rx: Dictionary = def.get("reflex", {})
	if rx.is_empty():
		return m
	for n in rx.get("hide", []):
		var part := m.find_child(n, true, false) as Node3D
		if part:
			part.visible = false
	var sight := reflex_sight()
	var p: Array = rx.get("pos", [0, 0.09, -0.05])
	sight.position = Vector3(p[0], p[1], p[2])
	m.add_child(sight)
	# Aim through the middle of the sight window.
	var mk := m.find_child("Sight", true, false) as Node3D
	if mk == null:
		mk = Marker3D.new()
		mk.name = "Sight"
		m.add_child(mk)
	mk.position = Vector3(0, sight.position.y + REFLEX_WINDOW_Y, 0)
	return m


## Original open reflex sight: low base with a side dial, square hood frame, tinted glass.
const REFLEX_WINDOW_Y := 0.031   # window centre height above the sight's base
static var _reflex_cache: Dictionary = {}


static func reflex_sight() -> Node3D:
	if _reflex_cache.is_empty():
		var body := StandardMaterial3D.new()
		body.albedo_color = Color(0.09, 0.09, 0.1)
		body.metallic = 0.4
		body.roughness = 0.45
		var glass := StandardMaterial3D.new()
		glass.albedo_color = Color(0.55, 0.75, 0.8, 0.22)
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.metallic = 0.6
		glass.roughness = 0.05
		glass.cull_mode = BaseMaterial3D.CULL_DISABLED
		var dial := StandardMaterial3D.new()
		dial.albedo_color = Color(0.14, 0.14, 0.15)
		_reflex_cache = {"body": body, "glass": glass, "dial": dial}
	var root := Node3D.new()
	root.name = "ReflexSight"
	var add := func(mesh: Mesh, mat: Material, pos: Vector3, rot := Vector3.ZERO):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = pos
		mi.rotation = rot
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	var box := func(sx: float, sy: float, sz: float) -> BoxMesh:
		var b := BoxMesh.new()
		b.size = Vector3(sx, sy, sz)
		return b
	var mat_b: Material = _reflex_cache.body
	add.call(box.call(0.030, 0.008, 0.050), mat_b, Vector3(0, 0.004, 0.004))       # rail clamp
	add.call(box.call(0.034, 0.012, 0.072), mat_b, Vector3(0, 0.014, 0.0))         # base
	add.call(box.call(0.028, 0.006, 0.030), mat_b, Vector3(0, 0.023, 0.020))       # rear deck
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.012
	cyl.bottom_radius = 0.013
	cyl.height = 0.008
	cyl.radial_segments = 20
	add.call(cyl, _reflex_cache.dial, Vector3(0.0, 0.024, 0.006))                 # brightness dial
	var knob := CylinderMesh.new()
	knob.top_radius = 0.005
	knob.bottom_radius = 0.005
	knob.height = 0.006
	knob.radial_segments = 12
	add.call(knob, _reflex_cache.dial, Vector3(0.019, 0.014, 0.018), Vector3(0, 0, PI * 0.5))   # side knob
	# Hood: a square frame standing at the front, slightly leaning back.
	var lean := Vector3(-0.08, 0, 0)
	var hz := -0.026
	add.call(box.call(0.044, 0.005, 0.009), mat_b, Vector3(0, 0.0455, hz), lean)   # top bar
	add.call(box.call(0.005, 0.027, 0.009), mat_b, Vector3(-0.0195, 0.0315, hz), lean)
	add.call(box.call(0.005, 0.027, 0.009), mat_b, Vector3(0.0195, 0.0315, hz), lean)
	var q := QuadMesh.new()
	q.size = Vector2(0.034, 0.025)
	add.call(q, _reflex_cache.glass, Vector3(0, REFLEX_WINDOW_Y, hz), lean)
	return root


static func load_scene(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var scene: PackedScene = load(path)
		return scene.instantiate() as Node3D
	return null


static func _no_shadows(n: Node) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadows(c)


static func _fallback_weapon() -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.05, 0.08, 0.4)
	body.mesh = bm
	body.position = Vector3(0, 0, -0.15)
	root.add_child(body)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.02, -0.36)
	root.add_child(muzzle)
	_no_shadows(root)
	return root
