class_name BladeTrail
extends MeshInstance3D
## The bright arc a blade leaves in the air: a ribbon between the last positions of its base and tip.
## Lives next to the knife in the first-person view; feed it once a frame while the blade is cutting.

const LIFE := 0.11           # seconds a slice of the arc stays
var _im := ImmediateMesh.new()
var _pts: Array = []         # [base, tip, age]


func _ready() -> void:
	mesh = _im
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	material_override = m


## `cutting`: add the blade's current place (in this node's parent space).
func feed(dt: float, cutting: bool, base: Vector3, tip: Vector3) -> void:
	if not cutting and _pts.is_empty():
		return
	for p in _pts:
		p[2] += dt
	_pts = _pts.filter(func(p): return p[2] < LIFE)
	if cutting:
		_pts.append([base, tip, 0.0])
	_im.clear_surfaces()
	if _pts.size() < 2:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p in _pts:
		var a := 1.0 - float(p[2]) / LIFE
		_im.surface_set_color(Color(0.55, 0.8, 1.0, 0.0))
		_im.surface_add_vertex(p[0])
		_im.surface_set_color(Color(0.85, 0.95, 1.0, 0.55 * a * a))
		_im.surface_add_vertex(p[1])
	_im.surface_end()


func stop() -> void:
	_pts.clear()
	_im.clear_surfaces()
