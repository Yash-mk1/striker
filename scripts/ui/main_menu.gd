extends Control
## Main menu: start a bot match (mode, side, difficulty) or open the practice range.
## Nobody stands on the stage until you play: tap a mode, choose an agent, LOCK IN, the match loads.
## (Training skips agent select and starts as Aria.)

var _mode := "swiftplay"
var _side := "random"
var _diff := "normal"
var _map := "random"
var _agent := ""
var _groups: Dictionary = {}


var _stage: LobbyStage


func _exit_tree() -> void:
	Sfx.fade_theme()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.release_mouse()
	_agent = ""        # nobody on the stage until a mode is picked
	_offer_tutorial.call_deferred()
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
	title.text = "IRONX"
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	col.add_child(title)
	var sub := Label.new()
	sub.text = "5v5 tactical shooter  •  v%s" % ProjectSettings.get_setting("application/config/version", "")
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	col.add_child(sub)
	var lv := Career.level()
	var lvl := Label.new()
	lvl.name = "CareerLevel"
	lvl.text = "LEVEL %d  •  %s" % [lv, Career.title_for(lv).to_upper()]
	lvl.add_theme_font_size_override("font_size", 18)
	lvl.add_theme_color_override("font_color", Color(1, 0.82, 0.35))
	col.add_child(lvl)
	col.add_child(_section("PLAY  •  tap a mode, then choose your agent"))
	var modes := GridContainer.new()
	modes.name = "ModeCards"
	modes.columns = 2
	modes.add_theme_constant_override("h_separation", 8)
	modes.add_theme_constant_override("v_separation", 8)
	for md in MODE_CARDS:
		modes.add_child(_mode_card(md[0], md[1], md[2], md[3]))
	col.add_child(modes)
	col.add_child(_section("MATCH OPTIONS"))
	col.add_child(_choice("side", [["attack", "Attack"], ["defend", "Defend"], ["random", "Random"]], _side))
	col.add_child(_choice("diff", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]], _diff))
	col.add_child(_choice("map", [["foundry", "Foundry"], ["monsoon", "Monsoon"], ["random", "Random map"]], _map))
	var more := HBoxContainer.new()
	more.add_theme_constant_override("separation", 8)
	var friends := _big_button("FRIENDS", Color(0.85, 0.55, 0.2), func():
		LoadingScreen.go(get_tree(), "res://scenes/lobby.tscn"))
	friends.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more.add_child(friends)
	var training := _big_button("TRAINING", Color(0.25, 0.6, 0.7), func():
		LoadingScreen.go(get_tree(), "res://scenes/range.tscn"))
	training.name = "TrainingButton"
	training.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	more.add_child(training)
	col.add_child(more)

	# Top right: settings + credits
	var tr := HBoxContainer.new()
	tr.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tr.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tr.offset_top = 18
	tr.offset_right = -18
	tr.add_theme_constant_override("separation", 10)
	add_child(tr)
	var career := _small_button("CAREER  •  LV %d" % Career.level(), func(): CareerScreen.open(self))
	career.name = "CareerButton"
	tr.add_child(career)
	tr.add_child(_small_button("HOW TO PLAY", open_tutorial))
	var credits := _small_button("CREDITS", _show_credits)
	tr.add_child(credits)
	var gear := _small_button("SETTINGS", func(): SettingsScreen.open(self))
	tr.add_child(gear)
	var agents := _small_button("AGENTS", open_agent_select)
	agents.name = "AgentsButton"
	tr.add_child(agents)
	var skins := _small_button("ARMORY", func(): SkinsPanel.open(self))
	skins.name = "SkinsButton"
	tr.add_child(skins)



## Browse the agents (top-right AGENTS button): inspect abilities and lore. Nothing is picked here;
## you choose your agent after tapping a mode.
func open_agent_select() -> AgentSelect:
	return AgentSelect.open(self, {"current": GameData.agent_order[0], "browse": true})


const MODE_CARDS := [
	["swiftplay", "SWIFTPLAY", "First to 5  •  quick", Color(0.3, 0.75, 1.0)],
	["standard", "STANDARD", "First to 13  •  full match", Color(1.0, 0.42, 0.36)],
	["blitz", "BLITZ", "First to 4  •  no shop", Color(1.0, 0.76, 0.3)],
	["deathmatch", "DEATHMATCH", "Free for all", Color(0.62, 0.9, 0.45)],
]


func _mode_card(id: String, title: String, tag: String, color: Color) -> Button:
	var b := Button.new()
	b.name = "Mode_" + id
	b.text = "%s\n%s" % [title, tag]
	b.custom_minimum_size = Vector2(0, 76)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 17)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(color.r * 0.22, color.g * 0.22, color.b * 0.22, 0.92)
	sb.border_color = color
	sb.border_width_left = 6
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	b.add_theme_stylebox_override("normal", sb)
	var sbh := sb.duplicate() as StyleBoxFlat
	sbh.bg_color = Color(color.r * 0.4, color.g * 0.4, color.b * 0.4, 0.95)
	b.add_theme_stylebox_override("hover", sbh)
	b.add_theme_stylebox_override("pressed", sbh)
	b.pressed.connect(pick_mode.bind(id))
	return b


## Tap a mode: choose your agent; LOCK IN starts the match once the lock-in has played.
func pick_mode(mode: String) -> AgentSelect:
	_mode = mode
	_agent = ""
	var sel := AgentSelect.open(self, {"current": "", "mode_title": _mode_title(mode), "on_lock": func(id: String):
		_agent = id
		_refresh_stage()})
	sel.tree_exited.connect(func():
		if _agent != "" and is_inside_tree():
			_start_match())
	return sel


func _mode_title(mode: String) -> String:
	for md in MODE_CARDS:
		if md[0] == mode:
			return "%s  •  %s" % [md[1], "RANDOM MAP" if _map == "random" else MapLayouts.map_name(_map).to_upper()]
	return mode.to_upper()


## Nobody picked: empty pads, a hologram on the centre one. After LOCK IN: your agent centre stage.
func _refresh_stage() -> void:
	if _agent == "":
		_stage.set_lineup([{"agent": ""}, {"agent": ""}, {"agent": ""}, {"agent": ""}, {"agent": ""}])
		return
	_stage.set_lineup([{"agent": _agent, "name": Settings.player_name, "team": 0}])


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
	elif key == "map":
		_map = v
	else:
		_diff = v


func _start_match() -> void:
	Net.leave()
	GameData.match_setup = {"mode": _mode, "side": _side, "difficulty": _diff, "human": true, "human_name": Settings.player_name, "agent": _agent,
		"map": MapLayouts.resolve(_map)}
	LoadingScreen.go(get_tree(), "res://scenes/match.tscn")


## Credits for the supplied 3D models (CC-BY 4.0 requires naming the authors).
func _show_credits() -> void:
	var f := FileAccess.open("res://data/credits.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text()) if f else {}
	var panel := PanelContainer.new()
	panel.name = "CreditsPanel"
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
		lines.append("%s  —  \"%s\" by %s  (%s)  %s" % [m.weapon, m.title, m.author, m.license, m.url])
	lines.append("")
	lines.append("Agents, maps, effects and sounds: made for this game.")
	text.text = "\n".join(lines)
	box.add_child(text)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(200, 60)
	close.pressed.connect(panel.queue_free)
	close.add_to_group("go_back")
	box.add_child(close)
	add_child(panel)


## Android Back with nothing open (see Back).
func on_back() -> void:
	Back.ask_exit()


func open_tutorial() -> void:
	Net.leave()
	GameData.start_tutorial = true
	LoadingScreen.go(get_tree(), "res://scenes/range.tscn")


## First launch: offer the tutorial once.
func _offer_tutorial() -> void:
	if Settings.last_session_crashed:
		Settings.last_session_crashed = false
		var note := Label.new()
		note.text = "IRONX closed unexpectedly last time.  Settings > Profile > COPY ERROR LOG to share what happened."
		note.add_theme_font_size_override("font_size", 18)
		note.add_theme_color_override("font_color", Color(1, 0.7, 0.5))
		note.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		note.offset_top = 70
		note.grow_horizontal = Control.GROW_DIRECTION_BOTH
		add_child(note)
		get_tree().create_timer(10.0).timeout.connect(note.queue_free)
	if Settings.tutorial_done or Engine.is_editor_hint():
		return
	var layer := CanvasLayer.new()
	layer.layer = 45
	add_child(layer)
	var p := PanelContainer.new()
	p.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(620, 0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.96)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 24
	sb.content_margin_right = 24
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	p.add_theme_stylebox_override("panel", sb)
	layer.add_child(p)
	p.position -= Vector2(310, 120)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var l := Label.new()
	l.text = "New to IRONX?\nTake the 2-minute tutorial: moving, shooting, abilities and how a match works."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 22)
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var go := _small_button("START TUTORIAL", open_tutorial)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	var later := _small_button("NOT NOW", func():
		Settings.tutorial_done = true
		Settings.save_settings()
		layer.queue_free())
	later.add_to_group("go_back")
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(later)
