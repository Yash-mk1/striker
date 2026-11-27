class_name TakenCross
extends Control
## Red X drawn over an agent button that a teammate already picked.

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size).grow(-6)
	var c := Color(1.0, 0.25, 0.22, 0.9)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.45))
	draw_line(r.position, r.end, c, 4.0, true)
	draw_line(Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), c, 4.0, true)
