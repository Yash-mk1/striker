extends Control
## Main menu: start a bot match (mode, side, difficulty) or open the practice range.

var _mode := "swiftplay"
var _side := "random"
var _diff := "normal"
var _agent := ""
var _groups: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.release_mouse()
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var stripe := ColorRect.new()
	stripe.color = Color(1, 0.33, 0.3)
	stripe.set_anchors_preset(Control.PRESET_TOP_WIDE)
	stripe.custom_minimum_size = Vector2(0, 6)
	add_child(stripe)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	center.add_child(col)

	var title := Label.new()
	title.text = "STRIKEFIVE"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	col.add_child(title)
	var sub := Label.new()
	sub.text = "5v5 tactical shooter  •  private build v%s" % ProjectSettings.get_setting("application/config/version", "")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 18)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	col.add_child(sub)

	col.add_child(_section("BOT MATCH"))
	col.add_child(_choice("mode", [["swiftplay", "Swiftplay (first to 5)"], ["standard", "Standard (first to 13)"]], _mode))
	col.add_child(_choice("side", [["attack", "Attack first"], ["defend", "Defend first"], ["random", "Random"]], _side))
	col.add_child(_choice("diff", [["easy", "Easy bots"], ["normal", "Normal bots"], ["hard", "Hard bots"]], _diff))
	var agent_opts := []
	for id in GameData.agent_order:
		agent_opts.append([id, "%s (%s)" % [GameData.agent(id).name, GameData.agent(id).role]])
	_agent = GameData.agent_order[0]
	col.add_child(_choice("agent", agent_opts, _agent))
	var start := _big_button("START MATCH", Color(1, 0.33, 0.3), _start_match)
	col.add_child(start)
	col.add_child(_section("MULTIPLAYER"))
	col.add_child(_big_button("PLAY WITH FRIENDS  (same Wi-Fi / hotspot)", Color(0.85, 0.55, 0.2), func():
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")))
	col.add_child(_section("TRAINING"))
	col.add_child(_big_button("TRAINING  (ranges • unlimited credits)", Color(0.25, 0.6, 0.7), func():
		get_tree().change_scene_to_file("res://scenes/range.tscn")))
	var credits := Button.new()
	credits.text = "CREDITS"
	credits.flat = true
	credits.add_theme_font_size_override("font_size", 16)
	credits.pressed.connect(_show_credits)
	col.add_child(credits)
	resized.connect(func():
		var s := minf(size.x / 1100.0, size.y / 720.0)
		col.scale = Vector2.ONE * clampf(s, 0.6, 1.4)
		col.pivot_offset = col.size * 0.5)


func _section(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", Color(1, 0.6, 0.55))
	return l


func _big_button(t: String, color: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(620, 70)
	b.add_theme_font_size_override("font_size", 26)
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
		b.custom_minimum_size = Vector2(200, 54)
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
