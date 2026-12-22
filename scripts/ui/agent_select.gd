class_name AgentSelect
extends Control
## Agent select + inspect, like a tactical-shooter lobby: portrait grid on the left, the agent big in the
## middle (drag to turn it), role / abilities on the right and a LOCK IN button. Agents a teammate
## already locked are crossed out. Used by the main menu and the friends room.
##
## opts: {current: String, taken: Callable(id) -> String (name of whoever took it, "" if free),
##        on_lock: Callable(id), mates: Callable() -> Array[String] (optional squad picks)}

signal locked(agent_id: String)
signal closed

const ROLE_TEXT := {
	"Assault": "Assault agents are self-reliant fraggers. They create their own openings and take the first fights.",
	"Recon": "Recon agents break up the enemy's hold with scouting and disruption so the team can push in.",
	"Control": "Control agents shape the map with smokes and walls, cutting sightlines to take space safely.",
	"Anchor": "Anchor agents lock down a site and flank with traps and barriers, and can bring teammates back.",
}
const ROLE_COLORS := {"Assault": Color(1, 0.55, 0.4), "Recon": Color(0.5, 0.85, 1), "Control": Color(0.7, 0.6, 1), "Anchor": Color(0.5, 1, 0.7)}

static var _portraits: Dictionary = {}   # agent id -> ImageTexture, rendered once per run

var _opts: Dictionary = {}
var _sel := ""
var _role_filter := ""
var _locked := false
var _stage: LobbyStage
var _tiles: Dictionary = {}
var _role_btns: Dictionary = {}
var _ab_btns: Dictionary = {}
var _sel_slot := "C"
var _grid: GridContainer
var _role_lbl: Label
var _name_lbl: Label
var _role_desc: Label
var _ab_name: Label
var _ab_icon: TextureRect
var _origin_lbl: Label
var _story_btn: Button
var story_panel: Control        # the open story page (null when closed)
var _ab_desc: Label
var _lock_btn: Button
var _squad_lbl: Label
var _drag_zone: Control


static func open(parent: Node, opts: Dictionary) -> AgentSelect:
	var layer := CanvasLayer.new()
	layer.layer = 40
	parent.add_child(layer)
	var s := AgentSelect.new()
	s._opts = opts
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_sel = str(_opts.get("current", ""))
	if not GameData.agents.has(_sel) or _taken_by(_sel) != "":
		_sel = _first_free()
	_stage = LobbyStage.new()
	add_child(_stage)
	_stage.solo = true
	# Dim the sides so the panels read, keep the middle clear for the agent.
	_build_left()
	_build_right()
	_drag_zone = Control.new()
	_drag_zone.anchor_left = 0.33
	_drag_zone.anchor_right = 0.67
	_drag_zone.anchor_top = 0.0
	_drag_zone.anchor_bottom = 0.86
	_drag_zone.mouse_filter = Control.MOUSE_FILTER_STOP
	_drag_zone.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventScreenDrag:
			_stage.drag((ev as InputEventScreenDrag).relative.x)
		elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_stage.drag((ev as InputEventMouseMotion).relative.x))
	add_child(_drag_zone)
	var hint := Label.new()
	hint.text = "drag to turn"
	hint.add_theme_font_size_override("font_size", 15)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.4))
	hint.anchor_left = 0.33
	hint.anchor_right = 0.67
	hint.anchor_top = 0.84
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	_build_bottom()
	if _opts.get("browse", false):
		_lock_btn.visible = false          # AGENTS button in the menu: look only, you pick after choosing a mode
	var mt := str(_opts.get("mode_title", ""))
	if mt != "":
		var head := Label.new()
		head.name = "ModeTitle"
		head.text = "%s\nCHOOSE YOUR AGENT" % mt
		head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		head.anchor_left = 0.33
		head.anchor_right = 0.67
		head.offset_top = 14
		head.add_theme_font_size_override("font_size", 20)
		head.add_theme_color_override("font_color", Color(1, 0.85, 0.6))
		head.add_theme_constant_override("outline_size", 6)
		head.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
		head.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(head)
	if Net.online:
		Net.lobby_changed.connect(_refresh)
	select(_sel)
	_render_portraits.call_deferred()
	_animate_open()


var _right_panel: PanelContainer
var _left_panel: PanelContainer


## Opening: side panels slide in, portrait tiles pop in one after another.
func _animate_open() -> void:
	var tw := create_tween().set_parallel(true)
	for pnl in [_left_panel, _right_panel]:
		if pnl:
			pnl.modulate.a = 0.0
			tw.tween_property(pnl, "modulate:a", 1.0, 0.3)
	var i := 0
	for id in GameData.agent_order:
		var b: Button = _tiles[id]
		b.modulate.a = 0.0
		tw.tween_property(b, "modulate:a", 1.0, 0.18).set_delay(0.08 + i * 0.035)
		i += 1
	_lock_btn.modulate.a = 0.0
	tw.tween_property(_lock_btn, "modulate:a", 1.0, 0.3).set_delay(0.3)


func _exit_tree() -> void:
	if Net.lobby_changed.is_connected(_refresh):
		Net.lobby_changed.disconnect(_refresh)


# ---------------------------------------------------------------------------------------------

func _taken_by(id: String) -> String:
	var f: Callable = _opts.get("taken", Callable())
	return str(f.call(id)) if f.is_valid() else ""


func _first_free() -> String:
	for id in GameData.agent_order:
		if _taken_by(id) == "":
			return id
	return GameData.agent_order[0]


func _panel(left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.06, 0.86)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	p.add_theme_stylebox_override("panel", sb)
	p.anchor_top = 0.0
	p.anchor_bottom = 1.0
	if left:
		p.anchor_left = 0.0
		p.anchor_right = 0.33
	else:
		p.anchor_left = 0.67
		p.anchor_right = 1.0
	return p


func _label(t: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _build_left() -> void:
	var p := _panel(true)
	_left_panel = p
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var top := HBoxContainer.new()
	var back := Button.new()
	back.text = "BACK"
	back.custom_minimum_size = Vector2(90, 44)
	back.add_theme_font_size_override("font_size", 18)
	back.pressed.connect(_close)
	back.add_to_group("go_back")
	top.add_child(back)
	var title := _label("  AGENT SELECT", 24)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	v.add_child(top)
	# Role filter
	var roles := HBoxContainer.new()
	roles.add_theme_constant_override("separation", 4)
	for r in ["", "Assault", "Recon", "Control", "Anchor"]:
		var b := Button.new()
		b.text = "ALL" if r == "" else str(r).substr(0, 3).to_upper()
		b.toggle_mode = true
		b.button_pressed = r == ""
		b.custom_minimum_size = Vector2(0, 40)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 15)
		var role: String = r
		b.pressed.connect(func(): _set_filter(role))
		roles.add_child(b)
		_role_btns[r] = b
	v.add_child(roles)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_grid)
	for id in GameData.agent_order:
		var a := GameData.agent(id)
		var b := Button.new()
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 98)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.expand_icon = true
		b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_font_size_override("font_size", 14)
		b.add_theme_constant_override("icon_max_width", 78)
		b.text = str(a.name)
		var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
		var accent := Color(float(pal[0]), float(pal[1]), float(pal[2]))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.11, 0.14)
		sb.border_width_bottom = 4
		sb.border_color = accent
		sb.set_corner_radius_all(6)
		var sbp := sb.duplicate() as StyleBoxFlat
		sbp.bg_color = Color(0.2, 0.22, 0.28)
		sbp.set_border_width_all(3)
		sbp.border_color = Color.WHITE
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sbp)
		b.add_theme_stylebox_override("pressed", sbp)
		b.add_theme_stylebox_override("disabled", sb)
		var aid: String = id
		b.pressed.connect(func():
			if aid != _sel:
				Sfx.play("agent_pick", -8.0)
			select(aid))
		_grid.add_child(b)
		_tiles[id] = b
	_refresh_tiles()


func _build_right() -> void:
	var p := _panel(false)
	_right_panel = p
	add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	_role_lbl = _label("", 18)
	v.add_child(_role_lbl)
	_name_lbl = _label("", 56)
	v.add_child(_name_lbl)
	var origin_row := HBoxContainer.new()
	origin_row.add_theme_constant_override("separation", 8)
	v.add_child(origin_row)
	_origin_lbl = _label("", 15, Color(1, 1, 1, 0.75))
	_origin_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_origin_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	origin_row.add_child(_origin_lbl)
	_story_btn = Button.new()
	_story_btn.name = "StoryButton"
	_story_btn.text = "STORY"
	_story_btn.custom_minimum_size = Vector2(92, 44)
	_story_btn.add_theme_font_size_override("font_size", 17)
	_story_btn.pressed.connect(show_story)
	origin_row.add_child(_story_btn)
	var ar := HBoxContainer.new()
	ar.add_theme_constant_override("separation", 6)
	v.add_child(ar)
	var group := ButtonGroup.new()
	for slot in ["C", "Q", "E", "X"]:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(0, 62)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 46)
		if slot == "X":
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(state, Color(1.0, 0.82, 0.35))
		var picked := StyleBoxFlat.new()          # clear gold frame on the ability being read
		picked.bg_color = Color(1, 1, 1, 0.14)
		picked.border_color = Color(1.0, 0.82, 0.35)
		picked.set_border_width_all(2)
		picked.set_corner_radius_all(4)
		picked.set_content_margin_all(6)
		for state in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(state, picked)
		var sl: String = slot
		b.pressed.connect(func(): _show_ability(sl))
		ar.add_child(b)
		_ab_btns[slot] = b
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	v.add_child(name_row)
	_ab_icon = TextureRect.new()
	_ab_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ab_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ab_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ab_icon.custom_minimum_size = Vector2(46, 46)
	_ab_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	name_row.add_child(_ab_icon)
	_ab_name = _label("", 19, Color(1, 0.85, 0.5))
	_ab_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ab_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_row.add_child(_ab_name)
	_ab_desc = _label("", 17, Color(1, 1, 1, 0.85))
	v.add_child(_ab_desc)
	v.add_child(HSeparator.new())
	_role_desc = _label("", 15, Color(1, 1, 1, 0.6))
	v.add_child(_role_desc)
	_squad_lbl = _label("", 15, Color(0.6, 0.9, 1.0))
	_squad_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_squad_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	v.add_child(_squad_lbl)


func _build_bottom() -> void:
	_lock_btn = Button.new()
	_lock_btn.text = "LOCK IN"
	_lock_btn.custom_minimum_size = Vector2(0, 66)
	_lock_btn.add_theme_font_size_override("font_size", 28)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.93, 0.27, 0.3)
	sb.set_corner_radius_all(6)
	var sbd := sb.duplicate() as StyleBoxFlat
	sbd.bg_color = Color(0.35, 0.18, 0.2)
	_lock_btn.add_theme_stylebox_override("normal", sb)
	_lock_btn.add_theme_stylebox_override("hover", sb)
	_lock_btn.add_theme_stylebox_override("pressed", sb)
	_lock_btn.add_theme_stylebox_override("disabled", sbd)
	_lock_btn.anchor_left = 0.38
	_lock_btn.anchor_right = 0.62
	_lock_btn.anchor_top = 1.0
	_lock_btn.anchor_bottom = 1.0
	_lock_btn.offset_top = -92
	_lock_btn.offset_bottom = -22
	_lock_btn.pressed.connect(lock)
	add_child(_lock_btn)


# ---------------------------------------------------------------------------------------------

func _set_filter(role: String) -> void:
	_role_filter = role
	for r in _role_btns:
		(_role_btns[r] as Button).button_pressed = r == role
	for id in _tiles:
		(_tiles[id] as Button).visible = role == "" or GameData.agent(id).role == role


func _refresh() -> void:
	_refresh_tiles()
	if _taken_by(_sel) != "":
		select(_first_free())
	else:
		_update_lock()
	_update_squad()


func _refresh_tiles() -> void:
	for id in _tiles:
		var b: Button = _tiles[id]
		var by := _taken_by(id)
		b.disabled = by != ""
		b.button_pressed = id == _sel
		for c in b.get_children():
			if c is TakenCross:
				c.queue_free()
		if by != "":
			b.add_child(TakenCross.new())
			b.tooltip_text = "Taken by %s" % by
		if _portraits.has(id):
			b.icon = _portraits[id]


## Selects (previews) an agent without locking it in.
func select(id: String) -> void:
	# Once locked in, the pick is final: the voice line plays and the screen closes on its own.
	if _locked or not GameData.agents.has(id) or _taken_by(id) != "":
		return
	_sel = id
	var a := GameData.agent(id)
	var role := str(a.role)
	_role_lbl.text = role.to_upper()
	_role_lbl.add_theme_color_override("font_color", ROLE_COLORS.get(role, Color.WHITE))
	_name_lbl.text = str(a.name).to_upper()
	_role_desc.text = "%s — %s" % [role, ROLE_TEXT.get(role, "")]
	var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
	_name_lbl.add_theme_color_override("font_color", Color(float(pal[0]), float(pal[1]), float(pal[2])).lerp(Color.WHITE, 0.35))
	for sl in _ab_btns:
		var btn: Button = _ab_btns[sl]
		btn.icon = GameData.ability_icon(id, sl)
		btn.tooltip_text = str(a.get("abilities", {}).get(sl, {}).get("name", ""))
	_origin_lbl.text = "%s\n%s" % [str(a.get("title", "")), str(a.get("origin", ""))]
	_story_btn.visible = str(a.get("story", "")) != ""
	_show_ability("C")
	_stage.set_lineup([{"agent": id, "name": "", "team": 0}])
	_refresh_tiles()
	_update_lock()
	_update_squad()
	_animate_select(id)


var _sel_tw: Tween


## Picking an agent: name types in, the info panel fades up, abilities pop in, the tile bounces.
func _animate_select(id: String) -> void:
	if _sel_tw and _sel_tw.is_valid():
		_sel_tw.kill()
	_sel_tw = create_tween().set_parallel(true)
	_name_lbl.visible_ratio = 0.0
	_sel_tw.tween_property(_name_lbl, "visible_ratio", 1.0, 0.35)
	_role_lbl.modulate.a = 0.0
	_sel_tw.tween_property(_role_lbl, "modulate:a", 1.0, 0.25)
	var i := 0
	for sl in ["C", "Q", "E", "X"]:
		var ab: Button = _ab_btns[sl]
		ab.modulate.a = 0.0
		_sel_tw.tween_property(ab, "modulate:a", 1.0, 0.2).set_delay(0.12 + i * 0.07)
		i += 1
	for l in [_origin_lbl, _story_btn, _ab_icon, _ab_name, _ab_desc, _role_desc]:
		l.modulate.a = 0.0
		_sel_tw.tween_property(l, "modulate:a", 1.0, 0.3).set_delay(0.3)
	if _tiles.has(id):
		var t: Button = _tiles[id]
		t.pivot_offset = t.size * 0.5
		t.scale = Vector2.ONE * 0.86
		_sel_tw.tween_property(t, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _show_ability(slot: String) -> void:
	_sel_slot = slot
	for sl in _ab_btns:   # set_pressed_no_signal skips the button group, so clear the others here
		(_ab_btns[sl] as Button).set_pressed_no_signal(sl == slot)
	var ab: Dictionary = GameData.agent(_sel).get("abilities", {}).get(slot, {})
	var price := int(ab.get("price", 0))
	var tag := "SIGNATURE (free each round)" if ab.get("signature", false) else ("ULTIMATE" if slot == "X" else "%d credits" % price)
	_ab_name.text = "%s\n%s" % [str(ab.get("name", "")).to_upper(), tag]
	_ab_icon.texture = GameData.ability_icon(_sel, slot)
	_ab_icon.modulate = Color(1.0, 0.82, 0.35) if slot == "X" else Color.WHITE
	_ab_desc.text = str(ab.get("description", ""))


## The chosen agent's story and where they come from (CLOSE shuts it).
func show_story() -> void:
	var a := GameData.agent(_sel)
	if is_instance_valid(story_panel):
		story_panel.queue_free()
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.03, 0.05, 0.99)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 150)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 26)
	shade.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	margin.add_child(v)
	var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
	v.add_child(_label(str(a.get("name", "")).to_upper(), 40, Color(float(pal[0]), float(pal[1]), float(pal[2])).lerp(Color.WHITE, 0.35)))
	v.add_child(_label("%s   •   %s   •   %s" % [str(a.get("title", "")), str(a.get("role", "")), str(a.get("origin", ""))], 18, Color(1, 0.85, 0.5)))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 20)
	scroll.add_child(body)
	body.add_child(_label(str(a.get("story", "")), 21, Color(1, 1, 1, 0.95)))
	body.add_child(_label("THE WORLD OF IRONX\n" + GameData.world_lore, 16, Color(1, 1, 1, 0.55)))
	var close := Button.new()
	close.name = "CloseStory"
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(260, 60)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.add_theme_font_size_override("font_size", 22)
	close.pressed.connect(shade.queue_free)
	close.add_to_group("go_back")
	v.add_child(close)
	story_panel = shade
	add_child(shade)


func _update_lock() -> void:
	_lock_btn.disabled = _locked or _sel == "" or _taken_by(_sel) != ""
	_lock_btn.text = "LOCKED IN" if _locked else "LOCK IN"


func _update_squad() -> void:
	var f: Callable = _opts.get("mates", Callable())
	if not f.is_valid():
		_squad_lbl.text = ""
		return
	var lines: Array = f.call()
	_squad_lbl.text = "SQUAD\n" + "\n".join(lines) if not lines.is_empty() else ""


func lock() -> void:
	if _sel == "" or _taken_by(_sel) != "" or _locked or _opts.get("browse", false):
		return
	_locked = true
	_update_lock()
	# Swallow every tap (tiles, filters, BACK, story) while the lock-in plays out.
	var blocker := Control.new()
	blocker.name = "LockBlocker"
	blocker.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(blocker)
	var cb: Callable = _opts.get("on_lock", Callable())
	if cb.is_valid():
		cb.call(_sel)
	locked.emit(_sel)
	_animate_lock()
	var voice_len := AgentVoice.length(_sel)
	await get_tree().create_timer(maxf(1.8, voice_len + 0.55)).timeout
	if is_inside_tree():
		_close()


var lock_stamp: Label


## Lock-in: white flash, the agent drops into a ready stance, a big LOCKED IN slams onto the screen.
func _animate_lock() -> void:
	var a := GameData.agent(_sel)
	var pal: Array = a.get("palette", {}).get("secondary", [1, 1, 1])
	var accent := Color(float(pal[0]), float(pal[1]), float(pal[2]))
	_stage.play_lock(accent, _sel)
	Sfx.play("agent_lock", -3.0)        # its own slam, not the round-win jingle
	AgentVoice.play(self, _sel, 0.35)
	var flash := ColorRect.new()
	flash.color = Color(1, 1, 1, 0.55)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)
	flash.create_tween().tween_property(flash, "color:a", 0.0, 0.35)
	lock_stamp = Label.new()
	lock_stamp.text = "%s\nLOCKED IN" % str(a.get("name", "")).to_upper()
	lock_stamp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lock_stamp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lock_stamp.add_theme_font_size_override("font_size", 64)
	lock_stamp.add_theme_color_override("font_color", accent.lerp(Color.WHITE, 0.4))
	lock_stamp.add_theme_constant_override("outline_size", 14)
	lock_stamp.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	lock_stamp.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lock_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(lock_stamp)
	await get_tree().process_frame
	lock_stamp.pivot_offset = lock_stamp.size * 0.5
	lock_stamp.scale = Vector2.ONE * 2.2
	lock_stamp.modulate.a = 0.0
	var tw := lock_stamp.create_tween().set_parallel(true)
	tw.tween_property(lock_stamp, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(lock_stamp, "modulate:a", 1.0, 0.18)
	var tw2 := create_tween().set_parallel(true)
	for pnl in [_left_panel, _right_panel]:
		tw2.tween_property(pnl, "modulate:a", 0.35, 0.3)


func _close() -> void:
	closed.emit()
	queue_free()


## Portrait tiles: each agent rendered once, head and shoulders, in a tiny off-screen viewport.
## Renders any missing agent portraits under `host` (also used by the training menu). `tiles` = id -> Button to fill in.
static func render_portraits(host: Node, tiles: Dictionary = {}) -> void:
	var missing: Array = []
	for id in GameData.agent_order:
		if not _portraits.has(id):
			missing.append(id)
	if missing.is_empty() or DisplayServer.get_name() == "headless":
		return
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(vp)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.1, 0.11, 0.15)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.72, 0.8)
	e.ambient_light_energy = 0.7
	env.environment = e
	vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-30, 25, 0)
	key.light_energy = 1.2
	vp.add_child(key)
	var cam := Camera3D.new()
	cam.fov = 26.0
	vp.add_child(cam)
	cam.position = Vector3(0.0, 1.62, 1.45)
	cam.look_at(Vector3(0.0, 1.52, 0.0), Vector3.UP)
	# Warm-up render: the very first frame of a new viewport can come back empty.
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	for id in missing:
		if not host.is_inside_tree():
			return
		var def := GameData.agent(id)
		var pal: Array = def.get("palette", {}).get("secondary", [0.3, 0.3, 0.4])
		e.background_color = Color(float(pal[0]), float(pal[1]), float(pal[2])).darkened(0.62)
		var body := AgentVisuals.body(def, LobbyStage.TEAM_COLORS[0])
		var anim := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim and anim.has_animation("idle"):
			anim.play("idle")
			anim.seek(0.2, true)
		vp.add_child(body)
		await host.get_tree().process_frame     # let the idle pose apply before the shot
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		body.queue_free()
		if img != null and not img.is_empty():
			_portraits[id] = ImageTexture.create_from_image(img)
			if tiles.has(id) and is_instance_valid(tiles[id]):
				(tiles[id] as Button).icon = _portraits[id]
	vp.queue_free()


func _render_portraits() -> void:
	await AgentSelect.render_portraits(self, _tiles)
