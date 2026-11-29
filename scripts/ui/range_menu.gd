class_name RangeMenu
extends Control
## Pause menu for the practice range: weapon selection (Armory), range options and settings.

signal closed

var player: Player
var range_ctl: Node     # main scene, exposes set_bot_armor / set_bots_strafe / set_duel_bot
var _panel: PanelContainer
var _tabs: TabContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	add_child(_panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.1, 0.13, 0.97)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(18)
	sb.border_color = Color(1, 0.35, 0.3, 0.6)
	sb.border_width_top = 3
	_panel.add_theme_stylebox_override("panel", sb)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	_panel.add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "TRAINING   •   CREDITS: MAX"
	title.add_theme_font_size_override("font_size", 26)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_theme_constant_override("separation", 12)
	# Always in view, whichever tab is open: the way out of Training.
	var leave := _button("EXIT TRAINING", exit_training)
	leave.name = "ExitTraining"
	leave.custom_minimum_size = Vector2(210, 56)
	var red := StyleBoxFlat.new()
	red.bg_color = Color(0.68, 0.2, 0.19)
	red.set_corner_radius_all(6)
	for state in ["normal", "hover", "pressed", "focus"]:
		leave.add_theme_stylebox_override(state, red)
	header.add_child(leave)
	var resume := _button("RESUME", func(): close())
	resume.custom_minimum_size = Vector2(170, 56)
	header.add_child(resume)

	_tabs = TabContainer.new()
	_tabs.custom_minimum_size = Vector2(900, 470)
	_tabs.add_theme_font_size_override("font_size", 20)
	root.add_child(_tabs)
	_tabs.add_child(_build_agents())
	_tabs.add_child(_build_armory())
	_tabs.add_child(_build_range())
	_tabs.add_child(_build_settings())
	resized.connect(_fit)


func _fit() -> void:
	var sz := get_viewport_rect().size
	var s := minf(sz.x / 1000.0, sz.y / 640.0)
	_panel.scale = Vector2(s, s)
	_panel.pivot_offset = _panel.size * 0.5
	_panel.position = sz * 0.5 - _panel.size * 0.5


func exit_training() -> void:
	PlayerInput.enabled = true
	PlayerInput.reset()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


func open() -> void:
	visible = true
	PlayerInput.enabled = false
	PlayerInput.reset()
	PlayerInput.release_mouse()
	_fit()


func close() -> void:
	visible = false
	PlayerInput.enabled = true
	closed.emit()


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	return b


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 0.55, 0.5))
	return l


## Simple agent list: one row per agent (name + role), tap to switch.
func _build_agents() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Agents"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	scroll.add_child(v)
	var current := str(player.agent_id) if "agent_id" in player else ""
	for id in GameData.agent_order:
		var a := GameData.agent(id)
		var row := Button.new()
		row.text = "   %s" % a.name
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size = Vector2(0, 58)
		row.add_theme_font_size_override("font_size", 22)
		var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.13, 0.14, 0.17) if id != current else Color(0.22, 0.24, 0.3)
		sb.border_width_left = 6
		sb.border_color = Color(float(pal[0]), float(pal[1]), float(pal[2]))
		sb.set_corner_radius_all(6)
		row.add_theme_stylebox_override("normal", sb)
		row.add_theme_stylebox_override("hover", sb)
		row.add_theme_stylebox_override("pressed", sb)
		var role := Label.new()
		role.text = str(a.role).to_upper() + ("   •   SELECTED" if id == current else "") + "   "
		role.add_theme_font_size_override("font_size", 16)
		role.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
		role.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		role.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		role.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		role.offset_left = -300
		role.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(role)
		var aid: String = id
		row.pressed.connect(func():
			range_ctl.set_agent(aid)
			close())
		v.add_child(row)
	return scroll


func _build_armory() -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = "Armory"
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 10)
	scroll.add_child(v)
	var free := Label.new()
	free.text = "Training has unlimited credits: every weapon and shield is free."
	free.add_theme_font_size_override("font_size", 17)
	free.add_theme_color_override("font_color", Color(0.45, 1.0, 0.65))
	v.add_child(free)
	for slot in ["primary", "sidearm"]:
		v.add_child(_section("PRIMARY WEAPONS" if slot == "primary" else "SIDEARMS"))
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		v.add_child(grid)
		for def in GameData.weapons_for_slot(slot):
			var id: String = def["id"]
			var b := _button("%s\n%s  •  FREE" % [def["name"], def["category"]], func():
				player.weapons.give(id)
				player.weapons.equip(0 if slot == "primary" else 1, true)
				Events.toast.emit("%s equipped" % def["name"]))
			b.custom_minimum_size = Vector2(205, 78)
			grid.add_child(b)
	v.add_child(_section("YOUR ARMOR"))
	var arow := HBoxContainer.new()
	v.add_child(arow)
	for kind in ["none", "light", "heavy"]:
		var k: String = kind
		var b := _button(k.capitalize() + " (%d)" % GameData.armor_value(k), func():
			player.set_armor_kind(k)
			Events.toast.emit("Armor: %s" % k))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		arow.add_child(b)
	return scroll


func _build_range() -> Control:
	var v := VBoxContainer.new()
	v.name = "Range"
	v.add_theme_constant_override("separation", 12)
	v.add_child(_section("TARGET ARMOR"))
	var row := HBoxContainer.new()
	v.add_child(row)
	for kind in ["none", "light", "heavy"]:
		var k: String = kind
		var b := _button(k.capitalize(), func():
			range_ctl.set_bot_armor(k)
			Events.toast.emit("Targets: %s armor" % k))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	v.add_child(_section("TARGET MOVEMENT"))
	var strafe := CheckButton.new()
	strafe.text = "Strafing targets in lanes"
	strafe.add_theme_font_size_override("font_size", 20)
	strafe.button_pressed = true
	strafe.toggled.connect(func(on): range_ctl.set_bots_strafe(on))
	v.add_child(strafe)
	v.add_child(_section("AMMO & ABILITIES"))
	var inf := CheckButton.new()
	inf.text = "Unlimited: magazines and ability charges always stay full"
	inf.add_theme_font_size_override("font_size", 20)
	inf.button_pressed = Settings.infinite_ammo
	inf.toggled.connect(func(on):
		Settings.infinite_ammo = on
		Settings.save_settings()
		if on and player.weapons:
			player.weapons.refill_mags()
		if on and player.kit:
			player.kit.fill_for_training()
		Events.toast.emit("Unlimited ammo & abilities %s" % ("ON" if on else "OFF")))
	v.add_child(inf)
	v.add_child(_section("DUEL BOT"))
	var duel := CheckButton.new()
	duel.text = "Red duel bot shoots back (arena on the right)"
	duel.add_theme_font_size_override("font_size", 20)
	duel.button_pressed = true
	duel.toggled.connect(func(on): range_ctl.set_duel_bot(on))
	v.add_child(duel)
	v.add_child(_button("RESET POSITION", func():
		player.respawn()
		close()))
	return v


func _slider(label: String, min_v: float, max_v: float, step: float, value: float, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(280, 0)
	l.add_theme_font_size_override("font_size", 19)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(420, 44)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s)
	var val := Label.new()
	val.text = "%.2f" % value
	val.custom_minimum_size = Vector2(70, 0)
	val.add_theme_font_size_override("font_size", 19)
	h.add_child(val)
	s.value_changed.connect(func(x):
		val.text = "%.2f" % x
		cb.call(x)
		Settings.save_settings())
	return h


func _build_settings() -> Control:
	var v := VBoxContainer.new()
	v.name = "Settings"
	v.add_theme_constant_override("separation", 10)
	v.add_child(_slider("Look sensitivity", 0.2, 3.0, 0.05, Settings.look_sensitivity, func(x): Settings.look_sensitivity = x))
	v.add_child(_slider("Aim (ADS) sensitivity", 0.2, 1.5, 0.05, Settings.ads_sensitivity, func(x): Settings.ads_sensitivity = x))
	v.add_child(_slider("Button size", 0.7, 1.4, 0.05, Settings.button_scale, func(x): Settings.button_scale = x))
	v.add_child(_slider("Controls opacity", 0.2, 1.0, 0.05, Settings.controls_opacity, func(x): Settings.controls_opacity = x))
	v.add_child(_slider("Crosshair height", 0.0, Player.AIM_RAISE_MAX, 0.5, Settings.crosshair_height, func(x): Settings.crosshair_height = x))
	var climb := CheckButton.new()
	climb.name = "CrosshairFollowsSpray"
	climb.text = "Crosshair and scope move with your spray"
	climb.add_theme_font_size_override("font_size", 19)
	climb.button_pressed = Settings.crosshair_follows_spray
	climb.toggled.connect(func(on):
		Settings.crosshair_follows_spray = on
		Settings.save_settings())
	v.add_child(climb)
	var all_b := Button.new()
	all_b.text = "ALL SETTINGS / EDIT BUTTON LAYOUT"
	all_b.custom_minimum_size = Vector2(420, 56)
	all_b.add_theme_font_size_override("font_size", 19)
	all_b.pressed.connect(func():
		var screen := SettingsScreen.open(get_tree().current_scene)
		screen.tree_exited.connect(func(): climb.set_pressed_no_signal(Settings.crosshair_follows_spray)))
	v.add_child(all_b)
	var q := HBoxContainer.new()
	var ql := Label.new()
	ql.text = "Graphics quality"
	ql.custom_minimum_size = Vector2(280, 0)
	ql.add_theme_font_size_override("font_size", 19)
	q.add_child(ql)
	for i in 3:
		var idx := i
		var b := _button(["Low", "Medium", "High"][i], func():
			Settings.quality = idx
			Settings.save_settings()
			range_ctl.apply_quality()
			Events.toast.emit("Graphics: %s" % ["Low", "Medium", "High"][idx]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(b)
	v.add_child(q)
	var fps := CheckButton.new()
	fps.text = "Show FPS"
	fps.add_theme_font_size_override("font_size", 19)
	fps.button_pressed = Settings.show_fps
	fps.toggled.connect(func(on):
		Settings.show_fps = on
		Settings.save_settings())
	v.add_child(fps)
	return v
