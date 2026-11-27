extends Control
## Main menu: start a bot match (mode, side, difficulty) or open the practice range.

var _mode := "swiftplay"
var _side := "random"
var _diff := "normal"
var _agent := ""
var _groups: Dictionary = {}


var _stage: LobbyStage
var _agent_buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.release_mouse()
	_agent = GameData.agent_order[0]
	# 3D lobby: your agent centre stage, the rest of the squad behind.
	_stage = LobbyStage.new()
	add_child(_stage)
	_stage.screen_shift = 0.32
	_refresh_stage()

	# Left panel: play options
	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.04, 0.05, 0.07, 0.82)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 22
	psb.content_margin_right = 22
	psb.content_margin_top = 16
	psb.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", psb)
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 18
	panel.offset_top = 18
	panel.offset_bottom = -18
	panel.offset_right = 18 + 470
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 10)
	scroll.add_child(col)

	var title := Label.new()
	title.text = "STRIKEFIVE"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	col.add_child(title)
	var sub := Label.new()
	sub.text = "5v5 tactical shooter  •  v%s" % ProjectSettings.get_setting("application/config/version", "")
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	col.add_child(sub)
	col.add_child(_big_button("START MATCH", Color(1, 0.33, 0.3), _start_match))
	col.add_child(_section("BOT MATCH"))
	col.add_child(_choice("mode", [["swiftplay", "Swiftplay"], ["standard", "Standard"]], _mode))
	col.add_child(_choice("side", [["attack", "Attack"], ["defend", "Defend"], ["random", "Random"]], _side))
	col.add_child(_choice("diff", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]], _diff))
	col.add_child(_section("MORE"))
	col.add_child(_big_button("PLAY WITH FRIENDS", Color(0.85, 0.55, 0.2), func():
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")))
	col.add_child(_big_button("TRAINING", Color(0.25, 0.6, 0.7), func():
		get_tree().change_scene_to_file("res://scenes/range.tscn")))

	# Top right: settings + credits
	var tr := HBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.offset_top = 18
	tr.offset_right = -18
	tr.add_theme_constant_override("separation", 10)
	add_child(tr)
	var credits := _small_button("CREDITS", _show_credits)
	tr.add_child(credits)
	var gear := _small_button("SETTINGS", func(): SettingsScreen.open(self))
	tr.add_child(gear)

	# Bottom: agent picker strip
	var strip_bg := PanelContainer.new()
	var ssb := psb.duplicate() as StyleBoxFlat
	ssb.content_margin_top = 10
	ssb.content_margin_bottom = 10
	strip_bg.add_theme_stylebox_override("panel", ssb)
	strip_bg.anchor_left = 0.0
	strip_bg.anchor_right = 1.0
	strip_bg.anchor_top = 1.0
	strip_bg.anchor_bottom = 1.0
	strip_bg.offset_left = 18 + 470 + 16
	strip_bg.offset_right = -18
	strip_bg.offset_top = -112
	strip_bg.offset_bottom = -18
	add_child(strip_bg)
	var sscroll := ScrollContainer.new()
	sscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_bg.add_child(sscroll)
	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 8)
	sscroll.add_child(strip)
	var group := ButtonGroup.new()
	for id in GameData.agent_order:
		var a := GameData.agent(id)
		var b := Button.new()
		b.text = "%s\n%s" % [a.name, a.role]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = id == _agent
		b.custom_minimum_size = Vector2(124, 70)
		b.add_theme_font_size_override("font_size", 17)
		var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.13, 0.16)
		sb.border_width_bottom = 4
		sb.border_color = Color(float(pal[0]), float(pal[1]), float(pal[2]))
		sb.set_corner_radius_all(8)
		var sbp := sb.duplicate() as StyleBoxFlat
		sbp.bg_color = Color(0.25, 0.27, 0.33)
		sbp.border_width_top = 2
		sbp.border_width_left = 2
		sbp.border_width_right = 2
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sbp)
		b.add_theme_stylebox_override("pressed", sbp)
		var v: String = id
		b.pressed.connect(func():
			_agent = v
			_refresh_stage())
		strip.add_child(b)
		_agent_buttons[id] = b


## Your agent centre stage; the next agents in the roster fill the squad pads.
func _refresh_stage() -> void:
	var line := [{"agent": _agent, "name": Settings.player_name, "team": 0}]
	for id in GameData.agent_order:
		if id != _agent and line.size() < 5:
			line.append({"agent": id, "name": "", "team": 0})
	_stage.set_lineup(line)


func _small_button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(150, 54)
	b.add_theme_font_size_override("font_size", 18)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.82)
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.pressed.connect(cb)
	return b


func _section(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 0.6, 0.55))
	return l


func _big_button(t: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 64)
	b.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = color.lightened(0.15)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.pressed.connect(cb)
	return b


## A row of toggle buttons; long lists (e.g. agents) wrap into rows of 4.
func _choice(key: String, options: Array, current: String) -> Container:
	var row: Container
	if options.size() > 4:
		var grid := GridContainer.new()
		grid.columns = 4
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		row = grid
	else:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		row = hb
	var group := ButtonGroup.new()
	_groups[key] = group
	for o in options:
		var b := Button.new()
		b.text = o[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = o[0] == current
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		var v: String = o[0]
		b.pressed.connect(_set_choice.bind(key, v))
		row.add_child(b)
	return row


func _set_choice(key: String, v: String) -> void:
	if key == "mode":
		_mode = v
	elif key == "side":
		_side = v
	elif key == "agent":
		_agent = v
	else:
		_diff = v


func _start_match() -> void:
	Net.leave()
	GameData.match_setup = {"mode": _mode, "side": _side, "difficulty": _diff, "human": true, "human_name": Settings.player_name, "agent": _agent}
	get_tree().change_scene_to_file("res://scenes/match.tscn")


## Credits for the supplied 3D models (CC-BY 4.0 requires naming the authors).
func _show_credits() -> void:
	var f := FileAccess.open("res://data/credits.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text()) if f else {}
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.96)
	panel.add_theme_stylebox_override("panel", sb)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_child(box)
	panel.add_child(margin)
	var title := Label.new()
	title.text = "CREDITS"
	title.add_theme_font_size_override("font_size", 30)
	box.add_child(title)
	var text := RichTextLabel.new()
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_font_size_override("normal_font_size", 18)
	var lines := [str(data.get("note", "")), ""]
	for m in data.get("models", []):
		lines.append("%s  —  \"%s\" by %s  (%s)  %s" % [m.used_for, m.title, m.author, m.license, m.source])
	lines.append("")
	lines.append("Agents, maps, effects and sounds: made for this game.")
	text.text = "\n".join(lines)
	box.add_child(text)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(200, 60)
	close.pressed.connect(panel.queue_free)
	box.add_child(close)
	add_child(panel)
