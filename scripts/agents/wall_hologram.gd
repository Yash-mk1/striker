class_name WallHologram
extends Node3D
## Ghost of the wall Sage is about to place: same size and position the real Barrier Orb will get
## (it is built from the same placement call), green when it locks flush across an entrance.

const HEIGHT_PULSE := 0.06
var _mat: StandardMaterial3D
var _line: StandardMaterial3D
var _t := 0.0


func setup(segments: int, seg_w: float, height: float) -> void:
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.no_depth_test = false
	_line = StandardMaterial3D.new()
	_line.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_line.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var total := segments * seg_w
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(total, height, 0.5)
	box.mesh = bm
	box.material_override = _mat
	box.position = Vector3(0, height * 0.5, 0)
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(box)
	# Segment dividers + a floor strip so the footprint reads clearly.
	for i in segments + 1:
		var d := MeshInstance3D.new()
		var dm := BoxMesh.new()
		dm.size = Vector3(0.04, height, 0.52)
		d.mesh = dm
		d.material_override = _line
		d.position = Vector3(-total * 0.5 + i * seg_w, height * 0.5, 0)
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(d)
	var floor_strip := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(total, 0.05, 0.9)
	floor_strip.mesh = fm
	floor_strip.material_override = _line
	floor_strip.position = Vector3(0, 0.03, 0)
	floor_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_strip)
	set_snapped(false)


func place(pos: Vector3, yaw: float, snapped: bool) -> void:
	global_position = pos
	rotation.y = yaw
	set_snapped(snapped)


func set_snapped(on: bool) -> void:
	var c := Color(0.15, 1.0, 0.3) if on else Color(0.45, 0.85, 1.0)
	_mat.albedo_color = Color(c, 0.3 if on else 0.22)
	_line.albedo_color = Color(c, 0.9)


func _process(dt: float) -> void:
	_t += dt
	_mat.albedo_color.a = 0.2 + 0.07 * sin(_t * 5.0)
