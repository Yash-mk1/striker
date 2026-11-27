class_name ViewArms
extends Node3D
## First-person arms. Each frame the hands are placed on the current gun's
## GripR / GripL anchors with a simple two-bone IK; during a reload the support
## hand travels to the magazine and back. Coloured per agent.

const UPPER := 0.38
const FORE := 0.36
const SHOULDER_R := Vector3(0.2, -0.46, -0.16)
const SHOULDER_L := Vector3(-0.24, -0.5, -0.22)
const POLE_R := Vector3(0.6, -1.1, 0.25)
const POLE_L := Vector3(-0.75, -1.1, 0.1)

var _right: Array[MeshInstance3D] = []   # upper, fore, hand
var _left: Array[MeshInstance3D] = []
var _agent: Dictionary = {}
var _soldier := false
var support_roll := 0.0   # degrees the support hand rolls (palm up under the handguard)
var grip_roll := -90.0       # degrees the trigger hand rolls around the forearm


func _ready() -> void:
	# Arms cut from the shared soldier body (sleeves + hands); the old arms are the fallback.
	var path := "res://models/characters/fp_arms_soldier.glb"
	_soldier = ResourceLoader.exists(path)
	if not _soldier:
		path = "res://models/characters/fp_arms.glb"
	if not ResourceLoader.exists(path):
		return
	var src := (load(path) as PackedScene).instantiate()
	var parts := {}
	for n in ["UpperArm", "Forearm", "Hand"]:
		var mi := src.find_child(n, true, false) as MeshInstance3D
		parts[n] = mi.mesh if mi else null
	src.free()
	for side in [_right, _left]:
		for n in ["UpperArm", "Forearm", "Hand"]:
			var m := MeshInstance3D.new()
			m.mesh = parts[n]
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(m)
			side.append(m)
	if not _agent.is_empty():
		set_agent(_agent)


func set_agent(agent_def: Dictionary) -> void:
	_agent = agent_def
	if _right.is_empty():
		return
	AgentVisuals.recolor(self, agent_def, Color(0.3, 0.7, 1.0))


## gun: the current weapon model (child of the same viewmodel root).
## reload_t: 0..1 reload progress, or -1. one_handed: knife.
func pose(gun: Node3D, reload_t: float, one_handed: bool) -> void:
	if _right.is_empty() or gun == null:
		visible = false
		return
	visible = gun.visible
	var root := get_parent() as Node3D
	var gr := gun.find_child("GripR", true, false) as Node3D
	var gl := gun.find_child("GripL", true, false) as Node3D
	var mag := gun.find_child("Mag", true, false) as Node3D
	var gun_basis := root.global_transform.basis.inverse() * gun.global_transform.basis
	if gr:
		_solve(_right, SHOULDER_R, root.to_local(gr.global_position), POLE_R, gun_basis, false)
	var left_on := gl != null and not one_handed
	for m in _left:
		m.visible = left_on and visible
	if left_on:
		var target := root.to_local(gl.global_position)
		if reload_t >= 0.0 and mag:
			var k := sin(clampf(reload_t, 0.0, 1.0) * PI)
			target = target.lerp(root.to_local(mag.global_position) + Vector3(0, -0.12 * k, 0), clampf(k * 1.4, 0.0, 1.0))
		_solve(_left, SHOULDER_L, target, POLE_L, gun_basis, true)


func _solve(arm: Array[MeshInstance3D], shoulder: Vector3, hand: Vector3, pole: Vector3, gun_basis: Basis, mirror: bool) -> void:
	var d := hand - shoulder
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
	# Hand: follows the forearm but rolls with the gun so the grip reads correctly.
	var hb := Basis.looking_at(target - elbow, gun_basis.y.normalized())
	if mirror:
		hb = hb.scaled(Vector3(-1, 1, 1))
		if _soldier:
			# Support hand: roll the palm up so the curled fingers wrap the handguard.
			hb = hb * Basis(Vector3(0, 0, 1), deg_to_rad(support_roll))
	elif _soldier:
		hb = hb * Basis(Vector3(0, 0, 1), deg_to_rad(grip_roll))
	arm[2].transform = Transform3D(hb, target - (target - elbow).normalized() * 0.04)
