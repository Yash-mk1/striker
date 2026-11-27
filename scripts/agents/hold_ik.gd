class_name HoldIK
extends SkeletonModifier3D
## Third-person gun holding for the soldier body. Runs after the animation each frame:
##  1. places the gun in front of the chest (follows the torso, so crouching/running move it),
##  2. bends each arm with two-bone IK so the hands sit on the gun's GripR / GripL markers.
## Rifles: right hand on the grip, left hand on the handguard. Pistols: both hands together,
## arms out in front. Knife: right hand only.

var gun: Node3D
var model_root: Node3D       # the character root (feet at origin, faces +Z)
var kind := "rifle"          # rifle | pistol | knife

const CHEST := "CC_Base_Spine02"
# Where the gun's origin (trigger hand) sits, in skeleton space at the rest pose (model faces +Z,
# the character's right is -X).
const HOLD := {
	"rifle": Vector3(-0.09, 1.30, 0.17),
	"pistol": Vector3(-0.03, 1.33, 0.36),
	"knife": Vector3(-0.17, 1.12, 0.28),
}
const ARMS := {
	"R": ["CC_Base_R_Upperarm", "CC_Base_R_Forearm", "CC_Base_R_Hand", Vector3(-0.45, -0.85, -0.15)],
	"L": ["CC_Base_L_Upperarm", "CC_Base_L_Forearm", "CC_Base_L_Hand", Vector3(0.45, -0.85, -0.15)],
}
var _offset := Transform3D.IDENTITY
var _offset_kind := ""


func set_gun(g: Node3D, k: String, root: Node3D = null) -> void:
	gun = g
	if root:
		model_root = root
	kind = k
	_offset_kind = ""


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or gun == null or not is_instance_valid(gun):
		return
	var chest := sk.find_bone(CHEST)
	if chest < 0:
		return
	if _offset_kind != kind:
		# HOLD is in character space (feet at 0); convert into skeleton space, which the
		# imported model offsets and scales.
		var model_xf := Transform3D(Basis(Vector3.UP, PI), HOLD.get(kind, HOLD.rifle))   # barrel forward (+Z)
		var rel := Transform3D.IDENTITY
		if model_root and is_instance_valid(model_root) and sk.is_inside_tree():
			rel = model_root.global_transform.affine_inverse() * sk.global_transform
		var rest_xf := rel.affine_inverse() * model_xf
		rest_xf.basis = rest_xf.basis.orthonormalized()
		_offset = rest_xf
		_offset_kind = kind
	# The gun follows the chest's movement (crouch, bob) but stays level: idle and run
	# animations lean the torso, which would otherwise point the barrel at the floor.
	var drift := sk.get_bone_global_pose(chest).origin - sk.get_bone_global_rest(chest).origin
	var gun_xf := Transform3D(_offset.basis, _offset.origin + drift)
	gun.transform = gun_xf
	var gr := gun.find_child("GripR", true, false) as Node3D
	var gl := gun.find_child("GripL", true, false) as Node3D
	if gr:
		# Wrist sits a little behind and below the grip point.
		_solve(sk, "R", gun_xf * (gr.position + Vector3(0, -0.025, 0.065)))
	if gl and kind != "knife":
		var extra := Vector3(0, -0.05, 0.035) if kind == "rifle" else Vector3(0.0, -0.045, 0.06)
		var want := gun_xf * (gl.position + extra)
		if gr:
			want = _reachable(sk, "L", gun_xf * (gr.position + Vector3(0, -0.04, -0.1)), want)
		_solve(sk, "L", want)


## The support hand slides back along the gun (handguard -> magwell) when the arm
## can't reach the front grip, instead of hovering in the air.
func _reachable(sk: Skeleton3D, side: String, back: Vector3, front: Vector3) -> Vector3:
	var a: Array = ARMS[side]
	var ua := sk.find_bone(a[0])
	var fa := sk.find_bone(a[1])
	var hd := sk.find_bone(a[2])
	if ua < 0 or fa < 0 or hd < 0:
		return front
	var sh := sk.get_bone_global_pose(ua).origin
	var reach := sk.get_bone_global_rest(ua).origin.distance_to(sk.get_bone_global_rest(fa).origin) \
		+ sk.get_bone_global_rest(fa).origin.distance_to(sk.get_bone_global_rest(hd).origin) - 0.015
	if sh.distance_to(front) <= reach:
		return front
	var lo := 0.0
	var hi := 1.0
	for i in 12:
		var mid := (lo + hi) * 0.5
		if sh.distance_to(back.lerp(front, mid)) <= reach:
			lo = mid
		else:
			hi = mid
	return back.lerp(front, lo)


func _solve(sk: Skeleton3D, side: String, target: Vector3) -> void:
	var a: Array = ARMS[side]
	var ua := sk.find_bone(a[0])
	var fa := sk.find_bone(a[1])
	var hd := sk.find_bone(a[2])
	if ua < 0 or fa < 0 or hd < 0:
		return
	var s := sk.get_bone_global_pose(ua)
	var e := sk.get_bone_global_pose(fa).origin
	var w := sk.get_bone_global_pose(hd).origin
	var l1 := s.origin.distance_to(e)
	var l2 := e.distance_to(w)
	var d := target - s.origin
	var dist := clampf(d.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var dirn := d.normalized()
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - along * along, 0.0))
	var pole: Vector3 = a[3]
	pole = (pole - dirn * pole.dot(dirn)).normalized()
	var elbow := s.origin + dirn * along + pole * h
	# Upper arm: swing so it points at the new elbow.
	var q1 := Quaternion((e - s.origin).normalized(), (elbow - s.origin).normalized())
	sk.set_bone_global_pose(ua, Transform3D(Basis(q1) * s.basis, s.origin))
	# Forearm: swing so the wrist lands on the target.
	var f := sk.get_bone_global_pose(fa)
	var w2 := sk.get_bone_global_pose(hd).origin
	var end := s.origin + dirn * dist
	var q2 := Quaternion((w2 - f.origin).normalized(), (end - f.origin).normalized())
	sk.set_bone_global_pose(fa, Transform3D(Basis(q2) * f.basis, f.origin))
