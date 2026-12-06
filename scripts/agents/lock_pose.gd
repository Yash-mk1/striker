class_name LockPose
extends SkeletonModifier3D
## Agent-select lock-in pose. Runs after the animation each frame and bends the torso, head, arms,
## hands and fingers into one signature pose per agent (and the legs when the agent floats).
## `blend` fades from the animated idle (0) to the pose (1). Arm directions are written as
## (out, up, forward) so the same numbers work for both sides; out is away from the body.

var agent_id := ""
var blend := 0.0
var t := 0.0                 # seconds since the pose started: drives the small loops (slam, bob)
var impact := false          # set for one frame when Tremor's fists meet; the stage shakes the camera
var _impact_armed := true

var _sk: Skeleton3D
var _idx := {}
var _hand_idx := {}

const IDS := ["blaze", "aria", "major", "shifa", "scout", "vatic", "deon", "tremor"]
const FINGERS := ["index", "middle", "ring", "pinky"]
const CURL := [55.0, 70.0, 45.0]
const FIST := [82.0, 98.0, 62.0]
const THUMB_CURL := [30.0, 30.0]
const THUMB_FIST := [45.0, 55.0]


static func has_pose(id: String) -> bool:
	return IDS.has(id)


func _bone(n: String) -> int:
	if not _idx.has(n):
		_idx[n] = _sk.find_bone(n)
	return _idx[n]


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or blend <= 0.001 or agent_id == "":
		return
	_sk = sk
	var before := {}
	for b in sk.get_bone_count():
		before[b] = sk.get_bone_pose_rotation(b)
	_pose()
	if blend < 0.999:
		for b in sk.get_bone_count():
			var q: Quaternion = before[b]
			sk.set_bone_pose_rotation(b, q.slerp(sk.get_bone_pose_rotation(b), blend))


# --- Helpers ----------------------------------------------------------------------------

## Swings `bone` so the line from it to `child` points along `dir` (skeleton space).
func _aim(bone: String, child: String, dir: Vector3) -> void:
	var b := _bone(bone)
	var c := _bone(child)
	if b < 0 or c < 0:
		return
	var gp := _sk.get_bone_global_pose(b)
	var cur := (_sk.get_bone_global_pose(c).origin - gp.origin).normalized()
	var want := dir.normalized()
	if cur.dot(want) > 0.9999:
		return
	_sk.set_bone_global_pose(b, Transform3D(Basis(Quaternion(cur, want)) * gp.basis, gp.origin))


func _side_vec(side: String, v: Vector3) -> Vector3:
	return Vector3(v.x * (-1.0 if side == "R" else 1.0), v.y, v.z)


## One arm: upper arm, forearm and hand directions as (out, up, forward); `palm` is where the palm faces.
func _arm(side: String, upper: Vector3, fore: Vector3, hand: Vector3, palm: Vector3, curl := 0.0, fist := false) -> void:
	var s := side.to_lower()
	_aim("upperarm_" + s, "lowerarm_" + s, _side_vec(side, upper))
	_aim("lowerarm_" + s, "hand_" + s, _side_vec(side, fore))
	_hand(side, _side_vec(side, hand), _side_vec(side, palm), curl, fist)


## Turns the hand so its long axis is `fdir` and its palm faces `palm`, then curls the fingers.
func _hand(side: String, fdir: Vector3, palm: Vector3, amount: float, fist: bool) -> void:
	var s := side.to_lower()
	var hd := _bone("hand_" + s)
	var mid := _bone("middle_01_" + s)
	var idx := _bone("index_01_" + s)
	var pky := _bone("pinky_01_" + s)
	if hd < 0 or mid < 0 or idx < 0 or pky < 0:
		return
	var h := _sk.get_bone_global_pose(hd)
	var cur_f := (_sk.get_bone_global_pose(mid).origin - h.origin).normalized()
	var a := _sk.get_bone_global_pose(idx).origin - h.origin
	var b := _sk.get_bone_global_pose(pky).origin - h.origin
	var cur_n := (a.cross(b) if side == "R" else b.cross(a)).normalized()
	cur_n = (cur_n - cur_f * cur_f.dot(cur_n)).normalized()
	var fd := fdir.normalized()
	var tn := (palm - fd * fd.dot(palm)).normalized()
	var from := Basis(cur_f, cur_n, cur_f.cross(cur_n))
	var to := Basis(fd, tn, fd.cross(tn))
	var hand_basis := (to * from.inverse() * h.basis).orthonormalized()
	_sk.set_bone_global_pose(hd, Transform3D(hand_basis, h.origin))
	var axis := fd.cross(tn).normalized()
	var angles: Array = FIST if fist else CURL
	for fname in FINGERS:
		var joints := []
		for j in [1, 2, 3]:
			joints.append(_bone("%s_0%d_%s" % [fname, j, s]))
		_curl_chain(joints, hand_basis, axis, angles, amount, false)
	_curl_chain([_bone("thumb_02_" + s), _bone("thumb_03_" + s)], Basis(), axis, THUMB_FIST if fist else THUMB_CURL, amount, true)


func _curl_chain(joints: Array, parent_basis: Basis, axis: Vector3, angles: Array, amount: float, from_parent: bool) -> void:
	var p := parent_basis
	for n in joints.size():
		var bi: int = joints[n]
		if bi < 0:
			return
		if n == 0 and from_parent:
			p = _sk.get_bone_global_pose(_sk.get_bone_parent(bi)).basis.orthonormalized()
		var local := Basis(_sk.get_bone_pose_rotation(bi))
		var a_local := (p.inverse() * axis).normalized()
		_sk.set_bone_pose_rotation(bi, (Basis(a_local, deg_to_rad(float(angles[n]) * amount)) * local).get_rotation_quaternion())
		p = p * local


## Torso: spread over the three spine bones. pitch > 0 leans forward, roll tilts sideways, twist turns.
func _lean(pitch: float, roll: float, twist: float) -> void:
	for n in ["spine_01", "spine_02", "spine_03"]:
		var b := _bone(n)
		if b < 0:
			continue
		var gp := _sk.get_bone_global_pose(b)
		var r := Basis(Vector3.UP, deg_to_rad(twist / 3.0)) * Basis(Vector3.BACK, deg_to_rad(roll / 3.0)) * Basis(Vector3.RIGHT, deg_to_rad(pitch / 3.0))
		_sk.set_bone_global_pose(b, Transform3D(r * gp.basis, gp.origin))


func _head(pitch: float, roll: float, yaw: float) -> void:
	var b := _bone("Head")
	if b < 0:
		return
	var gp := _sk.get_bone_global_pose(b)
	var r := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.BACK, deg_to_rad(roll)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))
	_sk.set_bone_global_pose(b, Transform3D(r * gp.basis, gp.origin))


## One leg: thigh and shin directions as (out, up, forward); the foot points along `toe`.
func _leg(side: String, thigh: Vector3, shin: Vector3, toe: Vector3) -> void:
	var s := side.to_lower()
	_aim("thigh_" + s, "calf_" + s, _side_vec(side, thigh))
	_aim("calf_" + s, "foot_" + s, _side_vec(side, shin))
	_aim("foot_" + s, "ball_" + s, _side_vec(side, toe))


# --- The poses ----------------------------------------------------------------------------

func _pose() -> void:
	match agent_id:
		"blaze": _blaze()
		"aria": _aria()
		"major": _major()
		"shifa": _shifa()
		"scout": _scout()
		"vatic": _vatic()
		"deon": _deon()
		"tremor": _tremor()


## Blaze: right palm held out and up with the flame in it, left fist pulled in, weight forward.
func _blaze() -> void:
	var flick := sin(t * 9.0) * 0.03
	_lean(6.0, -4.0, -10.0)
	_arm("R", Vector3(0.75, -0.15, 0.55), Vector3(0.55, 0.3 + flick, 0.8), Vector3(0.35, 0.45, 0.8), Vector3(0, 1, 0.1), 0.25)
	_arm("L", Vector3(0.3, -0.8, 0.3), Vector3(-0.45, 0.55, 0.7), Vector3(-0.5, 0.5, 0.7), Vector3(-0.9, 0.1, 0.2), 1.0, true)
	_head(-4.0, 6.0, 10.0)


## Aria: floats with her arms spread and her legs trailing, a slow bob.
func _aria() -> void:
	var sway := sin(t * 1.8) * 0.06
	_lean(-4.0, 0.0, 0.0)
	_arm("R", Vector3(0.95, 0.25 + sway, 0.0), Vector3(0.95, 0.35 + sway, 0.1), Vector3(0.9, 0.25, 0.2), Vector3(0, -0.4, 1), 0.15)
	_arm("L", Vector3(0.95, 0.25 - sway, 0.0), Vector3(0.95, 0.35 - sway, 0.1), Vector3(0.9, 0.25, 0.2), Vector3(0, -0.4, 1), 0.15)
	_leg("R", Vector3(0.08, -1.0, 0.18), Vector3(0.05, -0.55, -0.85), Vector3(0.0, -0.5, 0.85))
	_leg("L", Vector3(0.12, -1.0, 0.05), Vector3(-0.05, -0.65, -0.75), Vector3(0.0, -0.5, 0.85))
	_head(-6.0, 5.0, 0.0)


## Major: a crisp salute, spine straight, chest out.
func _major() -> void:
	_lean(-5.0, 0.0, 0.0)
	_arm("R", Vector3(0.9, 0.25, 0.2), Vector3(-0.75, 0.75, 0.35), Vector3(-0.95, 0.15, 0.3), Vector3(0, -0.3, 1), 0.0)
	_arm("L", Vector3(0.08, -1.0, 0.0), Vector3(0.05, -1.0, 0.02), Vector3(0.02, -1.0, 0.05), Vector3(-1, 0, 0.1), 0.6)
	_head(-3.0, 0.0, 0.0)


## Shifa: arms crossed over the chest, head bowed, eyes closed behind the ice.
func _shifa() -> void:
	_lean(8.0, 0.0, 0.0)
	_arm("R", Vector3(0.3, -0.85, 0.3), Vector3(-0.95, 0.3, 0.1), Vector3(-1.0, 0.0, 0.1), Vector3(0, 0.3, -1), 0.5)
	_arm("L", Vector3(0.3, -0.8, 0.4), Vector3(-0.95, 0.2, 0.3), Vector3(-1.0, 0.0, 0.1), Vector3(0, 0.3, -1), 0.5)
	_head(16.0, 0.0, 0.0)


## Scout: both palms up, as if lifting the two drones into the air.
func _scout() -> void:
	var lift := sin(t * 2.2) * 0.05
	_lean(2.0, 0.0, 0.0)
	_arm("R", Vector3(0.5, -0.8, 0.2), Vector3(0.55, 0.1 + lift, 0.85), Vector3(0.3, 0.2, 0.95), Vector3(0, 1, 0), 0.3)
	_arm("L", Vector3(0.5, -0.8, 0.2), Vector3(0.55, 0.1 - lift, 0.85), Vector3(0.3, 0.2, 0.95), Vector3(0, 1, 0), 0.3)
	_head(-3.0, 0.0, 0.0)


## Vatic: the right fist comes up to the camera, fingers curled tight, thumb on top.
func _vatic() -> void:
	_lean(3.0, 0.0, 14.0)
	_arm("R", Vector3(0.12, -0.3, 0.95), Vector3(-0.2, 0.2, 1.0), Vector3(-0.2, 0.12, 1.0), Vector3(-0.95, 0.25, 0.0), 1.0, true)
	_arm("L", Vector3(0.15, -1.0, 0.1), Vector3(0.1, -1.0, 0.25), Vector3(0.05, -1.0, 0.2), Vector3(-1, 0, 0.1), 1.0, true)
	_head(6.0, 0.0, -8.0)


## Deon: arms folded, chin up, head cocked: the smirk.
func _deon() -> void:
	_lean(-6.0, 4.0, 0.0)
	_arm("R", Vector3(0.45, -0.8, 0.25), Vector3(-0.95, 0.1, 0.35), Vector3(-1.0, 0.0, 0.1), Vector3(0, 0.3, -1), 0.7)
	_arm("L", Vector3(0.4, -0.8, 0.3), Vector3(-0.95, 0.0, 0.45), Vector3(-0.9, 0.0, 0.0), Vector3(0, 0.4, -1), 0.7)
	_head(-8.0, -9.0, 7.0)


## Tremor: winds the right fist back, then slams it into the left palm, over and over.
func _tremor() -> void:
	var period := 1.15
	var p := fmod(t, period) / period
	var k := 0.0                         # 0 = fist wound back, 1 = slammed home
	if p < 0.55:
		k = smoothstep(0.0, 0.55, p) * -0.35
	elif p < 0.65:
		k = lerpf(-0.35, 1.0, (p - 0.55) / 0.1)
	else:
		k = 1.0
	if k >= 0.99 and _impact_armed:
		impact = true
		_impact_armed = false
	elif p < 0.5:
		_impact_armed = true
	var wind := clampf(-k, 0.0, 1.0)
	_lean(14.0 - 6.0 * clampf(k, 0.0, 1.0), 0.0, 0.0)
	_arm("R", Vector3(0.45, -0.6 + wind * 0.5, 0.35 - wind * 0.4), Vector3(lerpf(0.55, -0.9, clampf(k, 0.0, 1.0)), 0.15 + wind * 0.8, 0.8 - wind * 0.35),
		Vector3(lerpf(0.4, -1.0, clampf(k, 0.0, 1.0)), 0.1, 0.9), Vector3(0, 1, 0.3), 1.0, true)
	_arm("L", Vector3(0.35, -0.7, 0.3), Vector3(-0.85, 0.15, 0.7), Vector3(-1.0, 0.1, 0.2), Vector3(0.6, 0.3, 0.9), 0.0)
	_head(10.0, 0.0, 0.0)


func consume_impact() -> bool:
	var i := impact
	impact = false
	return i
