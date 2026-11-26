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
