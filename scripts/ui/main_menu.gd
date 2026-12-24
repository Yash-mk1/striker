extends Control
## The lobby. One line of tabs on top (PLAY, FRIENDS, TRAINING, ARMORY, SHOP, AGENTS, CAREER), the plaza in the middle, and the
## play card in the bottom corner: the mode you queue for, its settings, and PLAY. Tapping the mode opens the picker
## (Swiftplay, Standard, Blitz, Deathmatch and Basics, the tutorial).
## Nobody stands on the stage until you play: PLAY, choose an agent, LOCK IN, the match loads. Deathmatch goes straight in.

const YELLOW := Color(1.0, 0.9, 0.12)
const INK := Color(0.05, 0.06, 0.09)
const GLASS := Color(0.05, 0.07, 0.11, 0.84)
const HEADER_H := 62

var _mode := "swiftplay"
var _side := "random"
var _diff := "normal"
var _map := "random"
var _agent := ""
var _groups: Dictionary = {}

var _stage: LobbyStage
var _card_glyph: ModeGlyph
var _card_title: Label
var _card_pill: Button
var _picker: Control
var _purse: Control


func _exit_tree() -> void:
	Sfx.fade_theme()


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.release_mouse()
	_agent = ""        # nobody on the stage until PLAY
	var last: Dictionary = Settings.play_choice
	_mode = str(last.get("mode", _mode)) if _known(str(last.get("mode", _mode))) else "swiftplay"
	_side = str(last.get("side", _side))
	_diff = str(last.get("diff", _diff))
	_map = str(last.get("map", _map))
	if PrepareGame.wanted():
		_offer_prepare.call_deferred()
	else:
		_offer_tutorial.call_deferred()
	_stage = LobbyStage.new()
	_stage.empty_text = "PRESS PLAY"
	add_child(_stage)
	_stage.screen_shift = 0.0
	_refresh_stage()
	add_child(_header())
	add_child(_play_card())
	_picker = _mode_picker()
	_picker.visible = false
	add_child(_picker)
	_refresh_card()


func _known(id: String) -> bool:
	return MODE_CARDS.any(func(m): return m[0] == id)


static func _box(col: Color, radius: int, pad := Vector4(0, 0, 0, 0)) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad.x
	sb.content_margin_top = pad.y
	sb.content_margin_right = pad.z
	sb.content_margin_bottom = pad.w
	return sb


static func _skin(b: Button, normal: StyleBox, lit: StyleBox, ink := Color.WHITE, ink_lit := Color.WHITE) -> void:
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for st in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, lit)
	b.add_theme_color_override("font_color", ink)
	for st in ["font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(st, ink_lit)


# ------------------------------------------------------------------ header

func _header() -> Control:
	var bar := PanelContainer.new()
	bar.name = "Header"
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.custom_minimum_size = Vector2(0, HEADER_H)
	bar.add_theme_stylebox_override("panel", _box(Color(0.03, 0.045, 0.08, 0.88), 0, Vector4(22, 6, 14, 6)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	bar.add_child(row)
	var logo := Label.new()
	logo.text = "IRONX"
	logo.add_theme_font_size_override("font_size", 32)
	logo.add_theme_color_override("font_color", Color(1, 0.4, 0.35))
	row.add_child(logo)
	row.add_child(_gap(14))
	for t in [["PLAY", "PlayTab", func(): _close_picker()],
			["FRIENDS", "FriendsButton", func(): LoadingScreen.go(get_tree(), "res://scenes/lobby.tscn")],
			["TRAINING", "TrainingButton", func(): LoadingScreen.go(get_tree(), "res://scenes/range.tscn")],
			["ARMORY", "SkinsButton", func(): SkinsPanel.open(self)],
			["SHOP", "ShopButton", open_shop],
			["AGENTS", "AgentsButton", open_agent_select],
			["CAREER", "CareerButton", func(): CareerScreen.open(self)]]:
		row.add_child(_tab(t[0], t[1], t[2], t[0] == "PLAY"))
	_shop_icon(row.get_node("ShopButton"))
	var fill := Control.new()
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(fill)
	var who := VBoxContainer.new()
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	who.add_theme_constant_override("separation", -3)
	var nm := Label.new()
	nm.name = "PlayerName"
	nm.text = Settings.player_name
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	nm.add_theme_font_size_override("font_size", 18)
	who.add_child(nm)
	var lv := Career.level()
	var lvl := Label.new()
	lvl.name = "CareerLevel"
	lvl.text = "LEVEL %d  •  %s" % [lv, Career.title_for(lv).to_upper()]
	lvl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lvl.add_theme_font_size_override("font_size", 13)
	lvl.add_theme_color_override("font_color", Color(1, 0.82, 0.35))
	who.add_child(lvl)
	_purse = ShopPanel.coin_pill(20)
	row.add_child(_purse)
	if not Online.changed.is_connected(_refresh_purse):
		Online.changed.connect(_refresh_purse)
	row.add_child(_gap(16))
	row.add_child(who)
	row.add_child(_gap(10))
	var gear := Button.new()
	gear.name = "SettingsButton"
	gear.custom_minimum_size = Vector2(50, 50)
	_skin(gear, _box(Color(1, 1, 1, 0.1), 10), _box(Color(1, 1, 1, 0.24), 10))
	gear.pressed.connect(open_settings)
	var g := ModeGlyph.new("gear")
	g.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 13)
	gear.add_child(g)
	row.add_child(gear)
	return bar


## A small gold crate in front of the word SHOP.
func _shop_icon(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := b.get_theme_stylebox(st).duplicate() as StyleBoxFlat
		sb.content_margin_left = 44
		b.add_theme_stylebox_override(st, sb)
	var g := ModeGlyph.new("crate", Color(1, 0.82, 0.35))
	g.name = "ShopIcon"
	g.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	g.offset_left = 13
	g.offset_right = 37
	g.offset_top = -12
	g.offset_bottom = 12
	b.add_child(g)


func open_settings() -> SettingsScreen:
	var s := SettingsScreen.open(self)
	s.tree_exited.connect(_refresh_name)
	return s


## The name can be changed in Settings while this menu is up: the corner and the stage show it at once.
func _refresh_name() -> void:
	if not is_inside_tree():
		return
	var nm := find_child("PlayerName", true, false) as Label
	if nm == null or nm.text == Settings.player_name:
		return
	nm.text = Settings.player_name
	_refresh_stage()
	Online.sync()


func open_shop() -> ShopPanel:
	var s := ShopPanel.open(self)
	s.tree_exited.connect(_refresh_purse)
	return s


func _refresh_purse() -> void:
	if is_inside_tree() and is_instance_valid(_purse):
		(_purse.get_node("Coins") as Label).text = ShopPanel.number(Crates.coins())


func _gap(w: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(w, 0)
	return c


func _tab(text: String, node_name: String, cb: Callable, active := false) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(0, 46)
	b.add_theme_font_size_override("font_size", 20)
	var pad := Vector4(15, 4, 15, 4)
	if active:
		_skin(b, _box(Color.WHITE, 9, pad), _box(Color(0.9, 0.93, 1.0), 9, pad), INK, INK)
	else:
		_skin(b, _box(Color(1, 1, 1, 0.0), 9, pad), _box(Color(1, 1, 1, 0.16), 9, pad), Color(1, 1, 1, 0.86))
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ play card (bottom right)

func _play_card() -> Control:
	var p := PanelContainer.new()
	p.name = "PlayCard"
	p.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	p.offset_right = -22
	p.offset_bottom = -20
	p.custom_minimum_size = Vector2(420, 0)
	p.add_theme_stylebox_override("panel", _box(GLASS, 16, Vector4(14, 10, 14, 14)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 9)
	p.add_child(v)
	# The mode: tap to change it.
	var mode := Button.new()
	mode.name = "ChangeMode"
	mode.custom_minimum_size = Vector2(0, 62)
	_skin(mode, _box(Color(1, 1, 1, 0.0), 10), _box(Color(1, 1, 1, 0.1), 10))
	mode.pressed.connect(open_picker)
	v.add_child(mode)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode.add_child(row)
	_card_glyph = ModeGlyph.new()
	_card_glyph.custom_minimum_size = Vector2(50, 50)
	_card_glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_card_glyph)
	_card_title = Label.new()
	_card_title.name = "CardTitle"
	_card_title.add_theme_font_size_override("font_size", 31)
	_card_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_card_title)
	var chg := Label.new()
	chg.text = "CHANGE  ›"
	chg.add_theme_font_size_override("font_size", 15)
	chg.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	chg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chg)
	_card_pill = Button.new()
	_card_pill.name = "CardPill"
	_card_pill.custom_minimum_size = Vector2(0, 38)
	_card_pill.add_theme_font_size_override("font_size", 16)
	_skin(_card_pill, _box(Color(0.35, 0.39, 0.46, 0.95), 9), _box(Color(0.44, 0.49, 0.57, 0.95), 9))
	_card_pill.pressed.connect(open_picker)
	v.add_child(_card_pill)
	var play := Button.new()
	play.name = "PlayButton"
	play.text = "PLAY"
	play.custom_minimum_size = Vector2(0, 84)
	play.add_theme_font_size_override("font_size", 40)
	_skin(play, _box(YELLOW, 13), _box(YELLOW.lightened(0.35), 13), INK, INK)
	play.pressed.connect(func(): pick_mode(_mode))
	v.add_child(play)
	return p


func _refresh_card() -> void:
	var m := _card(_mode)
	_card_glyph.id = _mode
	_card_glyph.color = m[3]
	_card_title.text = m[1]
	if _mode == "basics":
		_card_pill.text = "TUTORIAL  •  2 MINUTES"
	else:
		var bits: Array = ["%s BOTS" % _diff.to_upper(), "RANDOM MAP" if _map == "random" else MapLayouts.map_name(_map).to_upper()]
		if _mode != "deathmatch":
			bits.append({"attack": "ATTACK", "defend": "DEFEND"}.get(_side, "RANDOM SIDE"))
		_card_pill.text = "  /  ".join(bits)
	if _picker:
		for md in MODE_CARDS:
			var b := _picker.find_child("Mode_" + md[0], true, false) as Button
			if b:
				b.set_pressed_no_signal(md[0] == _mode)
		var opt := _picker.find_child("Options", true, false) as Control
		opt.modulate.a = 0.35 if _mode == "basics" else 1.0
		(opt.find_child("Row_side", true, false) as Control).visible = _mode != "deathmatch"


func _card(id: String) -> Array:
	for md in MODE_CARDS:
		if md[0] == id:
			return md
	return MODE_CARDS[0]


# ------------------------------------------------------------------ mode picker

func open_picker() -> void:
	_refresh_card()
	_picker.visible = true


func _close_picker() -> void:
	_picker.visible = false


func _mode_picker() -> Control:
	var root := Control.new()
	root.name = "ModePicker"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_top = HEADER_H
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.94)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 40)
	m.add_theme_constant_override("margin_top", 18)
	m.add_theme_constant_override("margin_bottom", 20)
	root.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	m.add_child(v)
	v.add_child(_section("SELECT A MODE", 26))
	var cards := HBoxContainer.new()
	cards.name = "ModeCards"
	cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cards.add_theme_constant_override("separation", 12)
	var group := ButtonGroup.new()
	for md in MODE_CARDS:
		cards.add_child(_mode_card(md, group))
	v.add_child(cards)
	var opt := HBoxContainer.new()
	opt.name = "Options"
	opt.add_theme_constant_override("separation", 22)
	for o in [["BOTS", "diff", [["easy", "Easy"], ["normal", "Normal"], ["hard", "Hard"]], _diff],
			["MAP", "map", [["foundry", "Foundry"], ["monsoon", "Monsoon"], ["random", "Random"]], _map],
			["YOUR SIDE", "side", [["attack", "Attack"], ["defend", "Defend"], ["random", "Random"]], _side]]:
		var c := VBoxContainer.new()
		c.name = "Row_" + o[1]
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.add_theme_constant_override("separation", 5)
		c.add_child(_section(o[0], 15))
		c.add_child(_choice(o[1], o[2], o[3]))
		opt.add_child(c)
	v.add_child(opt)
	var done := Button.new()
	done.name = "PickerDone"
	done.text = "SELECT"
	done.custom_minimum_size = Vector2(300, 62)
	done.size_flags_horizontal = Control.SIZE_SHRINK_END
	done.add_theme_font_size_override("font_size", 25)
	_skin(done, _box(YELLOW, 11), _box(YELLOW.lightened(0.35), 11), INK, INK)
	done.pressed.connect(_close_picker)
	done.add_to_group("go_back")
	v.add_child(done)
	return root


## Browse the agents (top-right AGENTS button): inspect abilities and lore. Nothing is picked here;
## you choose your agent after tapping a mode.
func open_agent_select() -> AgentSelect:
	return AgentSelect.open(self, {"current": GameData.agent_order[0], "browse": true})


const MODE_CARDS := [
	["swiftplay", "SWIFTPLAY", "First to 5", Color(0.3, 0.75, 1.0), "Two teams of 5 on a quick match. Guns and abilities from the shop every round."],
	["standard", "STANDARD", "First to 13", Color(1.0, 0.42, 0.36), "The full match. Plant the Core or stop it, save credits, swap sides at half time."],
	["blitz", "BLITZ", "First to 4", Color(1.0, 0.7, 0.25), "No shop: everyone gets the same random gun each round. Short and loud."],
	["deathmatch", "DEATHMATCH", "Free for all", Color(0.62, 0.9, 0.45), "Everyone for themselves, no abilities. You drop straight in and respawn."],
	["basics", "BASICS", "How to play", Color(0.72, 0.62, 1.0), "Move, aim, shoot, reload and use an ability, one step at a time. New here? Start with this."],
]


func _mode_card(md: Array, group: ButtonGroup) -> Button:
	var color: Color = md[3]
	var b := Button.new()
	b.name = "Mode_" + md[0]
	b.toggle_mode = true
	b.button_group = group
	b.clip_contents = true
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var n := _box(Color(color.r * 0.16, color.g * 0.16, color.b * 0.16 + 0.03, 0.96), 14)
	n.border_color = Color(color, 0.35)
	n.set_border_width_all(2)
	var on := _box(Color(color.r * 0.34, color.g * 0.34, color.b * 0.34 + 0.03, 0.98), 14)
	on.border_color = Color.WHITE
	on.set_border_width_all(4)
	_skin(b, n, on)
	b.add_theme_stylebox_override("hover", n)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 16)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 4)
	b.add_child(v)
	var g := ModeGlyph.new(md[0], color)
	g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	g.custom_minimum_size = Vector2(0, 70)
	v.add_child(g)
	for t in [[md[1], 25, Color.WHITE], [str(md[2]).to_upper(), 15, color], [md[4], 15, Color(1, 1, 1, 0.72)]]:
		var l := Label.new()
		l.text = t[0]
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_size_override("font_size", t[1])
		l.add_theme_color_override("font_color", t[2])
		if t[0] == md[4]:
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size = Vector2(0, 104)
		v.add_child(l)
	b.pressed.connect(select_mode.bind(md[0]))
	return b


## Tap a card: that is the mode PLAY starts.
func select_mode(id: String) -> void:
	_mode = id
	_remember()
	_refresh_card()


func _remember() -> void:
	Settings.play_choice = {"mode": _mode, "side": _side, "diff": _diff, "map": _map}
	Settings.save_settings()


## PLAY: choose your agent; LOCK IN starts the match once the lock-in has played. Nobody has abilities in Deathmatch,
## so there is nothing to choose: you go straight in as the agent you played last. Basics is the tutorial.
func pick_mode(mode: String) -> AgentSelect:
	_mode = mode
	_close_picker()
	_refresh_card()
	if mode == "basics":
		open_tutorial()
		return null
	if mode == "deathmatch":
		_agent = Settings.last_agent if GameData.agents.has(Settings.last_agent) else str(GameData.agent_order.pick_random())
		_start_match()
		return null
	_agent = ""
	var sel := AgentSelect.open(self, {"current": "", "mode_title": _mode_title(mode), "on_lock": func(id: String):
		_agent = id
		Settings.last_agent = id
		Settings.save_settings()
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


func _section(t: String, size_ := 18) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", Color(1, 1, 1, 0.92 if size_ > 20 else 0.6))
	return l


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
		_skin(b, _box(Color(1, 1, 1, 0.1), 9), _box(Color.WHITE, 9), Color(1, 1, 1, 0.9), INK)
		b.add_theme_stylebox_override("hover", _box(Color(1, 1, 1, 0.1), 9))
		b.add_theme_color_override("font_hover_color", Color(1, 1, 1, 0.9))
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
	_remember()
	_refresh_card()


func _start_match() -> void:
	Net.leave()
	GameData.match_setup = {"mode": _mode, "side": _side, "difficulty": _diff, "human": true, "human_name": Settings.player_name, "agent": _agent,
		"map": MapLayouts.resolve(_map)}
	LoadingScreen.go(get_tree(), "res://scenes/match.tscn")


## Android Back: the mode picker closes first.
func back_first() -> bool:
	if _picker and _picker.visible:
		_close_picker()
		return true
	return false


## Android Back with nothing open (see Back).
func on_back() -> void:
	Back.ask_exit()


func open_tutorial() -> void:
	Net.leave()
	GameData.start_tutorial = true
	LoadingScreen.go(get_tree(), "res://scenes/range.tscn")


## A new version on this phone: offer to get everything ready (waits for the opening screen to lift). NOT NOW goes on
## to the tutorial offer; after YES this menu opens afresh and makes that offer itself.
func _offer_prepare() -> void:
	while is_inside_tree() and get_tree().root.get_node_or_null("LoadingScreen") != null:
		await get_tree().process_frame
	if is_inside_tree() and PrepareGame.wanted() and get_tree().root.get_node_or_null("PrepareGame") == null:
		PrepareGame.ask(get_tree(), func(): if is_inside_tree(): _offer_tutorial())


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
	l.text = "New to IRONX?\nTake the 2-minute basics: moving, shooting, abilities and how a match works."
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 22)
	v.add_child(l)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var go := _small_button("START", open_tutorial)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(go)
	var later := _small_button("NOT NOW", func():
		Settings.tutorial_done = true
		Settings.save_settings()
		layer.queue_free())
	later.add_to_group("go_back")
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(later)
