class_name TelePreview
extends Node3D
## What a teleport will do, drawn on the ground while the device is in your hand: a ring where you will land
## (purple for Vatic, gold for Deon), plus a pulsing marker on every ledge you could land on in range.

var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _marks: Array[MeshInstance3D] = []
var _t := 0.0


func _ready() -> void:
	top_level = true
	_ring = _make_ring(0.55, 0.7)
	_ring_mat = _ring.material_override
	visible = false


func _make_ring(inner: float, outer: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 24
	tm.ring_segments = 8
	m.mesh = tm
	m.scale = Vector3(1, 0.05, 1)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.no_depth_test = true
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.ignore_occlusion_culling = true    # seen through walls
	add_child(m)
	return m


## dest = where you would land (Vector3.INF = nowhere valid); ledges = tops you could land on.
func show_at(dest: Vector3, color: Color, ledges: Array) -> void:
	visible = true
	_ring.visible = dest != Vector3.INF
	var ok := Color(color, 0.95)
	if dest != Vector3.INF:
		_ring.global_position = dest + Vector3(0, 0.04, 0)
	_ring_mat.albedo_color = ok
	while _marks.size() < ledges.size():
		_marks.append(_make_ring(0.5, 0.62))
	for i in _marks.size():
		var on := i < ledges.size()
		_marks[i].visible = on
		if on:
			_marks[i].global_position = (ledges[i] as Vector3) + Vector3(0, 0.05, 0)
			(_marks[i].material_override as StandardMaterial3D).albedo_color = Color(color.lightened(0.2), 0.55)


func hide_all() -> void:
	visible = false


func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	var k := 1.0 + sin(_t * 6.0) * 0.08
	_ring.scale = Vector3(k, 0.05, k)
	for m in _marks:
		if m.visible:
			var q := 1.0 + sin(_t * 4.0 + m.global_position.x) * 0.12
			m.scale = Vector3(q, 0.05, q)
