class_name Spike
extends Node3D
## The objective device: carried, dropped, planted, defused or detonated.
## State changes are driven by MatchManager (the authority); this node handles visuals and audio.

enum State { CARRIED, DROPPED, PLANTED, DEFUSED, DETONATED }

var state: State = State.CARRIED
var carrier: Node3D = null
var site: String = ""
var time_left: float = 0.0
var total_time: float = 45.0

var _light_mat: StandardMaterial3D
var _light: OmniLight3D
var _beep_t := 0.0
var _blink_t := 0.0
var _body: Node3D


func _ready() -> void:
	_body = Node3D.new()
	add_child(_body)
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.16, 0.17, 0.2)
	shell.metallic = 0.7
	shell.roughness = 0.35
	var core := CylinderMesh.new()
	core.top_radius = 0.16
	core.bottom_radius = 0.2
	core.height = 0.34
	core.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = core
	mi.material_override = shell
	mi.position.y = 0.17
	_body.add_child(mi)
	_light_mat = StandardMaterial3D.new()
	_light_mat.albedo_color = Color(1.0, 0.25, 0.2)
	_light_mat.emission_enabled = true
	_light_mat.emission = Color(1.0, 0.25, 0.2)
	_light_mat.emission_energy_multiplier = 3.0
	var band := CylinderMesh.new()
	band.top_radius = 0.205
	band.bottom_radius = 0.205
	band.height = 0.05
	band.radial_segments = 16
	var bi := MeshInstance3D.new()
	bi.mesh = band
	bi.material_override = _light_mat
	bi.position.y = 0.2
	_body.add_child(bi)
	var cap := SphereMesh.new()
	cap.radius = 0.07
	cap.height = 0.14
	var ci := MeshInstance3D.new()
	ci.mesh = cap
	ci.material_override = _light_mat
	ci.position.y = 0.37
	_body.add_child(ci)
	for i in 4:
		var leg := BoxMesh.new()
		leg.size = Vector3(0.05, 0.08, 0.16)
		var li := MeshInstance3D.new()
		li.mesh = leg
		li.material_override = shell
		li.rotation.y = i * PI * 0.5
		li.position = Vector3(sin(i * PI * 0.5) * 0.2, 0.04, cos(i * PI * 0.5) * 0.2)
		_body.add_child(li)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.3, 0.2)
	_light.omni_range = 3.0
	_light.light_energy = 0.0
	_light.position.y = 0.5
	add_child(_light)


func set_carried(by: Node3D) -> void:
	state = State.CARRIED
	carrier = by
	visible = false


func drop_at(pos: Vector3) -> void:
	state = State.DROPPED
	carrier = null
	visible = true
	global_position = Vector3(pos.x, 0.0, pos.z)
	_light.light_energy = 0.4


func plant_at(pos: Vector3, site_name: String, timer: float) -> void:
	state = State.PLANTED
	carrier = null
	visible = true
	site = site_name
	global_position = Vector3(pos.x, 0.0, pos.z)
	time_left = timer
	total_time = timer
	_beep_t = 0.0
	Sfx.play_at("spike_plant", global_position, 2.0)


func defuse() -> void:
	state = State.DEFUSED
	_light_mat.emission = Color(0.3, 0.9, 1.0)
	_light_mat.albedo_color = Color(0.3, 0.9, 1.0)
	_light.light_color = Color(0.3, 0.9, 1.0)
	_light.light_energy = 0.6
	Sfx.play_at("spike_defuse", global_position, 2.0)


func detonate() -> void:
	state = State.DETONATED
	Sfx.play("spike_explode", 2.0)
	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	flash.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.85, 0.6, 0.85)
	flash.material_override = mat
	add_child(flash)
	var tw := flash.create_tween()
	tw.set_parallel(true)
	tw.tween_property(flash, "scale", Vector3.ONE * 16.0, 0.6)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	_body.visible = false
	_light.light_energy = 6.0
	_light.omni_range = 20.0
	var t2 := create_tween()
	t2.tween_property(_light, "light_energy", 0.0, 1.0)


func reset() -> void:
	state = State.CARRIED
	visible = false
	_body.visible = true
	site = ""
	for c in get_children():
		if c is MeshInstance3D and c.mesh is SphereMesh and c != _body:
			c.queue_free()
	_light_mat.emission = Color(1.0, 0.25, 0.2)
	_light_mat.albedo_color = Color(1.0, 0.25, 0.2)
	_light.light_color = Color(1.0, 0.3, 0.2)
	_light.light_energy = 0.0
	_light.omni_range = 3.0


## Called by MatchManager every frame while planted.
func tick_planted(dt: float) -> void:
	time_left = maxf(time_left - dt, 0.0)
	# Beeps speed up as the timer runs down.
	var frac := time_left / maxf(total_time, 0.01)
	var interval := lerpf(0.12, 1.0, clampf(frac, 0.0, 1.0))
	_beep_t -= dt
	if _beep_t <= 0.0:
		_beep_t = interval
		_blink_t = 0.08
		Sfx.play_at("spike_beep", global_position, -2.0, 1.0 + (1.0 - frac) * 0.3)
	_blink_t -= dt
	_light.light_energy = 2.0 if _blink_t > 0.0 else 0.25
	_light_mat.emission_energy_multiplier = 6.0 if _blink_t > 0.0 else 1.5
