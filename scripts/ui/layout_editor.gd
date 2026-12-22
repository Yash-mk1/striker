class_name LayoutEditor
extends Control
## Drag-and-drop editor for the touch buttons: drag to move, tap to select, slider to resize.

var _touch: TouchControls
var _size_slider: HSlider
var _label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	var bg := ColorRect.new()
	bg.color = Color(0.18, 0.22, 0.28)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 40)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	add_child(cross)
	_touch = TouchControls.new()
	_touch.edit_mode = true
	add_child(_touch)
	_touch.button_selected.connect(_on_select)
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	bar.position = Vector2(-430, 10)
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	_label = Label.new()
	_label.text = "Drag buttons to move them. Tap one to resize it."
	_label.custom_minimum_size = Vector2(300, 0)
	_label.add_theme_font_size_override("font_size", 18)
	bar.add_child(_label)
	_size_slider = HSlider.new()
	_size_slider.min_value = 0.6
	_size_slider.max_value = 1.8
	_size_slider.step = 0.05
	_size_slider.value = 1.0
	_size_slider.custom_minimum_size = Vector2(220, 44)
	_size_slider.editable = false
	_size_slider.value_changed.connect(func(x):
		if _touch.selected_id != "":
			_touch.set_button_scale(_touch.selected_id, x))
	bar.add_child(_size_slider)
	for spec in [["RESET", func():
			Settings.button_layout = {}
			_touch._layout()], ["DONE", func():
			Settings.save_settings()
			queue_free()]]:
		var b := Button.new()
		b.text = spec[0]
		b.custom_minimum_size = Vector2(130, 52)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(spec[1])
		if spec[0] == "DONE":
			b.add_to_group("go_back")
		bar.add_child(b)


func _on_select(id: String) -> void:
	_size_slider.editable = true
	var o: Array = Settings.button_layout.get(id, [])
	_size_slider.set_value_no_signal(float(o[2]) if o.size() == 3 else 1.0)
	_label.text = "Selected: %s  —  size" % ("KILL BANNER" if id == KillBanner.ID else ("FPS COUNTER" if id == FpsLine.ID else id.replace("ab_", "ability ").to_upper()))
