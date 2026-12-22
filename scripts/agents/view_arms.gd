class_name ViewArms
extends Node3D
## First-person arms. Each frame the hands are placed on the current gun's
## GripR / GripL anchors with a simple two-bone IK; during a reload the support
## hand travels to the magazine and back. Coloured per agent.

const SHADER := preload("res://shaders/viewmodel_arm.gdshader")
const UPPER := 0.38
const FORE := 0.36
const SHOULDER_R := Vector3(0.2, -0.46, -0.16)
const SHOULDER_L := Vector3(-0.24, -0.5, -0.22)
const POLE_R := Vector3(0.6, -1.1, 0.25)
const POLE_L := Vector3(-0.75, -1.1, 0.1)

## Where the wrist sits behind each grip point, in the gun's own space (barrel -Z, right +X).
const WRIST_TRIGGER := Vector3(0.027, 0.022, 0.064)
const WRIST_HANDGUARD := Vector3(-0.058, -0.048, 0.04)
const WRIST_CUP := Vector3(-0.032, 0.012, 0.068)
const WRIST_KNIFE := Vector3(0.015, -0.064, 0.0)   # fist hangs under the handle, fingers curling round it
const WRIST_PALM := Vector3(0.04, -0.05, 0.06)     # open hand, palm up, under something held in it (fire, a cloud)

var _right: Array[MeshInstance3D] = []   # upper, fore, hand
var _left: Array[MeshInstance3D] = []
var _agent: Dictionary = {}
var _parts := {}      # mesh name -> Mesh
var _body := ""       # which arms are loaded: male / female


func _ready() -> void:
	for side in [_right, _left]:
		for n in 3:
			var m := MeshInstance3D.new()
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			side.append(m)
	set_agent(_agent)


## Arms cut from the same base body as the agent (gloves and sleeves), in the agent's colours.
func set_agent(agent_def: Dictionary) -> void:
	_agent = agent_def
	if _right.is_empty():
		return
	var sex := AgentVisuals.body_type(agent_def)
	if sex != _body:
		var path := AgentVisuals.MODEL_DIR + "fp_arms_%s.glb" % sex
		if not ResourceLoader.exists(path):
			return
		_body = sex
		var src := (load(path) as PackedScene).instantiate()
		for n in ["UpperArm", "Forearm", "HandR", "HandL", "HandP", "HandK"]:
			var mi := src.find_child(n, true, false) as MeshInstance3D
			_parts[n] = mi.mesh if mi else null
		src.free()
		for side in [_right, _left]:
			side[0].mesh = _parts["UpperArm"]
			side[1].mesh = _parts["Forearm"]
		_right[2].mesh = _parts["HandR"]
		_left[2].mesh = _parts["HandL"]
	for side in [_right, _left]:
		for i in 3:
			(side[i] as MeshInstance3D).material_override = _material(agent_def, i == 2)


## Sleeve cloth, glove leather, armour plates and accent strips, in the agent's colours. The part of each
## triangle is in the mesh's vertex colour (tools/art/make_fp_arms.py).
static func _material(agent_def: Dictionary, hand: bool) -> ShaderMaterial:
	var pal: Array = AgentVisuals.kit_colors(agent_def, Color(0.3, 0.7, 1.0))[0]
	var jacket: Color = pal[AgentVisuals.Cell.JACKET]
	var vest: Color = pal[AgentVisuals.Cell.VEST]
	var visor := GameData.color_of((agent_def.get("palette", {}) as Dictionary).get("visor"), Color(1, 0.7, 0.25))
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("fabric_color", jacket)
	m.set_shader_parameter("leather_color", Color(0.13, 0.135, 0.155).lerp(jacket, 0.14))
	m.set_shader_parameter("armour_color", Color(0.3, 0.31, 0.34).lerp(vest, 0.55))
	m.set_shader_parameter("accent_color", visor)
	m.set_shader_parameter("limb", 0.0 if hand else 1.0)
	m.set_shader_parameter("detail", 1.0 if Settings.quality >= 1 else 0.0)
	return m


## gun: the current weapon model (child of the same viewmodel root).
## reload_t: 0..1 reload progress, or -1. one_handed: knife.
## open_hand: the right hand is open, palm up, with the thing resting in it (the left hand's mesh, mirrored).
func pose(gun: Node3D, reload_t: float, one_handed: bool, open_hand := false) -> void:
	if _right.is_empty() or _parts.is_empty() or gun == null:
		visible = false
		return
	visible = gun.visible
	var root := get_parent() as Node3D
	var gr := gun.find_child("GripR", true, false) as Node3D
	var gl := gun.find_child("GripL", true, false) as Node3D
	var mag := gun.find_child("Mag", true, false) as Node3D
	var gun_basis := (root.global_transform.basis.inverse() * gun.global_transform.basis).orthonormalized()
	if gr and open_hand and _parts.get("HandL") != null:
		var wrist_o := root.to_local(gr.global_position) + gun_basis * WRIST_PALM
		_right[2].mesh = _parts["HandL"]
		_solve(_right, SHOULDER_R, wrist_o, POLE_R, gun_basis)
		_right[2].transform.basis = gun_basis * Basis.from_scale(Vector3(-1, 1, 1))
	elif gr:
		var wrist := root.to_local(gr.global_position) + gun_basis * (WRIST_KNIFE if one_handed and _parts.get("HandK") != null else WRIST_TRIGGER)
		# The knife is held in a closed fist, not the trigger-hand pose.
		var fist: Mesh = _parts.get("HandK") if one_handed else null
		_right[2].mesh = fist if fist != null else _parts["HandR"]
		_solve(_right, SHOULDER_R, wrist, POLE_R, gun_basis)
	var left_on := gl != null and not one_handed
	for m in _left:
		m.visible = left_on and visible
	if left_on:
		# Pistols: the support point is right under the trigger hand, so cup it from the side.
		var pistol := gr != null and absf(gl.position.z - gr.position.z) < 0.04
		_left[2].mesh = _parts["HandP" if pistol else "HandL"]
		var target := root.to_local(gl.global_position) + gun_basis * (WRIST_CUP if pistol else WRIST_HANDGUARD)
		if reload_t >= 0.0 and mag:
			var k := sin(clampf(reload_t, 0.0, 1.0) * PI)
			target = target.lerp(root.to_local(mag.global_position) + Vector3(0, -0.12 * k, 0), clampf(k * 1.4, 0.0, 1.0))
		_solve(_left, SHOULDER_L, target, POLE_L, gun_basis)


## Two-bone IK to the wrist; the hand itself turns with the gun, so it stays wrapped round it.
func _solve(arm: Array[MeshInstance3D], shoulder: Vector3, wrist: Vector3, pole: Vector3, gun_basis: Basis) -> void:
	var d := wrist - shoulder
	var reach := UPPER + FORE - 0.002
	var dist := clampf(d.length(), 0.05, reach)
	var dirn := d.normalized()
	var target := shoulder + dirn * dist
	var a := (UPPER * UPPER - FORE * FORE + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(UPPER * UPPER - a * a, 0.0))
	var pole_dir := pole - shoulder
	pole_dir = (pole_dir - dirn * pole_dir.dot(dirn)).normalized()
	var elbow := shoulder + dirn * a + pole_dir * h
	var up := Vector3.UP
	arm[0].transform = Transform3D(Basis.looking_at(elbow - shoulder, up), shoulder)
	arm[1].transform = Transform3D(Basis.looking_at(target - elbow, up), elbow)
	arm[2].transform = Transform3D(gun_basis, target)
