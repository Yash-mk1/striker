class_name CareerScreen
extends Control
## Your Career (main menu > CAREER): level and XP, overall stats, per-agent / per-gun / per-map numbers, the
## last 30 matches and achievements, all on one page to scroll through. Everything comes from Career (user://career.json on this phone).

signal closed

const GOLD := Color(1, 0.82, 0.35)
const GOOD := Color(0.45, 1.0, 0.65)
const BAD := Color(1, 0.45, 0.4)
const DIM := Color(1, 1, 1, 0.55)

var _page: VBoxContainer


static func open(parent: Node) -> CareerScreen:
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	var s := CareerScreen.new()
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	margin.add_child(outer)
	outer.add_child(_header())
	var scroll := ScrollContainer.new()
	scroll.name = "Page"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(scroll)
	_page = VBoxContainer.new()
	_page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 26)
	scroll.add_child(_page)
	if int(Career.data().matches) == 0:
		_page.add_child(_label("Your stats, agents, guns, maps and last matches show up here after your first match.", 20, DIM))
	else:
		for part in [_overview, _history, _agents, _guns, _maps]:
			part.call()
	_achievements()


# ------------------------------------------------------------------ pieces

func _header() -> Control:
	var d := Career.data()
	var info := Career.level_info(int(d.xp))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 4)
	row.add_child(col)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 18)
	col.add_child(top)
	top.add_child(_label("CAREER", 32))
	top.add_child(_label("%s  •  LEVEL %d  •  %s" % [Settings.player_name, int(info[0]), Career.title_for(int(info[0])).to_upper()], 22, GOLD))
	var bar := ProgressBar.new()
	bar.name = "XpBar"
	bar.min_value = 0
	bar.max_value = int(info[2])
	bar.value = int(info[1])
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GOLD
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(1, 1, 1, 0.12)
	back.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", back)
	col.add_child(bar)
	col.add_child(_label("%d / %d XP to level %d  •  %d XP in total" % [int(info[1]), int(info[2]), int(info[0]) + 1, int(d.xp)], 16, DIM))
	var done := Button.new()
	done.text = "CLOSE"
	done.custom_minimum_size = Vector2(200, 60)
	done.add_theme_font_size_override("font_size", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.25, 0.7, 0.45)
	sb.set_corner_radius_all(10)
	for st in ["normal", "hover", "pressed"]:
		done.add_theme_stylebox_override(st, sb)
	done.pressed.connect(func():
		closed.emit()
		queue_free())
	done.add_to_group("go_back")
	row.add_child(done)
	return row


func _label(t: String, size: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _empty(v: VBoxContainer, what: String) -> void:
	v.add_child(_label("Nothing yet: finish a match (bot match or with friends) and your %s show up here." % what, 20, DIM))


## A tile: big number, small caption.
func _tile(value: String, caption: String, col := Color.WHITE) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(190, 0)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_child(_label(value, 30, col))
	v.add_child(_label(caption, 15, DIM))
	p.add_child(v)
	return p


## A table: header + rows; each row is an array of [text, color] or plain text.
func _table(v: VBoxContainer, widths: Array, header: Array, rows: Array) -> void:
	var g := GridContainer.new()
	g.columns = widths.size()
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 8)
	for i in header.size():
		var l := _label(header[i], 16, DIM)
		l.custom_minimum_size = Vector2(widths[i], 0)
		g.add_child(l)
	for r in rows:
		for i in r.size():
			var cell = r[i]
			if cell is Control:
				g.add_child(cell)
			elif cell is Array:
				g.add_child(_label(str(cell[0]), 20, cell[1]))
			else:
				g.add_child(_label(str(cell), 20))
	v.add_child(g)


func _pct(x: float) -> String:
	return "%d%%" % roundi(x)


func _kd(k: float, dd: float) -> String:
	return "%.2f" % Career.ratio(k, dd)


# ------------------------------------------------------------------ the page

## One part of the page: a heading with a line under it, and what belongs to it.
func _part(title: String) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.name = "Part_" + title.to_lower().replace(" ", "_").replace("&", "and")
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	v.add_child(_label(title, 24, GOLD))
	var line := ColorRect.new()
	line.color = Color(1, 1, 1, 0.14)
	line.custom_minimum_size = Vector2(0, 2)
	v.add_child(line)
	_page.add_child(v)
	return v


func _overview() -> void:
	var v := _part("OVERVIEW")
	var d := Career.data()
	if int(d.matches) == 0:
		_empty(v, "stats")
		return
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	v.add_child(flow)
	var rounds := maxi(int(d.rounds), 1)
	var hours := int(d.seconds) / 3600
	var mins := (int(d.seconds) / 60) % 60
	for t in [
		[str(int(d.matches)), "matches  (%d W / %d L / %d D)" % [int(d.wins), int(d.losses), int(d.draws)], Color.WHITE],
		[_pct(Career.win_percent(d)), "win rate", GOOD if Career.win_percent(d) >= 50.0 else BAD],
		[_kd(d.kills, d.deaths), "kills per death", GOOD if float(d.kills) >= float(d.deaths) else BAD],
		[str(int(d.kills)), "kills  •  %d deaths  •  %d assists" % [int(d.deaths), int(d.assists)], Color.WHITE],
		[_pct(Career.hs_percent(d)), "headshots (of your hits)", GOLD],
		[str(int(d.damage) / rounds), "damage per round", Color.WHITE],
		[str(int(d.first_bloods)), "first bloods", Color.WHITE],
		[str(int(d.plants)) + " / " + str(int(d.defuses)), "plants / defuses", Color.WHITE],
		[str(int(d.mvps)), "match MVPs", GOLD],
		[str(int(d.aces)) + " / " + str(int(d.triples)), "aces / 3-kill rounds", Color.WHITE],
		[str(int(d.best_kills)), "most kills in a match", Color.WHITE],
		["%dh %02dm" % [hours, mins], "played", Color.WHITE],
	]:
		flow.add_child(_tile(t[0], t[1], t[2]))


func _agents() -> void:
	var v := _part("AGENTS")
	var agents: Dictionary = Career.data().agents
	if agents.is_empty():
		_empty(v, "agents")
		return
	var ids := agents.keys()
	ids.sort_custom(func(a, b): return int(agents[a].matches) > int(agents[b].matches))
	var rows := []
	for id in ids:
		var a: Dictionary = agents[id]
		var wp := 100.0 * float(a.wins) / maxf(float(a.matches), 1.0)
		rows.append([str(GameData.agent(id).get("name", id)), int(a.matches), [_pct(wp), GOOD if wp >= 50.0 else BAD],
			_kd(a.kills, a.deaths), int(a.kills), int(a.assists)])
	_table(v, [240, 130, 130, 130, 130, 130], ["AGENT", "MATCHES", "WIN RATE", "K/D", "KILLS", "ASSISTS"], rows)


func _guns() -> void:
	var v := _part("GUNS")
	var guns: Dictionary = Career.data().weapons
	var by_name := {}
	for id in GameData.weapon_order:
		by_name[str(GameData.weapon(id).get("name", ""))] = id
	var names := guns.keys().filter(func(n): return by_name.has(n))
	if names.is_empty():
		_empty(v, "kills per gun")
		return
	names.sort_custom(func(a, b): return int(guns[a].kills) > int(guns[b].kills))
	var rows := []
	for n in names:
		var g: Dictionary = guns[n]
		var icon := TextureRect.new()
		var path := "res://assets/icons/guns/%s.png" % by_name[n]
		if ResourceLoader.exists(path):
			icon.texture = load(path)
		icon.custom_minimum_size = Vector2(110, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rows.append([icon, n, int(g.kills), _pct(100.0 * float(g.hs) / maxf(float(g.kills), 1.0))])
	_table(v, [110, 220, 130, 200], ["", "GUN", "KILLS", "HEADSHOT KILLS"], rows)


func _maps() -> void:
	var v := _part("MAPS & MODES")
	var d := Career.data()
	if d.maps.is_empty():
		_empty(v, "maps")
		return
	var rows := []
	for id in MapLayouts.IDS:
		var m: Dictionary = d.maps.get(id, {"matches": 0, "wins": 0})
		rows.append([MapLayouts.map_name(id), int(m.matches), int(m.wins), _pct(100.0 * float(m.wins) / maxf(float(m.matches), 1.0))])
	_table(v, [240, 130, 130, 130], ["MAP", "MATCHES", "WINS", "WIN RATE"], rows)
	v.add_child(_label(" ", 10))
	rows = []
	for mode in d.modes:
		var m: Dictionary = d.modes[mode]
		rows.append([str(mode).capitalize(), int(m.matches), int(m.wins), _pct(100.0 * float(m.wins) / maxf(float(m.matches), 1.0))])
	_table(v, [240, 130, 130, 130], ["MODE", "MATCHES", "WINS", "WIN RATE"], rows)


func _history() -> void:
	var v := _part("LAST MATCHES")
	var hist: Array = Career.data().history
	if hist.is_empty():
		_empty(v, "matches")
		return
	var rows := []
	for h in hist:
		var res := str(h.get("result", "D"))
		var col := GOOD if res == "W" else (BAD if res == "L" else Color.WHITE)
		var when := Time.get_datetime_string_from_unix_time(int(h.get("t", 0)) + _tz_offset_s(), true).substr(5, 11)
		rows.append([[{"W": "WIN", "L": "LOSS", "D": "DRAW"}.get(res, res), col], str(h.get("score", "")),
			str(h.get("mode", "")).capitalize(), MapLayouts.map_name(str(h.get("map", ""))),
			str(GameData.agent(str(h.get("agent", ""))).get("name", "")),
			"%d / %d / %d" % [int(h.k), int(h.d), int(h.a)], str(int(h.acs)) if int(h.get("acs", 0)) > 0 else "-",
			[("MVP  " if h.get("mvp", false) else "") + "+%d XP" % int(h.get("xp", 0)), GOLD], [when, DIM]])
	_table(v, [80, 80, 140, 120, 110, 140, 70, 150, 150],
		["", "SCORE", "MODE", "MAP", "AGENT", "K / D / A", "ACS", "", ""], rows)


func _tz_offset_s() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


func _achievements() -> void:
	var v := _part("ACHIEVEMENTS")
	var got: Dictionary = Career.data().achievements
	v.add_child(_label("%d of %d unlocked" % [got.size(), Career.ACHIEVEMENTS.size()], 18, DIM))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 12)
	flow.add_theme_constant_override("v_separation", 12)
	v.add_child(flow)
	for a in Career.ACHIEVEMENTS:
		var on := got.has(a[0])
		var p := _tile(("✓  " if on else "") + a[1], a[2], GOLD if on else Color(1, 1, 1, 0.4))
		p.custom_minimum_size = Vector2(300, 0)
		p.name = "Ach_" + a[0]
		flow.add_child(p)
