class_name ModelFactory
extends RefCounted
## Loads generated/imported models, with a simple primitive fallback so the
## game still runs if a model file is missing.

const WEAPON_DIR := "res://models/weapons/"


## Merged gun models are built once. A cached entry is a lean snapshot (the merged mesh plus the marker
## transforms); every gun built from it shares the mesh and materials.
static var _merged: Dictionary = {}


static func weapon_model(model_name: String, merge := true) -> Node3D:
	var path := WEAPON_DIR + model_name + ".glb"
	if model_name != "" and ResourceLoader.exists(path):
		if merge and _merged.has(path):
			return _from_snapshot(_merged[path])
		var scene: PackedScene = load(path)
		var inst := scene.instantiate() as Node3D
		_no_shadows(inst)
		_tame_materials(inst)
		if merge:
			MeshMerge.merge(inst)     # one draw call per material instead of one per part
			_remember(path, inst)
		return inst
	return _fallback_weapon()


## Scanned PBR guns carry full metal maps; left alone they mirror the sky and wash out to pale lavender.
## Pull the metal back so the albedo (paint, steel, wear) carries the look and the metal still reads as metal.
const GUN_METAL := 0.55
const GUN_ALBEDO := 0.9


static func _tame_materials(root: Node) -> void:
	var seen := {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := (n as MeshInstance3D).mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var m := mesh.surface_get_material(i) as StandardMaterial3D
			# Once per material, ever: the material is shared by every copy of the gun, and taming it on each
			# build made guns 10% darker every time one was drawn, until they were black.
			if m == null or seen.has(m) or m.has_meta("tamed"):
				continue
			seen[m] = true
			m.set_meta("tamed", true)
			m.metallic = GUN_METAL
			m.albedo_color = Color(m.albedo_color.r * GUN_ALBEDO, m.albedo_color.g * GUN_ALBEDO, m.albedo_color.b * GUN_ALBEDO, m.albedo_color.a)
			m.roughness = 1.0
			m.metallic_specular = 0.5


## Builds every gun model's merged copy, one per frame, so no match has to do it mid-game.
static func prewarm(tree: SceneTree) -> void:
	for id in GameData.weapons:
		weapon_for(GameData.weapon(id)).free()
		await tree.process_frame


## A weapon's model with its attachments (a gun whose reflex entry has a pos gets the reflex sight added).
## "optic": the gun's own modelled sight (tools/props/make_sights.py), clipped on its rail; you aim through its middle.
static func weapon_for(def: Dictionary) -> Node3D:
	var m := _weapon_for(def)
	m.set_meta("gun_id", str(def.get("id", "")))         # which fitted hands belong to it (ViewArms, HoldIK)
	return m


static func _weapon_for(def: Dictionary) -> Node3D:
	var op: Dictionary = def.get("optic", {})
	if not op.is_empty() and ResourceLoader.exists(WEAPON_DIR + str(op.model) + ".glb"):
		var okey := "%s+%s" % [def.get("model", ""), op.model]
		if _merged.has(okey):
			return _from_snapshot(_merged[okey])
		var gun := weapon_model(def.get("model", ""), false)
		var sg := (load(WEAPON_DIR + str(op.model) + ".glb") as PackedScene).instantiate() as Node3D
		_no_shadows(sg)
		sg.name = "Optic"
		sg.position = Vector3(op.pos[0], op.pos[1], op.pos[2])
		gun.add_child(sg)
		var smk := gun.find_child("Sight", true, false) as Node3D
		if smk == null:
			smk = Marker3D.new()
			smk.name = "Sight"
			gun.add_child(smk)
		smk.position = sg.position
		MeshMerge.merge(gun)
		_remember(okey, gun)
		return gun
	var rx: Dictionary = def.get("reflex", {})
	# "builtin": the model carries its own optic, so only the HUD sight view applies (no attachment is added).
	var builtin := bool(rx.get("builtin", false))
	var key := "%s|%s" % [def.get("model", ""), JSON.stringify(rx)]
	if not rx.is_empty() and not builtin and _merged.has(key):
		return _from_snapshot(_merged[key])
	var m := weapon_model(def.get("model", ""), rx.is_empty() or builtin)
	if rx.is_empty() or builtin:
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
	MeshMerge.merge(m)      # after the named parts were hidden and the sight added
	_remember(key, m)
	return m


const _MARKERS := ["Muzzle", "GripR", "GripL", "Mag", "Sight"]


## Records a merged model as {name, meshes: [[mesh, transform]], markers: {name: transform}}.
static func _remember(key: String, m: Node3D) -> void:
	var meshes: Array = []
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		var mi3 := mi as MeshInstance3D
		if mi3.mesh == null or not mi3.visible:
			continue
		meshes.append([mi3.mesh, _relative(mi3, m), mi3.cast_shadow])     # wherever it hangs in the model
	var markers := {}
	for mk in _MARKERS:
		var node := m.find_child(mk, true, false) as Node3D
		if node:
			markers[mk] = _relative(node, m)
	_merged[key] = {"name": m.name, "meshes": meshes, "markers": markers}


static func _relative(n: Node3D, root: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != root and p is Node3D:
		xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


static func _from_snapshot(snap: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = snap.name
	for e in snap.meshes:
		var mi := MeshInstance3D.new()
		mi.name = "Merged"
		mi.mesh = e[0]
		mi.transform = e[1]
		mi.cast_shadow = e[2]
		root.add_child(mi)
	for mk in snap.markers:
		var node := Marker3D.new()
		node.name = mk
		node.transform = snap.markers[mk]
		root.add_child(node)
	return root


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
