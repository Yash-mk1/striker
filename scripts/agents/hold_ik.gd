class_name HoldIK
extends SkeletonModifier3D
## Third-person gun holding for the agent bodies. Runs after the animation each frame:
##  1. places the gun in front of the chest (follows the torso, so crouching/running move it),
##  2. bends each arm with two-bone IK so the hands sit where they were fitted to that gun (or on its GripR / GripL markers).
## Rifles: right hand on the grip, left hand on the handguard. Pistols: both hands together,
## arms out in front. Knife: right hand only.

var gun: Node3D
var model_root: Node3D       # the character root (feet at origin, faces +Z)
var kind := "rifle"          # rifle | pistol | knife

const CHEST := "spine_03"
# Where the gun's origin (trigger hand) sits, in skeleton space at the rest pose (model faces +Z,
# the character's right is -X).
const HOLD := {
	"rifle": Vector3(-0.12, 1.37, 0.24),   # stock in the right shoulder pocket
	"pistol": Vector3(-0.03, 1.38, 0.4),   # arms out in front at chest height
	"knife": Vector3(-0.15, 1.2, 0.36),
}
const ARMS := {
	"R": ["upperarm_r", "lowerarm_r", "hand_r", Vector3(-0.45, -0.85, -0.15)],
	"L": ["upperarm_l", "lowerarm_l", "hand_l", Vector3(0.45, -0.85, -0.15)],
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
var _fit := {}         # where the hands go on this very gun (ViewArms.grip)
## Radians the upper body turns back toward the aim while the legs strafe (set by the body).
var torso_twist := 0.0
var _offset_kind := ""

# --- Life on top of the animation: breathing, aim up and down, leaning into a run, recoil, flinching.
# Small on purpose: the head may never drift out of its hitbox (tests/agent_tests.gd checks it).
var aim_pitch := 0.0             # radians, up positive (set by the body)
var lean := Vector2.ZERO         # radians: x to the right, y forward (set by the body)
var _kick := 0.0
## Running without shooting: 0..1 how far the gun is lowered across the body, and where in the stride (radians).
var carry := 0.0
var stride := 0.0
var _slash := -1.0              # 0..1 while cutting
var _slash_side := -1.0
const SLASH_TIME := 0.42
var _flinch := Vector2.ZERO
var _spine0 := -1
var _neck := -1
var _head := -1
var _last_us := 0
var _phase := randf() * TAU
const MAX_LEAN := 0.05


## One shot: the gun jumps back into the shoulder.
func fire(strength := 1.0) -> void:
	_kick = minf(_kick + 0.6 * strength, 1.0)


## The knife cuts across the body and comes back (cuts take turns, like in first person).
func slash() -> void:
	_slash = 0.0
	_slash_side = -_slash_side


## Hit from `dir` (model space, pointing at the attacker): the torso jerks away.
func hurt(dir: Vector3) -> void:
	_flinch = (_flinch + Vector2(dir.x, -dir.z).normalized() * 0.05).limit_length(0.06)


func _live(sk: Skeleton3D) -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_us) / 1e6, 0.0, 0.2) if _last_us > 0 else 0.0
	_last_us = now
	_kick *= exp(-dt * 11.0)
	if _slash >= 0.0:
		_slash += dt / SLASH_TIME
		if _slash >= 1.0:
			_slash = -1.0
	_flinch *= exp(-dt * 9.0)
	if _spine0 < 0 or _neck < 0 or _head < 0:
		return
	var breath := sin(now / 1e6 * 1.75 + _phase)
	var tw := Basis(Vector3.UP, torso_twist)
	var ax := tw * Vector3.RIGHT          # turning about it leans forward
	var az := tw * Vector3.BACK           # turning about it leans right
	var l := (lean + _flinch).limit_length(MAX_LEAN)
	var back := 0.022 * _kick
	_turn(sk, _spine0, Basis(az, l.x) * Basis(ax, l.y - back))
	_turn(sk, _chest, Basis(ax, -aim_pitch * 0.22 - 0.012 * breath))
	# The neck undoes the lean, so the eyes stay level, and the head follows the aim.
	_turn(sk, _neck, Basis(ax, -aim_pitch * 0.1 - l.y * 0.5 + 0.008 * breath) * Basis(az, -l.x * 0.6))
	_turn(sk, _head, Basis(ax, -aim_pitch * 0.3 - l.y * 0.4 + back * 0.5))


func _turn(sk: Skeleton3D, bone: int, by: Basis) -> void:
	var g := sk.get_bone_global_pose(bone)
	sk.set_bone_global_pose(bone, Transform3D(by * g.basis, g.origin))


func _ensure_cache(sk: Skeleton3D) -> void:
	if _cache_sk == sk:
		return
	_cache_sk = sk
	_chest = sk.find_bone(CHEST)
	_spine1 = sk.find_bone("spine_02")
	_spine0 = sk.find_bone("spine_01")
	_neck = sk.find_bone("neck_01")
	_head = sk.find_bone("Head")
	for side in ["R", "L"]:
		var a: Array = ARMS[side]
		_arm[side] = [sk.find_bone(a[0]), sk.find_bone(a[1]), sk.find_bone(a[2])]
		var sfx := String(side).to_lower()
		_hand[side] = [sk.find_bone("hand_" + sfx), sk.find_bone("middle_01_" + sfx),
			sk.find_bone("index_01_" + sfx), sk.find_bone("pinky_01_" + sfx)]
		var fs := {}
		for fname in FINGERS:
			var js := []
			for j in [1, 2, 3]:
				js.append(sk.find_bone("%s_0%d_%s" % [fname, j, sfx]))
			fs[fname] = js
		_fingers[side] = fs
		_thumb[side] = [sk.find_bone("thumb_02_" + sfx), sk.find_bone("thumb_03_" + sfx)]


func set_gun(g: Node3D, k: String, root: Node3D = null) -> void:
	gun = g
	_gr = g.find_child("GripR", true, false) as Node3D if g else null
	_gl = g.find_child("GripL", true, false) as Node3D if g else null
	_fit = ViewArms.grip(str(g.get_meta("gun_id", ""))) if g else {}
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
	_live(sk)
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
	# It points where the agent aims: up and down round the shoulders, and each shot kicks it back and up.
	var hold := twist * Basis(Vector3.RIGHT, -aim_pitch - 0.05 * _kick)
	if kind == "knife":
		hold = hold * Basis(Vector3.UP, 0.35) * Basis(Vector3.RIGHT, -0.85)       # blade up and across the body, on guard
	elif carry > 0.01:
		# Muzzle down and to the left, rocking with every step.
		var rock := sin(stride)
		var low := Vector3(0.44, 0.56, 0.0) if kind == "rifle" else Vector3(0.62, 0.2, 0.0)     # pitch down, turn left
		hold = twist * Basis(Vector3.UP, (low.y + 0.07 * rock) * carry) * Basis(Vector3.RIGHT, low.x * carry - aim_pitch * (1.0 - carry) - 0.05 * _kick)
	var gun_xf := Transform3D(hold * _offset.basis, chest_now + (twist if kind == "knife" else hold) * (_offset.origin - chest_rest))
	gun_xf.origin += gun_xf.basis.z.normalized() * 0.03 * _kick
	if carry > 0.01 and kind != "knife":
		gun_xf.origin += twist * Vector3(0.02 * sin(stride), -0.075 + 0.018 * cos(stride * 2.0), -0.03) * carry
	if kind == "knife" and _slash >= 0.0:
		# Wind up on one side, cut through in front of the chest, return. The character's right is -X.
		var from := _slash_side
		var sweep := lerpf(0.0, from, smoothstep(0.0, 0.18, _slash)) if _slash < 0.18 else \
			(lerpf(from, -from, smoothstep(0.18, 0.5, _slash)) if _slash < 0.5 else lerpf(-from, 0.0, smoothstep(0.6, 1.0, _slash)))
		var reach := sin(clampf((_slash - 0.1) / 0.5, 0.0, 1.0) * PI)
		gun_xf.origin += twist * Vector3(sweep * 0.2 + 0.08 * reach, 0.16 * reach, 0.13 * reach)
		gun_xf.basis = twist * Basis(Vector3.UP, sweep * 0.9) * twist.inverse() * Basis(twist * Vector3.RIGHT, 0.75 * reach) * gun_xf.basis
	if not _fit.is_empty() and kind != "knife":
		gun_xf.origin += _short_arms(sk, gun_xf)
	gun.transform = gun_xf
	var gr := _gr
	var gl := _gl
	# Gun frame in skeleton space: forward (barrel), up, and the character's right.
	var f := -gun_xf.basis.z.normalized()
	var u := gun_xf.basis.y.normalized()
	var r := f.cross(u).normalized()
	if not _fit.is_empty():
		_fitted(sk, gun_xf)
		return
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


## Hands where tools/art/make_grips.py put them on this gun: wrist, direction of the fingers, way the palm faces.
func _fitted(sk: Skeleton3D, gun_xf: Transform3D) -> void:
	var b := gun_xf.basis.orthonormalized()
	_solve(sk, "R", gun_xf * (_fit.R.wrist as Vector3) + _resize(sk, "R", b))
	_grip(sk, "R", b * (_fit.R.dir as Vector3), b * (_fit.R.palm as Vector3), 1.0)
	if not _fit.has("L"):
		return
	var fix := _resize(sk, "L", b)
	var want := gun_xf * (_fit.L.wrist as Vector3) + fix
	if kind == "rifle":
		want = _reachable(sk, "L", gun_xf * Vector3(_fit.L.wrist.x, _fit.L.wrist.y, _fit.R.wrist.z - 0.12) + fix, want)
	_solve(sk, "L", want)
	_grip(sk, "L", b * (_fit.L.dir as Vector3), b * (_fit.L.palm as Vector3), 0.85)


## Agents with short arms hold the gun closer, instead of reaching for it in vain.
func _short_arms(sk: Skeleton3D, gun_xf: Transform3D) -> Vector3:
	var ab: Array = _arm["R"]
	if ab[0] < 0 or ab[1] < 0 or ab[2] < 0:
		return Vector3.ZERO
	var reach := sk.get_bone_global_rest(ab[0]).origin.distance_to(sk.get_bone_global_rest(ab[1]).origin) \
		+ sk.get_bone_global_rest(ab[1]).origin.distance_to(sk.get_bone_global_rest(ab[2]).origin) - 0.02
	var d := gun_xf * (_fit.R.wrist as Vector3) - sk.get_bone_global_pose(ab[0]).origin
	return -d.normalized() * maxf(d.length() - reach, 0.0)


## The fitted hands are gloves of one size: shift the wrist so this body's own knuckles and palm land in the same place.
const GLOVE_KNUCKLES := 0.077

func _resize(sk: Skeleton3D, side: String, b: Basis) -> Vector3:
	var hb: Array = _hand[side]
	if hb[0] < 0 or hb[1] < 0:
		return Vector3.ZERO
	var length := sk.get_bone_global_rest(hb[0]).origin.distance_to(sk.get_bone_global_rest(hb[1]).origin)
	return b * ((_fit[side].dir as Vector3) * (GLOVE_KNUCKLES - length) - (_fit[side].palm as Vector3) * 0.006)


const FINGERS := ["index", "middle", "ring", "pinky"]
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
