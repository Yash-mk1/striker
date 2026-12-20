class_name RangeMinimap
extends Control
## Training minimap (top-left, like the one in matches): the range, the ledges, the bots, you with the way
## you face, and every smoke, fire patch or strike you have put down.

var player: Node3D
var world: AbilityWorld
var bounds := Rect2(-45, -65, 90, 90)
var areas: Array = []
var _rect := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var u := get_viewport_rect().size.y / 720.0
	# Taller than wide (the range is 90 x 90, so square).
	var size := 170.0 * u
	_rect = Rect2(Vector2(14, 34) * u, Vector2(size, size))
	draw_rect(_rect, Color(0, 0, 0, 0.5))
	for a in areas:
		var p0 := MapPaint.to_screen(Vector3(a[0], 0, a[2]), _rect, true, bounds)
		var p1 := MapPaint.to_screen(Vector3(a[1], 0, a[3]), _rect, true, bounds)
		draw_rect(Rect2(p0, p1 - p0).abs(), Color(0.55, 0.58, 0.64, 0.4))
	for top in Perch.tops(get_tree()):
		var pt := MapPaint.to_screen(top, _rect, true, bounds)
		draw_rect(Rect2(pt - Vector2(3, 3) * u, Vector2(6, 6) * u), Color(0.55, 0.85, 1.0))
	for b in get_tree().get_nodes_in_group("assist_targets"):
		if b is Node3D and b.visible and b != player:
			draw_circle(MapPaint.to_screen((b as Node3D).global_position, _rect, true, bounds), 2.5 * u, AgentVisuals.enemy_ui_color())
	MapPaint.live_smokes(self, world, -1, _rect, true, u * 0.6, false, bounds)
	MapPaint.zones(self, world, _rect, true, bounds)
	if player != null:
		var pp := MapPaint.to_screen(player.global_position, _rect, true, bounds)
		var fwd: Vector3 = player.aim_direction() if player.has_method("aim_direction") else Vector3.FORWARD
		var d := Vector2(fwd.x, fwd.z)
		if d.length() > 0.01:
			draw_line(pp, pp + d.normalized() * 10.0 * u, Color(1, 1, 0.6), 2.0 * u)
		draw_circle(pp, 4.0 * u, Color(1, 1, 0.6))
	draw_rect(_rect, Color(1, 1, 1, 0.25), false, 1.5 * u)
