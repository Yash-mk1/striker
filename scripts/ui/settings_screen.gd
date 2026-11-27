class_name SettingsScreen
extends Control
## Full settings screen (main menu, pause menu, training): sensitivity, crosshair height,
## button size/opacity, a drag-and-drop button layout editor, graphics and profile name.

signal closed

static func open(parent: Node) -> SettingsScreen:
	# Own canvas layer so it always draws above the match HUD and touch buttons.
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	var s := SettingsScreen.new()
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)
	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var done := _btn("SAVE & CLOSE", Color(0.25, 0.7, 0.45))
	done.pressed.connect(_close)
	top.add_child(done)
	outer.add_child(top)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 22)
	outer.add_child(tabs)
	tabs.add_child(_controls_tab())
	tabs.add_child(_video_tab())
	tabs.add_child(_profile_tab())


func _page(name_: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name_
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	scroll.add_child(v)
	return v


func _controls_tab() -> Control:
	var v := _page("Controls")
	v.add_child(_slider("Look sensitivity", 0.2, 3.0, 0.05, Settings.look_sensitivity, "%.2f", func(x): Settings.look_sensitivity = x))
	v.add_child(_slider("Aim (ADS) sensitivity", 0.2, 1.5, 0.05, Settings.ads_sensitivity, "%.2f", func(x): Settings.ads_sensitivity = x))
	v.add_child(_slider("Crosshair height (0 = centre)", 0.0, Player.AIM_RAISE_MAX, 0.5, Settings.crosshair_height, "%.1f°", func(x): Settings.crosshair_height = x))
	v.add_child(_slider("All buttons size", 0.6, 1.6, 0.05, Settings.button_scale, "%.2fx", func(x): Settings.button_scale = x; Settings.changed.emit()))
	v.add_child(_slider("Buttons opacity", 0.2, 1.0, 0.05, Settings.controls_opacity, "%.2f", func(x): Settings.controls_opacity = x))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var edit := _btn("EDIT BUTTON LAYOUT", Color(0.3, 0.55, 0.85))
	edit.pressed.connect(func(): add_child(LayoutEditor.new()))
	row.add_child(edit)
	var reset := _btn("RESET LAYOUT", Color(0.55, 0.3, 0.3))
	reset.pressed.connect(func():
		Settings.button_layout = {}
		Settings.save_settings())
	row.add_child(reset)
	v.add_child(row)
	var hint := Label.new()
	hint.text = "Edit button layout: drag any button to move it, tap it to select and change its size."
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	hint.add_theme_font_size_override("font_size", 17)
	v.add_child(hint)
	return v.get_parent()


func _video_tab() -> Control:
	var v := _page("Graphics")
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = "Quality"
	l.custom_minimum_size = Vector2(330, 0)
	l.add_theme_font_size_override("font_size", 22)
	q.add_child(l)
	var group := ButtonGroup.new()
	for i in 3:
		var b := Button.new()
		b.text = ["Low (fastest)", "Medium", "High"][i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = Settings.quality == i
		b.custom_minimum_size = Vector2(170, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func(): Settings.quality = i)
		q.add_child(b)
	v.add_child(q)
	var fps := CheckButton.new()
	fps.text = "Show FPS counter"
	fps.button_pressed = Settings.show_fps
	fps.add_theme_font_size_override("font_size", 22)
	fps.toggled.connect(func(on): Settings.show_fps = on)
	v.add_child(fps)
	return v.get_parent()


func _profile_tab() -> Control:
	var v := _page("Profile")
	var l := Label.new()
	l.text = "Your name (shown to friends)"
	l.add_theme_font_size_override("font_size", 22)
	v.add_child(l)
	var name_edit := LineEdit.new()
	name_edit.text = Settings.player_name
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(420, 56)
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.text_changed.connect(func(t): if t.strip_edges() != "": Settings.player_name = t.strip_edges())
	v.add_child(name_edit)
	return v.get_parent()


func _slider(label: String, lo: float, hi: float, step: float, value: float, fmt: String, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(330, 0)
	l.add_theme_font_size_override("font_size", 22)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(380, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s)
	var val := Label.new()
	val.text = fmt % value
	val.custom_minimum_size = Vector2(90, 0)
	val.add_theme_font_size_override("font_size", 22)
	h.add_child(val)
	s.value_changed.connect(func(x):
		cb.call(x)
		val.text = fmt % x)
	return h


func _btn(t: String, col: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(240, 60)
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	return b


func _close() -> void:
	Settings.save_settings()
	closed.emit()
	queue_free()
