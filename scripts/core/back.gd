extends Node
## Android's Back button / edge swipe. Godot's default is to quit the app on the spot, even mid-match.
## Here Back presses the topmost visible button in the group "go_back" (every CLOSE / BACK / RESUME button joins
## it). With nothing to close, the scene's own on_back() runs; the main menu asks for a second press to exit.
## Autoloaded as `Back`; "quit_on_go_back" is off in project.godot.

const GROUP := "go_back"
const EXIT_WINDOW_MS := 2500

var _exit_asked := -100000
var _note: CanvasLayer
var quit := func(): get_tree().quit()       # tests swap this


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func go_back() -> void:
	for c in get_tree().root.get_children():
		if c is LoadingScreen:
			return                           # nothing to go back to while a scene is loading
	var sc := get_tree().current_scene
	if sc and sc.has_method("back_first") and sc.back_first():
		return                               # a full-screen map was open
	var b := top_button()
	if b:
		b.pressed.emit()
	elif sc and sc.has_method("on_back"):
		sc.on_back()


## The visible close button that is drawn on top: highest canvas layer, then last in the tree.
func top_button() -> BaseButton:
	var best: BaseButton = null
	var best_layer := -1000
	for n in get_tree().get_nodes_in_group(GROUP):
		var b := n as BaseButton
		if b == null or b.disabled or b.is_queued_for_deletion() or not b.is_visible_in_tree():
			continue
		var cl := b.get_canvas_layer_node()
		var layer := cl.layer if cl else 0
		if layer >= best_layer:
			best = b
			best_layer = layer
	return best


## Main menu: the first Back asks, a second one soon after exits.
func ask_exit() -> void:
	if Time.get_ticks_msec() - _exit_asked < EXIT_WINDOW_MS:
		quit.call()
		return
	_exit_asked = Time.get_ticks_msec()
	if is_instance_valid(_note):
		_note.queue_free()
	_note = CanvasLayer.new()
	_note.layer = 90
	add_child(_note)
	var l := Label.new()
	l.text = "Press Back again to exit"
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 10)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	l.offset_top -= 60
	l.offset_bottom -= 60
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_note.add_child(l)
	var tw := _note.create_tween()
	tw.tween_interval(EXIT_WINDOW_MS / 1000.0)
	tw.tween_callback(_note.queue_free)
