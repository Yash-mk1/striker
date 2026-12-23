extends Control
## Play-with-friends lobby. One phone hosts; friends on the same Wi-Fi or hotspot
## join with the 4-letter room code (or by tapping the room, or by IP).

var _view := "choose"          # choose | join | room
var _content: VBoxContainer
var _status: Label
var _name_edit: LineEdit
var _code_edit: LineEdit
var _ip_edit: LineEdit
var _rooms_box: VBoxContainer
var _bg: ColorRect
var _scroll: ScrollContainer
var _stage: LobbyStage


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	PlayerInput.release_mouse()
	if Net.online:
		Net.send_level()   # back from a match: your level may have gone up
	# In a room your team stands on the 3D stage; other screens use a plain background.
	_stage = LobbyStage.new()
	add_child(_stage)
	_stage.screen_shift = 0.55
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.07, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_bg = bg
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(scroll)
	_scroll = scroll
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 12)
	_content.custom_minimum_size = Vector2(760, 0)
	center.add_child(_content)

	Net.lobby_changed.connect(_on_lobby_changed)
	Net.rooms_changed.connect(func(): if _view == "join": _refresh_rooms())
	Net.join_failed.connect(func(r):
		_view = "join"
		_build()
		_set_status(r, true))
	Net.session_ended.connect(func(r):
		_view = "choose"
		_build()
		_set_status(r, true))
	if Net.online:
		_view = "room"
	_build()
	if Net.last_end_reason != "":
		_set_status(Net.last_end_reason, true)
		Net.last_end_reason = ""


func _on_lobby_changed() -> void:
	if Net.online and Net.players.has(Net.my_peer()):
		_view = "room"
	if _view == "room":
		_build()


func _clear() -> void:
	for c in _content.get_children():
		c.queue_free()


func _label(text: String, size := 20, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, cb: Callable, color := Color(0.2, 0.22, 0.27), h := 64) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", 22)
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


func _edit(placeholder: String, text := "") -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = placeholder
	e.text = text
	e.custom_minimum_size = Vector2(0, 58)
	e.add_theme_font_size_override("font_size", 22)
	return e


func _set_status(t: String, error := false) -> void:
	if _status:
		_status.text = t
		_status.add_theme_color_override("font_color", Color(1, 0.45, 0.4) if error else Color(1, 1, 1, 0.7))


func _build() -> void:
	_clear()
	_status = null
	var room := _view == "room"
	# The plaza stays behind every screen (lobby revamp); outside a room the pads stand empty.
	_stage.visible = true
	_bg.color = Color(0.03, 0.04, 0.06, 0.78) if room else Color(0.03, 0.04, 0.06, 0.66)
	# Room: the menu takes the left side so the squad is visible on the right.
	_scroll.anchor_right = 0.52 if room else 1.0
	_bg.anchor_right = 0.52 if room else 1.0
	_content.custom_minimum_size = Vector2(560 if room else 760, 0)
	if room:
		_refresh_stage()
	else:
		_stage.empty_text = ""     # the form already says it
		_stage.set_lineup([{"agent": ""}, {"agent": ""}, {"agent": ""}, {"agent": ""}, {"agent": ""}])
	match _view:
		"choose": _build_choose()
		"join": _build_join()
		"room": _build_room()


func _build_choose() -> void:
	_content.add_child(_label("PLAY WITH FRIENDS", 40, Color(1, 0.45, 0.4)))
	_content.add_child(_label("Everyone must be on the same Wi-Fi, or connected to the host phone's hotspot.", 18, Color(1, 1, 1, 0.65)))
	_content.add_child(_label("YOUR NAME", 16, Color(1, 0.6, 0.55)))
	_name_edit = _edit("Your name", Settings.player_name)
	_name_edit.max_length = 16
	_content.add_child(_name_edit)
	if Net.dropped_from_match:
		# Lost the connection mid-match: a bot is holding your slot. Same name, same host -> you get it back.
		_content.add_child(_button("REJOIN THE MATCH", func():
			_save_name()
			_set_status("Rejoining...")
			Net.join_ip(Net.last_host_ip), Color(0.25, 0.7, 0.4), 72))
		_content.add_child(_label("A bot is playing for you until you're back. Keep the same name.", 16, Color(0.6, 1.0, 0.7, 0.8)))
	_content.add_child(_button("HOST A ROOM", func():
		_save_name()
		var err := Net.host_room()
		if err != OK:
			_set_status("Could not open a room (port %d busy?)" % Net.GAME_PORT, true)
		else:
			_view = "room"
			_build(), Color(1, 0.33, 0.3), 72))
	_content.add_child(_button("JOIN A ROOM", func():
		_save_name()
		_view = "join"
		Net.start_discovery()
		_build(), Color(0.25, 0.55, 0.7), 72))
	var back := _button("BACK", func():
		Net.leave()
		Net.stop_discovery()
		LoadingScreen.go(get_tree(), "res://scenes/main.tscn"))
	back.add_to_group("go_back")
	_content.add_child(back)
	_status = _label("", 18)
	_content.add_child(_status)


func _save_name() -> void:
	var n := _name_edit.text.strip_edges() if _name_edit else ""
	if n != "":
		Settings.player_name = n.substr(0, 16)
		Settings.save_settings()


func _build_join() -> void:
	_content.add_child(_label("JOIN A ROOM", 36, Color(0.45, 0.85, 1.0)))
	_content.add_child(_label("Enter the code shown on the host's phone:", 18, Color(1, 1, 1, 0.7)))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_code_edit = _edit("ROOM CODE")
	_code_edit.max_length = 4
	_code_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_code_edit.text_changed.connect(func(t):
		var caret := _code_edit.caret_column
		_code_edit.text = t.to_upper()
		_code_edit.caret_column = caret)
	row.add_child(_code_edit)
	var jb := _button("JOIN", func():
		if _code_edit.text.strip_edges().length() == 4:
			_set_status("Looking for room %s..." % _code_edit.text.to_upper())
			Net.join_code(_code_edit.text), Color(0.25, 0.55, 0.7))
	jb.custom_minimum_size.x = 160
	row.add_child(jb)
	_content.add_child(row)

	_content.add_child(_label("ROOMS NEARBY", 16, Color(1, 0.6, 0.55)))
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 8)
	_content.add_child(_rooms_box)
	_refresh_rooms()

	_content.add_child(_label("CAN'T FIND IT? JOIN BY IP (shown on the host's screen; a 100.x.x.x IP works from anywhere with Tailscale)", 16, Color(1, 0.6, 0.55)))
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	_ip_edit = _edit("e.g. 192.168.1.23")
	_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(_ip_edit)
	var cb := _button("CONNECT", func():
		if _ip_edit.text.strip_edges() != "":
			_set_status("Connecting to %s..." % _ip_edit.text)
			Net.join_ip(_ip_edit.text), Color(0.25, 0.55, 0.7))
	cb.custom_minimum_size.x = 180
	row2.add_child(cb)
	_content.add_child(row2)
	_content.add_child(_button("PLAYING FROM DIFFERENT PLACES?", _show_tailscale_help, Color(0.2, 0.32, 0.45), 56))
	var back := _button("BACK", func():
		Net.leave()
		Net.stop_discovery()
		_view = "choose"
		_build())
	back.add_to_group("go_back")
	_content.add_child(back)
	_status = _label("", 18)
	_content.add_child(_status)


func _refresh_rooms() -> void:
	if _rooms_box == null or not is_instance_valid(_rooms_box):
		return
	for c in _rooms_box.get_children():
		c.queue_free()
	if Net.rooms.is_empty():
		_rooms_box.add_child(_label("Searching...", 18, Color(1, 1, 1, 0.5)))
		return
	for code in Net.rooms:
		var r: Dictionary = Net.rooms[code]
		var txt := "%s's room   •   %s   •   %d/10 players%s" % [r.name, code, r.n, "" if r.open else "   (in a match)"]
		var b := _button(txt, func():
			_set_status("Joining %s..." % code)
			Net.join_ip(r.ip))
		b.disabled = not r.open
		_rooms_box.add_child(b)


## Your team on the stage: you in the centre, teammates beside you (names + agents).
func _refresh_stage() -> void:
	var me_pl: Dictionary = Net.players.get(Net.my_peer(), {})
	var team := int(me_pl.get("team", 0))
	var line: Array = []
	var others: Array = []
	for p in Net.players:
		var pl: Dictionary = Net.players[p]
		if int(pl.get("team", 0)) != team:
			continue
		var ag := str(pl.get("agent", ""))
		var e := {"agent": ag if ag != "" else GameData.agent_order[(int(p) * 3) % GameData.agent_order.size()],
			"name": str(pl.name) + ("" if ag != "" else " (random)"), "team": team}
		if int(p) == Net.my_peer():
			line.append(e)
		else:
			others.append(e)
	line.append_array(others)
	if not line.is_empty():
		_stage.set_lineup(line)


func _build_room() -> void:
	var host := Net.is_host()
	_content.add_child(_label("ROOM CODE", 18, Color(1, 1, 1, 0.6)))
	var code := _label(Net.room_code if Net.room_code != "" else "....", 72, Color(1, 0.85, 0.4))
	_content.add_child(code)
	if host:
		var wifi: Array = []
		var ts: Array = []
		for ip in Net.local_addresses():
			(ts if Net.is_tailscale(ip) else wifi).append(ip)
		var ips := ", ".join(wifi)
		_content.add_child(_label("Same Wi-Fi: friends JOIN A ROOM and enter this code.  Wi-Fi IP: %s" % (ips if ips != "" else "unknown"),
			17, Color(1, 1, 1, 0.65)))
		if not ts.is_empty():
			_content.add_child(_label("Friends elsewhere (Tailscale): JOIN BY IP  %s" % ", ".join(ts), 20, Color(0.55, 0.9, 1.0)))
		else:
			_content.add_child(_label("Friends not on your Wi-Fi? Tap PLAYING FROM DIFFERENT PLACES on the join screen.", 15, Color(1, 1, 1, 0.45)))
	else:
		_content.add_child(_label("Connected. Waiting for the host to start...", 18, Color(0.5, 1.0, 0.7)))

	var teams := HBoxContainer.new()
	teams.add_theme_constant_override("separation", 16)
	_content.add_child(teams)
	for t in 2:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 6)
		teams.add_child(col)
		col.add_child(_label("TEAM %s" % ["A", "B"][t], 22, Color(0.45, 0.85, 1.0) if t == 0 else Color(1, 0.5, 0.45)))
		var count := 0
		for p in Net.players:
			var pl: Dictionary = Net.players[p]
			if int(pl.team) != t:
				continue
			count += 1
			var me := int(p) == Net.my_peer()
			var ag := str(pl.get("agent", ""))
			var agent_txt := "  [%s]" % GameData.agent(ag).get("name", "") if ag != "" else "  [random]"
			var lv_txt := "  Lv %d" % int(pl.level) if pl.has("level") else ""
			var label := "%s%s%s%s%s" % [pl.name, lv_txt, agent_txt, "  (host)" if int(p) == 1 else "", "  (you)" if me else ""]
			if host:
				var peer := int(p)
				col.add_child(_button(label + "   (switch)", func(): Net.set_team(peer, 1 - t), Color(0.16, 0.18, 0.22), 52))
			else:
				col.add_child(_label(label, 20))
		for i in range(count, 5):
			col.add_child(_label("bot", 18, Color(1, 1, 1, 0.3)))
	var me_pl: Dictionary = Net.players.get(Net.my_peer(), {})
	var my_ag := str(me_pl.get("agent", ""))
	var card_txt := "AGENT: %s  (tap to inspect & lock in)" % GameData.agent(my_ag).get("name", "").to_upper() if my_ag != "" else "CHOOSE YOUR AGENT  (random if you skip)"
	# Deathmatch has no abilities: nothing to choose, everyone goes straight in.
	if not GameData.mode(str(Net.settings.mode)).get("free_for_all", false):
		_content.add_child(_button(card_txt, open_agent_select, Color(0.2, 0.3, 0.45), 72))
	if host:
		var dm: bool = GameData.mode(str(Net.settings.mode)).get("free_for_all", false)
		_content.add_child(_label("Deathmatch: everyone for themselves, bots fill up to 8 players." if dm else "Tap a player to move them to the other team. Empty slots are filled with bots.", 15, Color(1, 1, 1, 0.5)))
		_content.add_child(_setting_row("mode", [["swiftplay", "Swiftplay"], ["standard", "Standard"], ["blitz", "Blitz"], ["deathmatch", "Deathmatch"]]))
		_content.add_child(_setting_row("difficulty", [["easy", "Easy bots"], ["normal", "Normal bots"], ["hard", "Hard bots"]]))
		_content.add_child(_setting_row("side", [["attack", "Team A attacks"], ["defend", "Team A defends"], ["random", "Random"]]))
		_content.add_child(_setting_row("map", [["foundry", "Foundry"], ["monsoon", "Monsoon"], ["random", "Random map"]]))
		_content.add_child(_button("START MATCH", func(): Net.start_match(), Color(1, 0.33, 0.3), 76))
	else:
		var map_s := str(Net.settings.get("map", "random"))
		_content.add_child(_label("Mode: %s   •   Bots: %s   •   Map: %s" % [str(Net.settings.mode).capitalize(), str(Net.settings.difficulty).capitalize(),
			"Random" if map_s == "random" else MapLayouts.map_name(map_s)], 18))
	_content.add_child(_button("LEAVE ROOM", func():
		Net.leave()
		_view = "choose"
		_build()))
	_status = _label("", 18)
	_content.add_child(_status)


func open_agent_select() -> AgentSelect:
	return AgentSelect.open(self, {
		"current": str(Net.players.get(Net.my_peer(), {}).get("agent", "")),
		"taken": func(id: String) -> String:
			var team := int(Net.players.get(Net.my_peer(), {}).get("team", 0))
			var owner := Net.agent_taken_by(id, team, Net.my_peer())
			return str(Net.players[owner].name) if owner != 0 else "",
		"mates": func() -> Array:
			var out: Array = []
			var team := int(Net.players.get(Net.my_peer(), {}).get("team", 0))
			for p in Net.players:
				var pl: Dictionary = Net.players[p]
				if int(pl.team) == team and int(p) != Net.my_peer() and str(pl.get("agent", "")) != "":
					out.append("%s  -  %s" % [pl.name, GameData.agent(str(pl.agent)).get("name", "")])
			return out,
		"on_lock": func(id: String): Net.pick_agent(id)})


func _setting_row(key: String, options: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var group := ButtonGroup.new()
	for o in options:
		var b := Button.new()
		b.text = o[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = str(Net.settings.get(key, "")) == o[0]
		b.custom_minimum_size = Vector2(0, 52)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		var v: String = o[0]
		b.pressed.connect(func(): Net.set_setting(key, v))
		row.add_child(b)
	return row


const TAILSCALE_HELP := """Play with friends who aren't on your Wi-Fi (free, about 5 minutes, once):

1. Everyone installs the free Tailscale app (Play Store) and signs in.
2. The host invites the others: Tailscale app > Share / Invite, or the admin page > Users > Invite.
   Everyone must be in the SAME Tailscale network (tailnet).
3. Everyone turns Tailscale ON before opening IRONX.
4. The host creates a room. The room screen shows a blue "Tailscale" IP that starts with 100.
5. Friends open JOIN A ROOM > JOIN BY IP, type that 100.x.x.x address and tap CONNECT.

Tips: rooms nearby and room codes only work on the same Wi-Fi; over Tailscale always use the IP.
Pick the friend with the best connection as host. The PING in the top corner shows each friend's lag;
under 80 ms plays great, above 150 ms shots start to feel late (the host corrects for up to 300 ms)."""


func _show_tailscale_help() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.88)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 60
	box.offset_right = -60
	box.offset_top = 40
	box.offset_bottom = -30
	box.add_theme_constant_override("separation", 16)
	layer.add_child(box)
	var t := Label.new()
	t.text = TAILSCALE_HELP
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("font_size", 20)
	t.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(t)
	var close := Button.new()
	close.text = "GOT IT"
	close.custom_minimum_size = Vector2(0, 64)
	close.add_theme_font_size_override("font_size", 24)
	close.pressed.connect(layer.queue_free)
	close.add_to_group("go_back")
	box.add_child(close)
