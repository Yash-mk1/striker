class_name Perch
extends RefCounted
## Raised platforms (rooftop ledges, stacked crates) that Vatic's Foresight and Deon's Zap Rift can land on.
## Nobody can climb them by walking: a teleport is the way up. They are ordinary solid boxes (bullets stop on
## them) tagged "perch", which is what lets the teleport accept a landing spot above floor height.

const GROUP := "perch"


static func make(parent: Node3D, center_xz: Vector2, size: Vector3, rot_y := 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Perch"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = Vector3(center_xz.x, size.y * 0.5, center_xz.y)
	body.rotation.y = rot_y
	body.set_meta("perch", true)
	body.set_meta("penetrable", false)
	body.add_to_group(GROUP)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	mi.name = "PerchBody"
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.32, 0.36)
	mat.roughness = 0.8
	mat.metallic = 0.2
	mi.material_override = mat
	body.add_child(mi)
	# A glowing lip round the top so the ledge reads as "something you can stand on".
	var lip := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(size.x + 0.08, 0.08, size.z + 0.08)
	lip.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(0.55, 0.85, 1.0)
	lip.material_override = lmat
	lip.position.y = size.y * 0.5
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(lip)
	parent.add_child(body)
	return body


## High cover blocks (crates and boxes from 1.5 m to 3 m tall, with a top big enough to stand on)
## also take a teleport: tagged like a perch, with the same glowing lip so you can tell from below.
const COVER_MIN_H := 1.5
const COVER_MAX_H := 3.0
const COVER_MIN_TOP := 1.4


static func cover_is_perch(size: Vector3) -> bool:
	return size.y >= COVER_MIN_H and size.y <= COVER_MAX_H and minf(size.x, size.z) >= COVER_MIN_TOP


static func tag(body: StaticBody3D, size: Vector3) -> void:
	body.set_meta("perch", true)
	body.add_to_group(GROUP)
	var lip := MeshInstance3D.new()
	lip.name = "PerchLip"
	var lm := BoxMesh.new()
	lm.size = Vector3(size.x + 0.06, 0.06, size.z + 0.06)
	lip.mesh = lm
	var lmat := StandardMaterial3D.new()
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lmat.albedo_color = Color(0.55, 0.85, 1.0)
	lip.material_override = lmat
	lip.position.y = size.y * 0.5
	lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(lip)


## Top-centre of every perch in the tree.
static func tops(tree: SceneTree) -> Array:
	var out: Array = []
	for n in tree.get_nodes_in_group(GROUP):
		if n is Node3D and is_instance_valid(n):
			var b := n as Node3D
			var half := 0.0
			for c in b.get_children():
				if c is CollisionShape3D and (c as CollisionShape3D).shape is BoxShape3D:
					half = ((c as CollisionShape3D).shape as BoxShape3D).size.y * 0.5
			out.append(b.global_position + Vector3(0, half + 0.05, 0))
	return out
