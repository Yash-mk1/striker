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
	"rifle": Vector3(-0.12, 1.37, 0.24),   # stock in the right shoulder pocket
	"pistol": Vector3(-0.03, 1.38, 0.4),   # arms out in front at chest height
	"knife": Vector3(-0.17, 1.12, 0.28),
}
const ARMS := {
	"R": ["CC_Base_R_Upperarm", "CC_Base_R_Forearm", "CC_Base_R_Hand", Vector3(-0.45, -0.85, -0.15)],
	"L": ["CC_Base_L_Upperarm", "CC_Base_L_Forearm", "CC_Base_L_Hand", Vector3(0.45, -0.85, -0.15)],
}
var _offset := Transform3D.IDENTITY
# Bone indices and grip markers are looked up once (per-frame string lookups were the slowest part).
var _cache_sk: Skeleton3D
var _chest := -1
var _spine1 := -1
var _arm := {}        # side -> [upper arm, forearm, hand] bone indices
var _hand := {}       # side -> [hand, mid1, index1, pinky1]
var _fingers := {}    # side -> {finger name -> [joint bones]}
var _thumb := {}      # side -> [thumb2, thumb3]
var _gr: Node3D
var _gl: Node3D
## Radians the upper body turns back toward the aim while the legs strafe (set by the body).
var torso_twist := 0.0
var _offset_kind := ""


func _ensure_cache(sk: Skeleton3D) -> void:
	if _cache_sk == sk:
		return
	_cache_sk = sk
	_chest = sk.find_bone(CHEST)
	_spine1 = sk.find_bone("CC_Base_Spine01")
	for side in ["R", "L"]:
		var a: Array = ARMS[side]
		_arm[side] = [sk.find_bone(a[0]), sk.find_bone(a[1]), sk.find_bone(a[2])]
		_hand[side] = [sk.find_bone("CC_Base_%s_Hand" % side), sk.find_bone("CC_Base_%s_Mid1" % side),
			sk.find_bone("CC_Base_%s_Index1" % side), sk.find_bone("CC_Base_%s_Pinky1" % side)]
		var fs := {}
		for fname in FINGERS:
			var js := []
			for j in [1, 2, 3]:
				js.append(sk.find_bone("CC_Base_%s_%s%d" % [side, fname, j]))
			fs[fname] = js
		_fingers[side] = fs
		_thumb[side] = [sk.find_bone("CC_Base_%s_Thumb2" % side), sk.find_bone("CC_Base_%s_Thumb3" % side)]


func set_gun(g: Node3D, k: String, root: Node3D = null) -> void:
	gun = g
	_gr = g.find_child("GripR", true, false) as Node3D if g else null
	_gl = g.find_child("GripL", true, false) as Node3D if g else null
	if root:
		model_root = root
	kind = k
	_offset_kind = ""


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or gun == null or not is_instance_valid(gun):
		return
	_ensure_cache(sk)
	var chest := _chest
	if chest < 0:
		return
	if absf(torso_twist) > 0.001:
		var sp := _spine1
		if sp >= 0:
			var g := sk.get_bone_global_pose(sp)
			sk.set_bone_global_pose(sp, Transform3D(Basis(Vector3.UP, torso_twist) * g.basis, g.origin))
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
	# The gun rides with the chest (crouch, bob, torso twist) but stays level: idle and run
	# animations lean the torso, which would otherwise point the barrel at the floor.
	var twist := Basis(Vector3.UP, torso_twist)
	var chest_rest := sk.get_bone_global_rest(chest).origin
	var chest_now := sk.get_bone_global_pose(chest).origin
	var gun_xf := Transform3D(twist * _offset.basis, chest_now + twist * (_offset.origin - chest_rest))
	gun.transform = gun_xf
	var gr := _gr
	var gl := _gl
	# Gun frame in skeleton space: forward (barrel), up, and the character's right.
	var f := -gun_xf.basis.z.normalized()
	var u := gun_xf.basis.y.normalized()
	var r := f.cross(u).normalized()
	if gr:
		# Wrist sits a little behind and below the grip point.
		_solve(sk, "R", gun_xf * (gr.position + Vector3(0, -0.025, 0.065)))
		# Right hand: long axis forward-down along the grip, palm against the grip's right side.
		_grip(sk, "R", (f - u * 0.45).normalized(), -r, 1.0)
	if gl and kind != "knife":
		var extra := Vector3(0, -0.05, 0.035) if kind == "rifle" else Vector3(0.0, -0.045, 0.06)
		var want := gun_xf * (gl.position + extra)
		if gr:
			want = _reachable(sk, "L", gun_xf * (gr.position + Vector3(0, -0.04, -0.1)), want)
		_solve(sk, "L", want)
		if kind == "rifle":
			# Support hand under the handguard: palm up, fingers across and over the far side.
			_grip(sk, "L", (f * 0.6 + r * 0.8).normalized(), u, 0.9)
		else:
			# Pistol: support hand cups the shooting hand from the left.
			_grip(sk, "L", (f - u * 0.5).normalized(), r, 0.8)


const FINGERS := ["Index", "Mid", "Ring", "Pinky"]
const CURL := [55.0, 70.0, 45.0]      # degrees per joint: knuckle, middle, tip


## Turns the hand so its long axis is `fdir` and its palm faces `palm`, then curls the
## fingers around the grip (`amount` 0..1). All in skeleton space, after the arm IK.
func _grip(sk: Skeleton3D, side: String, fdir: Vector3, palm: Vector3, amount: float) -> void:
	var hb: Array = _hand[side]
	var hd: int = hb[0]
	var mid: int = hb[1]
	var idx: int = hb[2]
	var pky: int = hb[3]
	if hd < 0 or mid < 0 or idx < 0 or pky < 0:
		return
	var h := sk.get_bone_global_pose(hd)
	var cur_f := (sk.get_bone_global_pose(mid).origin - h.origin).normalized()
	var a := sk.get_bone_global_pose(idx).origin - h.origin
	var b := sk.get_bone_global_pose(pky).origin - h.origin
	var cur_n := (a.cross(b) if side == "R" else b.cross(a)).normalized()   # out of the palm
	cur_n = (cur_n - cur_f * cur_f.dot(cur_n)).normalized()
	var tn := (palm - fdir * fdir.dot(palm)).normalized()
	var from := Basis(cur_f, cur_n, cur_f.cross(cur_n))
	var to := Basis(fdir, tn, fdir.cross(tn))
	var rot := to * from.inverse()
	var hand_basis := (rot * h.basis).orthonormalized()
	sk.set_bone_global_pose(hd, Transform3D(hand_basis, h.origin))
	# Curl: each finger joint rotates toward the palm about (finger x palm). Done on local
	# rotations so the joints stack (the axis is the same in every joint's parent frame).
	var axis := fdir.cross(tn).normalized()
	var fs: Dictionary = _fingers[side]
	for fname in FINGERS:
		_curl_chain(sk, fs[fname], hand_basis, axis, CURL, amount)
	_curl_chain(sk, _thumb[side], Basis(), axis, THUMB_CURL, amount, true)


const THUMB_CURL := [30.0, 30.0]


func _curl_chain(sk: Skeleton3D, joints: Array, parent_basis: Basis,
		axis: Vector3, angles: Array, amount: float, from_parent := false) -> void:
	var p := parent_basis
	for n in joints.size():
		var bi: int = joints[n]
		if bi < 0:
			return
		if n == 0 and from_parent:
			p = sk.get_bone_global_pose(sk.get_bone_parent(bi)).basis.orthonormalized()
		var local := Basis(sk.get_bone_pose_rotation(bi))
		var a_local := (p.inverse() * axis).normalized()
		sk.set_bone_pose_rotation(bi, (Basis(a_local, deg_to_rad(float(angles[n]) * amount)) * local).get_rotation_quaternion())
		p = p * local

## The support hand slides back along the gun (handguard -> magwell) when the arm
## can't reach the front grip, instead of hovering in the air.
func _reachable(sk: Skeleton3D, side: String, back: Vector3, front: Vector3) -> Vector3:
	var ab: Array = _arm[side]
	var ua: int = ab[0]
	var fa: int = ab[1]
	var hd: int = ab[2]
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
	var ab: Array = _arm[side]
	var ua: int = ab[0]
	var fa: int = ab[1]
	var hd: int = ab[2]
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
