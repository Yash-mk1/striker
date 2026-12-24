class_name MatchHud
extends Control
## Match overlay: score + round timer, alive counters, Spike status, plant/defuse
## progress, buy-phase prompt, credits, minimap, round banners, spectating label,
## scoreboard and the end-of-match screen.

var manager: MatchManager
var _font: Font
var _banner := ""
var _banner_color := Color.WHITE
var _banner_t := 0.0
var _end_info: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font
	_map_base = Control.new()
	_map_base.name = "MinimapBase"
	_map_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	_map_base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_base.show_behind_parent = true
	_map_base.draw.connect(func():
		if _map_paint.is_valid():
			_map_paint.call())
	add_child(_map_base)
	manager.announce.connect(func(t, c):
		_banner = t
		_banner_color = c
		_banner_t = 3.0)
	manager.match_ended.connect(_on_match_ended)
	manager.marker_ack.connect(func(t): _ack = t; _ack_t = 4.0)
	if manager.is_ffa():
		AgentSelect.render_portraits.call_deferred(self)   # the faces in the Deathmatch top bar
	manager.round_ended.connect(_on_round_ended)


const WIN_TEXT := {"elimination": "ELIMINATION", "time": "TIME EXPIRED", "detonation": "CORE DETONATED",
	"defuse": "CORE DEFUSED"}
const SWITCH_AMBER := Color(1.0, 0.72, 0.25)


## The WON / LOST banner, from this player's own point of view.
func _on_round_ended(info: Dictionary) -> void:
	if manager.is_ffa():
		return
	var mine := manager.human_stats.team if manager.human_stats else 0
	var won: bool = int(info.winner_team) == mine
	var text := ("ROUND WON" if won else "ROUND LOST") + "  •  " + str(WIN_TEXT.get(info.reason, ""))
	if MatchRules.is_last_before_switch(manager.mode, int(info.round)) and not manager._match_over:
		text += "  •  SWITCHING SIDES"
	_banner = text
	_banner_color = Color(0.4, 1.0, 0.7) if won else Color(1.0, 0.4, 0.35)
	_banner_t = 3.0


## The heading for the current round: {title, note, important}.
func round_heading() -> Dictionary:
	var n := manager.round_no
	var mine := manager.human_stats.team if manager.human_stats else 0
	var side := "ATTACK" if manager.side_of_team(mine) == MatchRules.Side.ATTACK else "DEFEND"
	var title := "ROUND %d" % n
	if MatchRules.is_last_before_switch(manager.mode, n):
		return {"title": title, "note": "LAST ROUND BEFORE SWITCH  •  %s" % side, "important": true}
	if MatchRules.is_switch_round(manager.mode, n):
		return {"title": title, "note": "SIDES SWITCHED: EVERYTHING RESET  •  NOW %s" % side, "important": true}
	if MatchRules.is_overtime(manager.mode, n):
		return {"title": title, "note": "OVERTIME  •  %s" % side, "important": true}
	return {"title": title, "note": side, "important": false}


func _draw_round_heading(sz: Vector2, u: float) -> void:
	var h := round_heading()
	var col := SWITCH_AMBER if h.important else Color(1, 1, 1, 0.85)
	var w := 620.0 * u
	draw_rect(Rect2(sz.x * 0.5 - w * 0.5, 82 * u, w, 70 * u), Color(0, 0, 0, 0.5))
	if h.important:
		draw_rect(Rect2(sz.x * 0.5 - w * 0.5, 150 * u, w, 3 * u), SWITCH_AMBER)
	_text(Vector2(0, 117 * u), h.title, int(36 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_text(Vector2(0, 142 * u), h.note, int(18 * u), col, HORIZONTAL_ALIGNMENT_CENTER, sz.x)


func _on_match_ended(info: Dictionary) -> void:
	_end_info = info
	if info.has("mvp") and not (info.mvp as Dictionary).is_empty():
		var nm := manager.human_stats.display_name if manager.human_stats else ""
		var team := manager.human_stats.team if manager.human_stats else 0
		ceremony = MvpCeremony.attach(self, info, team, nm)


var ceremony: MvpCeremony
var career: CareerTracker      # your match goes into the Career record; its XP shows on the results screen


var _redraw_acc := 0.0


var _loc_key := ""     # callout area you are standing in
var _ack := ""         # "Kai, Mira: moving to A Main" after you drop a marker
var _ack_t := 0.0
var _loc_t := 0.0      # seconds left on the "A MAIN" banner shown when you walk into a new area


func _process(dt: float) -> void:
	_banner_t = maxf(_banner_t - dt, 0.0)
	_loc_t = maxf(_loc_t - dt, 0.0)
	_ack_t = maxf(_ack_t - dt, 0.0)
	if not is_instance_valid(manager):
		return
	if MapMarker.active and MapMarker.round_no != manager.round_no:
		MapMarker.clear()   # a pin only lasts for the round it was dropped in
	if manager.human and manager.human_stats.alive:
		var key := FoundryMap.area_at(manager.human.global_position)
		if key != "" and key != _loc_key:
			_loc_key = key
			_loc_t = 2.4
	manager.expire_comms(dt)
	# Clock, scores and minimap repaint ~30 times a second; that is plenty for them.
	# (The comms wheel follows the finger every frame while it is open.)
	_redraw_acc += dt
	if _redraw_acc >= 0.03 or PlayerInput.comms_open:
		_redraw_acc = 0.0
		queue_redraw()


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, pos, s, align, width, size, maxi(size / 6, 2), Color(0, 0, 0, 0.7 * col.a))
	draw_string(_font, pos, s, align, width, size, col)


func _draw() -> void:
	if manager == null:
		return
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	var c := sz * 0.5
	var my_team := manager.human_stats.team if manager.human_stats else 0

	if not _end_info.is_empty():
		_map_base.visible = false
		_draw_end(sz, u)
		return

	_draw_top_bar(sz, u, my_team)
	_draw_minimap(sz, u, my_team)
	_draw_location(sz, u)
	_draw_marker_beacon(sz, u)
	_draw_comm_pings(sz, u)
	_draw_comm_feed(sz, u)
	if Settings.footstep_hints:
		_draw_footsteps(sz, u, my_team)

	# Phase prompts
	if manager.phase == MatchManager.Phase.BUY and not manager.is_ffa():
		_draw_round_heading(sz, u)
	if manager.phase == MatchManager.Phase.BUY and manager.human_stats and manager.human_stats.alive and manager.is_blitz():
		var gun := str(GameData.weapon(manager.human_stats.primary).get("name", manager.human_stats.primary)).to_upper()
		_text(Vector2(0, 178 * u), "BLITZ  •  %ds  —  everyone has the %s" % [ceili(manager.time_left), gun], int(20 * u),
			Color(1, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_text(Vector2(0, 204 * u), "No shop: all abilities are full", int(18 * u),
			Color(0.45, 1.0, 0.65), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	elif manager.phase == MatchManager.Phase.BUY and manager.human_stats and manager.human_stats.alive:
		_text(Vector2(0, 178 * u), "BUY PHASE  •  %ds  —  tap BUY" % ceili(manager.time_left), int(20 * u),
			Color(1, 0.85, 0.4), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_text(Vector2(0, 204 * u), "%d credits" % manager.human_stats.credits, int(18 * u),
			Color(0.45, 1.0, 0.65), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Plant / defuse progress for the human
	if manager.human and manager.human_stats.alive:
		var hs := manager.human_stats
		var prog := -1.0
		var label := ""
		if hs.has_spike and manager.plant_progress.get(hs.id, 0.0) > 0.0:
			prog = manager.plant_progress[hs.id] / float(manager.mode.get("plant_time", 4.0))
			label = "PLANTING"
		elif manager.defuser_id == hs.id:
			prog = manager.defuse_progress / float(manager.mode.get("defuse_time", 7.0))
			label = "DEFUSING"
		elif manager.orb_progress.has(hs.id):
			prog = float(manager.orb_progress[hs.id]) / MatchManager.ORB_CAPTURE
			label = "TAKING ULTIMATE ORB"
		if prog >= 0.0:
			var w := 300.0 * u
			var r := Rect2(c.x - w * 0.5, c.y + 70 * u, w, 12 * u)
			draw_rect(r, Color(0, 0, 0, 0.6))
			draw_rect(Rect2(r.position, Vector2(w * clampf(prog, 0, 1), r.size.y)), Color(1, 0.8, 0.3))
			if label == "DEFUSING":
				draw_line(Vector2(c.x, r.position.y - 3 * u), Vector2(c.x, r.end.y + 3 * u), Color.WHITE, 2 * u)
			_text(Vector2(0, c.y + 64 * u), label, int(16 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		elif manager.phase == MatchManager.Phase.COMBAT and manager.orb_near(manager.human) >= 0:
			_text(Vector2(0, c.y + 80 * u), "HOLD USE TO TAKE THE ULTIMATE ORB", int(16 * u), Color(1, 0.8, 0.3, 0.9),
				HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		elif hs.has_spike and manager.phase == MatchManager.Phase.COMBAT:
			var on_site := FoundryMap.plant_site_at(manager.human.global_position) != ""
			_text(Vector2(0, c.y + 80 * u), "HOLD USE TO PLANT" if on_site else "YOU CARRY THE CORE — go to a site",
				int(16 * u), Color(1, 0.8, 0.3, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Who killed you, and how much health they have left (shared automatically on death).
	if manager.human and not manager.human_stats.alive and not manager.human_killer.is_empty():
		var k: Dictionary = manager.human_killer
		var w2 := 330.0 * u
		var kr := Rect2(c.x - w2 * 0.5, sz.y * 0.34, w2, 62 * u)
		draw_rect(kr, Color(0, 0, 0, 0.55))
		draw_rect(Rect2(kr.position, Vector2(4 * u, kr.size.y)), Color(1, 0.35, 0.3))
		_text(Vector2(kr.position.x + 16 * u, kr.position.y + 24 * u), "KILLED BY  %s" % str(k.name).to_upper(), int(19 * u), Color.WHITE)
		var hp := clampi(int(k.hp), 0, 100)
		_text(Vector2(kr.position.x + 16 * u, kr.position.y + 50 * u), "%d HP left%s" % [hp, "  •  HEADSHOT" if k.headshot else ""],
			int(15 * u), Color(1, 0.8, 0.4))
		var bar := Rect2(kr.end.x - 120 * u, kr.position.y + 38 * u, 100 * u, 8 * u)
		draw_rect(bar, Color(1, 1, 1, 0.15))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp / 100.0, bar.size.y)), Color(0.45, 1.0, 0.55) if hp > 40 else Color(1, 0.4, 0.3))

	# Spectating
	if manager.human and not manager.human_stats.alive and manager.spectating:
		_text(Vector2(0, sz.y - 120 * u), "SPECTATING  %s   (%s to switch)" % [manager.spectating.display_name, "NEXT" if Settings.use_touch_ui() else "Q"],
			int(18 * u), Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	# Banner
	if _banner_t > 0.0:
		var a := clampf(_banner_t, 0.0, 1.0)
		var bh := 56 * u
		draw_rect(Rect2(0, sz.y * 0.3 - bh * 0.75, sz.x, bh), Color(0, 0, 0, 0.45 * a))
		_text(Vector2(0, sz.y * 0.3), _banner, int(30 * u), Color(_banner_color, a), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	if PlayerInput.scoreboard_held or manager.phase == MatchManager.Phase.ROUND_END and manager._match_over:
		_draw_scoreboard(sz, u, my_team)
	if PlayerInput.comms_open and manager.human != null and not manager.is_ffa() and manager.human_stats.alive:
		draw_comms_wheel(self, sz, u)


## Footstep markers: a small chevron on a ring round the crosshair points to every enemy that is
## running nearby (walking, crouching, jumping and dashing show nothing). Brighter = closer.
const STEP_RANGE := 26.0

func _draw_footsteps(sz: Vector2, u: float, my_team: int) -> void:
	var me: Node3D = manager.human
	if me == null or not manager.human_stats.alive or manager.phase != MatchManager.Phase.COMBAT:
		return
	var c := sz * 0.5
	var ring := sz.y * 0.2
	var inv := me.global_transform.basis.inverse()
	var t := Time.get_ticks_msec() / 1000.0
	for id in manager.bodies:
		var b: Node3D = manager.bodies[id]
		if b == me or not is_instance_valid(b) or not ("stats" in b) or b.stats == null:
			continue
		if b.stats.team == my_team or not b.stats.alive:
			continue
		if not (b.has_method("is_running") and b.is_running()):
			continue
		var local := inv * (b.global_position - me.global_position)
		var d := Vector2(local.x, local.z).length()
		if d > STEP_RANGE or d < 0.5:
			continue
		var dir := Vector2(local.x, local.z) / d
		# Step cadence: a pulse about every 0.38 s, offset per body so they don't all blink together.
		var pulse := 0.55 + 0.45 * maxf(0.0, sin((t + float(id) * 0.37) * TAU / 0.38))
		var a := clampf(1.0 - d / STEP_RANGE, 0.4, 1.0) * pulse
		var p := c + dir * ring
		var perp := Vector2(-dir.y, dir.x)
		var k := 1.7 * u
		var tip := p + dir * 11 * k
		var col := Color(1, 1, 1, a)
		var shade := Color(0, 0, 0, a * 0.55)
		draw_colored_polygon(PackedVector2Array([tip, p + perp * 10 * k - dir * 5 * k, p - perp * 10 * k - dir * 5 * k]), shade)
		draw_line(p + perp * 9 * k, tip, shade, 6.0 * u, true)
		draw_line(p - perp * 9 * k, tip, shade, 6.0 * u, true)
		draw_line(p + perp * 9 * k, tip, col, 3.5 * u, true)
		draw_line(p - perp * 9 * k, tip, col, 3.5 * u, true)
		draw_line(p + perp * 5 * k - dir * 6 * k, tip - dir * 6 * k, Color(col, a * 0.7), 2.5 * u, true)


## Deathmatch top bar, Valorant style: the timer, then a line of every player's agent portrait in
## ranking order with their kill count (you in cyan, the leader in gold, the dead greyed out).
func _draw_dm_top_bar(sz: Vector2, u: float) -> void:
	var cx := sz.x * 0.5
	var y := 46 * u
	var t := maxf(manager.time_left, 0.0)
	draw_rect(Rect2(cx - 70 * u, y - 30 * u, 140 * u, 40 * u), Color(0, 0, 0, 0.5))
	_text(Vector2(cx - 70 * u, y), "%d:%02d" % [int(t) / 60, int(t) % 60], int(26 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 140 * u)
	var rank: Array = (manager as DeathmatchManager).ranking()
	var me := manager.human_stats
	var tile := 42.0 * u
	var gap := 6.0 * u
	var row_w := rank.size() * tile + (rank.size() - 1) * gap
	var x0 := cx - row_w * 0.5
	var ty := y + 16 * u
	for i in rank.size():
		var st: CombatantStats = rank[i]
		var r := Rect2(x0 + i * (tile + gap), ty, tile, tile)
		var tex: Texture2D = AgentSelect._portraits.get(st.agent_id)
		var dim := 1.0 if st.alive else 0.4
		draw_rect(r, Color(0.08, 0.09, 0.12, 0.85))
		if tex:
			# Head and shoulders: the top middle of the portrait render.
			var ts := tex.get_size()
			draw_texture_rect_region(tex, r, Rect2(ts.x * 0.15, 0, ts.x * 0.7, ts.y * 0.7), Color(dim, dim, dim))
		else:
			_text(r.position + Vector2(0, tile * 0.6), st.agent_id.substr(0, 2).to_upper(), int(16 * u),
				Color(1, 1, 1, dim), HORIZONTAL_ALIGNMENT_CENTER, tile)
		var edge := Color(1, 1, 1, 0.25)
		if st == me:
			edge = Color(0.45, 0.85, 1.0)
		elif i == 0:
			edge = Color(1, 0.8, 0.35)
		draw_rect(r, edge, false, (3.0 if st == me or i == 0 else 1.5) * u)
		# Kill count in a strip under the portrait.
		var kr := Rect2(r.position.x, r.end.y, tile, 18 * u)
		draw_rect(kr, Color(0, 0, 0, 0.65))
		_text(Vector2(kr.position.x, kr.end.y - 4 * u), str(st.kills), int(14 * u),
			edge if (st == me or i == 0) else Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, tile)
	var place := rank.find(me) + 1 if me else 0
	_text(Vector2(cx - 200 * u, ty + tile + 36 * u), "%s   •   FIRST TO %d" % [_ordinal(place) + " PLACE" if me else "",
		int(manager.mode.get("kill_target", 30))], int(14 * u), Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 400 * u)
	if me and me.alive and manager.human_can_buy():
		_text(Vector2(0, ty + tile + 60 * u), "SHOP OPEN  •  tap BUY for any gun, free  •  it closes when you shoot",
			int(15 * u), Color(0.5, 1.0, 0.7, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	if me and not me.alive and manager.phase == MatchManager.Phase.COMBAT:
		_text(Vector2(0, sz.y * 0.62), "RESPAWNING IN %d" % ceili(manager.respawn_in()), int(34 * u), Color(1, 0.85, 0.4),
			HORIZONTAL_ALIGNMENT_CENTER, sz.x)


static func _ordinal(n: int) -> String:
	if n % 100 in [11, 12, 13]:
		return "%dTH" % n
	return "%d%s" % [n, {1: "ST", 2: "ND", 3: "RD"}.get(n % 10, "TH")]


func _draw_top_bar(sz: Vector2, u: float, my_team: int) -> void:
	if manager.is_ffa():
		_draw_dm_top_bar(sz, u)
		return
	var cx := sz.x * 0.5
	var y := 46 * u
	# Timer / spike
	var tstr := ""
	var tcol := Color.WHITE
	if manager.spike.state == Spike.State.PLANTED:
		tstr = "CORE %d" % ceili(manager.spike.time_left)
		tcol = Color(1, 0.35, 0.3)
	elif manager.phase == MatchManager.Phase.BUY:
		tstr = "%d" % ceili(manager.time_left)
		tcol = Color(1, 0.85, 0.4)
	elif manager.phase == MatchManager.Phase.COMBAT:
		var t := maxf(manager.time_left, 0.0)
		tstr = "%d:%02d" % [int(t) / 60, int(t) % 60]
	draw_rect(Rect2(cx - 70 * u, y - 30 * u, 140 * u, 40 * u), Color(0, 0, 0, 0.5))
	_text(Vector2(cx - 70 * u, y), tstr, int(26 * u), tcol, HORIZONTAL_ALIGNMENT_CENTER, 140 * u)
	# Scores
	var my_score: int = manager.score[my_team]
	var their: int = manager.score[1 - my_team]
	_text(Vector2(cx - 150 * u, y), str(my_score), int(30 * u), Color(0.45, 0.85, 1.0), HORIZONTAL_ALIGNMENT_CENTER, 70 * u)
	_text(Vector2(cx + 80 * u, y), str(their), int(30 * u), Color(1, 0.45, 0.4), HORIZONTAL_ALIGNMENT_CENTER, 70 * u)
	# Alive pips
	for t in 2:
		var team_id := my_team if t == 0 else 1 - my_team
		var col := Color(0.45, 0.85, 1.0) if t == 0 else Color(1, 0.45, 0.4)
		var i := 0
		for s in manager.stats:
			if s.team != team_id:
				continue
			var x := (cx - 170 * u - i * 18 * u) if t == 0 else (cx + 170 * u + i * 18 * u)
			var p := Vector2(x, y - 10 * u)
			if s.alive:
				draw_circle(p, 6 * u, col)
				if s.has_spike and t == 0:
					draw_arc(p, 9 * u, 0, TAU, 16, Color(1, 0.8, 0.3), 2 * u)
			else:
				draw_arc(p, 6 * u, 0, TAU, 16, Color(col, 0.4), 1.5 * u)
			i += 1
	var side := "ATTACK" if manager.side_of_team(my_team) == MatchRules.Side.ATTACK else "DEFEND"
	var last := MatchRules.is_last_before_switch(manager.mode, manager.round_no)
	_text(Vector2(cx - 200 * u, y + 24 * u), "ROUND %d  •  %s%s" % [manager.round_no, side, "  •  LAST BEFORE SWITCH" if last else ""],
		int(14 * u), SWITCH_AMBER if last else Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_CENTER, 400 * u)


## Where you are: a small tag under the minimap, and a big callout for a moment after you walk into a new area.
func _draw_location(sz: Vector2, u: float) -> void:
	if _loc_key == "" or not FoundryMap.CALLOUTS.has(_loc_key) or not (manager.human and manager.human_stats.alive):
		return
	var name: String = str(FoundryMap.CALLOUTS[_loc_key]).to_upper()
	var tag := Vector2(14 * u, 34 * u + 170 * u + 8 * u)
	draw_rect(Rect2(tag, Vector2(170 * u, 22 * u)), Color(0, 0, 0, 0.45))
	var m := tag + Vector2(12 * u, 11 * u)
	draw_colored_polygon(PackedVector2Array([m + Vector2(0, -5) * u, m + Vector2(5, 0) * u, m + Vector2(0, 5) * u, m + Vector2(-5, 0) * u]), Color(1, 0.85, 0.4))
	_text(tag + Vector2(24 * u, 16 * u), name, int(14 * u), Color(1, 1, 1, 0.95))
	if _ack_t > 0.0:
		_text(tag + Vector2(0, 40 * u), _ack, int(12 * u), Color(MapMarker.COLOR, clampf(_ack_t, 0.0, 1.0)))
	if _loc_t > 0.0 and manager.phase != MatchManager.Phase.BUY:
		var a := clampf(_loc_t / 0.6, 0.0, 1.0)
		var w := 360.0 * u
		var y := sz.y * 0.27
		draw_rect(Rect2(sz.x * 0.5 - w * 0.5, y, w, 3 * u), Color(1, 0.85, 0.4, 0.8 * a))
		_text(Vector2(0, y + 34 * u), name, int(30 * u), Color(1, 1, 1, a), HORIZONTAL_ALIGNMENT_CENTER, sz.x)


## Team pings floating in the world: a diamond in the ping's colour with who sent it, what it is and how far.
## Off screen they stick to the edge, pointing the way (like the map pin).
func _draw_comm_pings(sz: Vector2, u: float) -> void:
	if manager.comm_pings.is_empty() or manager.human == null:
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var now := manager.comm_time
	var margin := 46.0 * u
	var box := Rect2(Vector2(margin, margin + 90 * u), Vector2(sz.x - margin * 2.0, sz.y - margin - 90 * u - 150 * u))
	for pg in manager.comm_pings:
		var col := Comms.color(pg.id)
		col.a = clampf((float(pg.until) - now) / 0.6, 0.0, 1.0)
		var wp: Vector3 = pg.pos + Vector3(0, 0.9, 0)
		var sp := cam.unproject_position(wp)
		var behind := cam.is_position_behind(wp)
		var off := behind or not box.has_point(sp)
		var arrow := Vector2.ZERO
		if off:
			var dir := (sp - box.get_center()).normalized()
			if behind:
				dir = -dir
			if dir.length() < 0.01:
				dir = Vector2.DOWN
			var k := minf(box.size.x * 0.5 / maxf(absf(dir.x), 0.001), box.size.y * 0.5 / maxf(absf(dir.y), 0.001))
			sp = box.get_center() + dir * k
			arrow = dir
		# A pulse ring when it is fresh, so a new ping catches the eye.
		var age := Comms.PING_LIFE - (float(pg.until) - now)
		if age < 0.8 and not off:
			draw_arc(sp, (14 + age * 40) * u, 0, TAU, 28, Color(col, (0.8 - age) * col.a), 2.5 * u, true)
		var r := 12.0 * u
		draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -r * 1.35), sp + Vector2(r * 1.05, 0), sp + Vector2(0, r * 1.35),
			sp + Vector2(-r * 1.05, 0)]), Color(0, 0, 0, 0.55 * col.a))
		draw_colored_polygon(PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r * 0.78, 0), sp + Vector2(0, r),
			sp + Vector2(-r * 0.78, 0)]), col)
		if pg.id == "enemy":
			draw_line(sp + Vector2(-r * 0.32, -r * 0.32), sp + Vector2(r * 0.32, r * 0.32), Color(0, 0, 0, col.a), 2.0 * u)
			draw_line(sp + Vector2(r * 0.32, -r * 0.32), sp + Vector2(-r * 0.32, r * 0.32), Color(0, 0, 0, col.a), 2.0 * u)
		if off:
			var tip := sp + arrow * (r * 2.0)
			var side := Vector2(-arrow.y, arrow.x) * r * 0.5
			draw_colored_polygon(PackedVector2Array([tip, sp + arrow * (r * 1.3) + side, sp + arrow * (r * 1.3) - side]), col)
		var dist := Vector2(cam.global_position.x - pg.pos.x, cam.global_position.z - pg.pos.z).length()
		var label := "%dm" % int(round(dist)) if off else "%s  •  %s  •  %dm" % [str(pg.by).to_upper(), Comms.text(pg.id), int(round(dist))]
		_text(sp + Vector2(-120 * u, r * 1.35 + 18 * u), label, int(13 * u), col, HORIZONTAL_ALIGNMENT_CENTER, 240 * u)


## The team chat feed, right of the minimap (clear of the left FIRE button and the area name):
## "NAME: ROTATE", newest at the bottom, fading out.
func _draw_comm_feed(sz: Vector2, u: float) -> void:
	if manager.comm_chat.is_empty():
		return
	var now := manager.comm_time
	var y := 96.0 * u
	var x0 := 196.0 * u
	for line in manager.comm_chat:
		var a := clampf((float(line.until) - now) / 0.8, 0.0, 1.0)
		var col := Comms.color(line.id)
		var place := ""
		if Comms.is_ping(line.id) and FoundryMap.place_name(line.pos) != "":
			place = "  (%s)" % FoundryMap.place_name(line.pos)
		var who := "%s: " % str(line.by)
		draw_rect(Rect2(x0 - 6 * u, y - 17 * u, 300 * u, 23 * u), Color(0, 0, 0, 0.35 * a))
		_text(Vector2(x0, y), who, int(15 * u), Color(0.75, 0.9, 1.0, a))
		_text(Vector2(x0 + _font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, int(15 * u)).x, y),
			Comms.text(line.id) + place, int(15 * u), Color(col, a))
		y += 26 * u


## The comms wheel (COMMS held / T held): eight choices round a ring in the middle of the screen; the one
## your finger points at lights up. Let go in the middle for a smart ping where you aim.
func draw_comms_wheel(ci: CanvasItem, sz: Vector2, u: float) -> void:
	var c := sz * 0.5
	var R := 150.0 * u
	var sel := Comms.pick(PlayerInput.comms_dir)
	ci.draw_circle(c, R * 1.08, Color(0.03, 0.04, 0.06, 0.62))
	for i in 8:
		var e: Dictionary = Comms.WHEEL[i]
		var col: Color = e.color
		var a0 := i * TAU / 8.0 - PI / 8.0 - PI / 2.0
		var pts := PackedVector2Array([c + Vector2.from_angle(a0) * R * 0.38])
		for k in 9:
			pts.append(c + Vector2.from_angle(a0 + k * (TAU / 8.0) / 8.0) * R)
		pts.append(c + Vector2.from_angle(a0 + TAU / 8.0) * R * 0.38)
		ci.draw_colored_polygon(pts, Color(col, 0.75) if i == sel else Color(0.15, 0.17, 0.21, 0.82))
		ci.draw_polyline(pts + PackedVector2Array([pts[0]]), Color(col, 0.9 if i == sel else 0.35), 1.5 * u, true)
		var lp := c + Comms.slice_dir(i) * R * 0.69
		var tcol := Color(0.05, 0.05, 0.07) if i == sel else Color(col, 1.0)
		# Two-word labels go on two lines so they fit the slice.
		var words: PackedStringArray = str(e.text).split(" ")
		var lines: Array = [str(e.text)] if words.size() == 1 else [words[0], " ".join(words.slice(1))]
		var fs := int(14 * u)
		for li in lines.size():
			var tw := _font.get_string_size(lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var oy := (li - (lines.size() - 1) * 0.5) * fs * 1.05
			ci.draw_string(_font, lp + Vector2(-tw * 0.5, fs * 0.35 + oy), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tcol)
	ci.draw_circle(c, R * 0.33, Color(0.08, 0.09, 0.12, 0.92) if sel != -1 else Color(0.85, 0.85, 0.9, 0.85))
	var mid := "PING" if sel == -1 else ""
	if mid != "":
		var tw2 := _font.get_string_size(mid, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * u)).x
		ci.draw_string(_font, c + Vector2(-tw2 * 0.5, 6 * u), mid, HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * u), Color(0.05, 0.05, 0.07))
	# Where the finger points.
	var d := PlayerInput.comms_dir.limit_length(1.0)
	ci.draw_circle(c + d * R * 0.95, 5 * u, Color(1, 1, 1, 0.9))


## The dropped marker, as a pin floating in the world with its distance. Off screen it sticks to the edge, pointing the way.
func _draw_marker_beacon(sz: Vector2, u: float) -> void:
	if not MapMarker.active or manager.human == null or not manager.human_stats.alive:
		return
	var cam: Camera3D = manager.human.camera
	if cam == null:
		return
	var col := MapMarker.COLOR
	var wp := MapMarker.pos + Vector3(0, 1.7, 0)
	var c := sz * 0.5
	var sp := cam.unproject_position(wp)
	var behind := cam.is_position_behind(wp)
	var margin := 46.0 * u
	var box := Rect2(Vector2(margin, margin + 90 * u), Vector2(sz.x - margin * 2.0, sz.y - margin - 90 * u - 150 * u))   # clear of the top bar, ammo and health
	var off := behind or not box.has_point(sp)
	var arrow := Vector2.ZERO
	if off:
		var dir := (sp - c).normalized()
		if behind:
			dir = -dir
		if dir.length() < 0.01:
			dir = Vector2.DOWN
		var k := minf(box.size.x * 0.5 / maxf(absf(dir.x), 0.001), box.size.y * 0.5 / maxf(absf(dir.y), 0.001))
		sp = box.get_center() + dir * k
		arrow = dir
	var r := 16.0 * u
	var d := PackedVector2Array([sp + Vector2(0, -r * 1.3), sp + Vector2(r, 0), sp + Vector2(0, r * 1.3), sp + Vector2(-r, 0)])
	draw_colored_polygon(d, Color(0, 0, 0, 0.5))
	var inner := PackedVector2Array([sp + Vector2(0, -r), sp + Vector2(r * 0.76, 0), sp + Vector2(0, r), sp + Vector2(-r * 0.76, 0)])
	draw_colored_polygon(inner, col)
	draw_circle(sp, r * 0.28, Color(0.05, 0.1, 0.08))
	if not off:
		draw_line(sp + Vector2(0, r * 1.3), sp + Vector2(0, r * 1.3 + 14 * u), Color(col, 0.7), 2.0 * u)
	if off:
		var tip := sp + arrow * (r * 2.1)
		var side := Vector2(-arrow.y, arrow.x) * r * 0.55
		draw_colored_polygon(PackedVector2Array([tip, sp + arrow * (r * 1.3) + side, sp + arrow * (r * 1.3) - side]), col)
	var dist := Vector2(cam.global_position.x - MapMarker.pos.x, cam.global_position.z - MapMarker.pos.z).length()
	var label := "%dm" % int(round(dist))
	if not off:
		label = "%s  •  %dm" % [MapMarker.place_name().to_upper(), int(round(dist))]
		if MapMarker.by != "":
			label = MapMarker.by.to_upper() + "  •  " + label
	_text(sp + Vector2(-90 * u, r * 1.3 + 28 * u), label, int(14 * u), col, HORIZONTAL_ALIGNMENT_CENTER, 180 * u)


## Screen rectangle of the minimap (tapping it opens the big map).
func minimap_rect() -> Rect2:
	var u := get_viewport_rect().size.y / 720.0
	return Rect2(Vector2(14 * u, 34 * u), Vector2(170 * u, 170 * u))


var _map_base: Control
var _map_key: Array = []
var _map_paint := Callable()


func _paint_map_base(origin: Vector2, size: float, u: float, to_map: Callable) -> void:
	_map_base.draw_rect(Rect2(origin, Vector2(size, size)), Color(0, 0, 0, 0.45))
	# Small "expand" corner mark: the minimap is tappable.
	var ex := origin + Vector2(size, size) - Vector2(16, 16) * u
	_map_base.draw_rect(Rect2(ex, Vector2(12, 12) * u), Color(1, 1, 1, 0.55), false, 1.5 * u)
	_map_base.draw_line(ex + Vector2(3, 9) * u, ex + Vector2(9, 3) * u, Color(1, 1, 1, 0.55), 1.5 * u)
	for k in FoundryMap.AREAS:
		var r: Array = FoundryMap.AREAS[k]
		var a: Vector2 = to_map.call(Vector3(r[0], 0, r[2]))
		var b: Vector2 = to_map.call(Vector3(r[1], 0, r[3]))
		var rect := Rect2(Vector2(minf(a.x, b.x), minf(a.y, b.y)), (b - a).abs())
		var col := Color(0.75, 0.78, 0.82, 0.35)
		if k == "site_a" or k == "site_b":
			col = Color(1, 0.75, 0.35, 0.35)
		_map_base.draw_rect(rect, col)
	for site in ["A", "B"]:
		var pt: Vector3 = manager.map.wp(FoundryMap.SITE_WAYPOINT[site])
		var p: Vector2 = to_map.call(pt)
		_map_base.draw_string(_font, p - Vector2(6 * u, -6 * u), site, HORIZONTAL_ALIGNMENT_LEFT, -1, int(16 * u), Color(1, 0.85, 0.4))


func _draw_minimap(sz: Vector2, u: float, my_team: int) -> void:
	var size := 170.0 * u
	var origin := Vector2(14 * u, 34 * u)   # top-left, clear of the thumb buttons
	var scale := size / FoundryMap.BOUNDS.size.x
	var flip := manager.is_ffa() or manager.side_of_team(my_team) == MatchRules.Side.ATTACK  # attackers see their spawn at the bottom
	var to_map := func(p: Vector3) -> Vector2:
		var x := (p.x - FoundryMap.BOUNDS.position.x) * scale
		var y := (p.z - FoundryMap.BOUNDS.position.y) * scale
		if not flip:
			x = size - x
			y = size - y
		return origin + Vector2(x, y)
	# The floor plan never changes, so it is painted once on a layer behind this one.
	_map_base.visible = true
	var key := [size, flip, FoundryMap.MAP_ID]
	if key != _map_key:
		_map_key = key
		_map_paint = func(): _paint_map_base(origin, size, u, to_map)
		_map_base.queue_redraw()
	if manager.world:
		for sm in manager.world.smokes_of(-1 if manager.is_ffa() else my_team):
			MapPaint.smoke(self, to_map.call(sm.pos), float(sm.radius) * scale, u * 0.6, "")
	MapPaint.plans(self, Rect2(origin, Vector2(size, size)), flip, u * 0.6)
	# Spike
	if manager.spike.visible or manager.spike.state in [Spike.State.PLANTED, Spike.State.DROPPED]:
		MapPaint.spike_at(self, to_map.call(manager.spike.global_position), u * 0.6, manager.spike.state == Spike.State.PLANTED, false)
	if MapMarker.active:
		MapPaint.pin(self, to_map.call(MapMarker.pos), u * 0.55)
	for pg in manager.comm_pings:
		var mp: Vector2 = to_map.call(pg.pos)
		var pr := 5.5 * u
		draw_colored_polygon(PackedVector2Array([mp + Vector2(0, -pr), mp + Vector2(pr, 0), mp + Vector2(0, pr), mp + Vector2(-pr, 0)]),
			Comms.color(pg.id))
	# Combatants
	for s in manager.stats:
		if not s.alive:
			continue
		var body: Node3D = manager.bodies[s.id]
		var p: Vector2 = to_map.call(body.global_position)
		if s.team == my_team:
			var col := Color(0.45, 0.85, 1.0)
			if body == manager.human:
				col = Color(1, 1, 0.6)
				var fwd := -body.global_transform.basis.z
				var dir := Vector2(fwd.x, fwd.z) * (1.0 if flip else -1.0)
				draw_line(p, p + dir.normalized() * 10 * u, col, 2 * u)
			draw_circle(p, 4 * u, col)
			if s.has_spike:
				draw_arc(p, 6 * u, 0, TAU, 12, Color(1, 0.8, 0.3), 1.5 * u)
		elif manager.is_spotted(s):
			draw_circle(p, 4 * u, AgentVisuals.enemy_ui_color())


## Deathmatch scoreboard (hold TAB): one row per player in ranking order, with their agent's face,
## kills / deaths / assists and score. Your row is highlighted.
func _draw_ffa_scoreboard(sz: Vector2, u: float) -> void:
	var w := 700 * u
	var x := sz.x * 0.5 - w * 0.5
	var y := 150 * u
	var rows: Array = (manager as DeathmatchManager).ranking()
	var row_h := 40 * u
	draw_rect(Rect2(x - 12 * u, y - 34 * u, w + 24 * u, rows.size() * row_h + 56 * u), Color(0.04, 0.05, 0.07, 0.9))
	_text(Vector2(x, y), "#", int(15 * u), Color(1, 1, 1, 0.6))
	_text(Vector2(x + 90 * u, y), "PLAYER", int(15 * u), Color(1, 1, 1, 0.6))
	for h in [["KILLS", 380], ["DEATHS", 460], ["ASSISTS", 545], ["SCORE", 630]]:
		_text(Vector2(x + h[1] * u, y), h[0], int(15 * u), Color(1, 1, 1, 0.6))
	y += 12 * u
	var i := 1
	for st in rows:
		var mine: bool = st == manager.human_stats
		var r := Rect2(x - 6 * u, y, w + 12 * u, row_h - 4 * u)
		draw_rect(r, Color(0.45, 0.85, 1.0, 0.22) if mine else Color(1, 1, 1, 0.05 if i % 2 == 0 else 0.0))
		if i == 1:
			draw_rect(Rect2(r.position, Vector2(4 * u, r.size.y)), Color(1, 0.8, 0.35))
		var col := Color(0.6, 0.92, 1.0) if mine else Color(1, 1, 1, 0.92)
		if not st.alive:
			col.a *= 0.55
		var base := y + row_h * 0.62
		_text(Vector2(x, base), str(i), int(18 * u), col)
		var face := Rect2(x + 36 * u, y + 2 * u, row_h - 8 * u, row_h - 8 * u)
		var tex: Texture2D = AgentSelect._portraits.get(st.agent_id)
		if tex:
			var ts := tex.get_size()
			draw_texture_rect_region(tex, face, Rect2(ts.x * 0.15, 0, ts.x * 0.7, ts.y * 0.7))
		else:
			draw_rect(face, Color(0.2, 0.22, 0.28))
		_text(Vector2(x + 90 * u, base), "%s%s" % [st.display_name, ("  (you)" if mine else "")], int(17 * u), col)
		_text(Vector2(x + 380 * u, base), str(st.kills), int(18 * u), col)
		_text(Vector2(x + 460 * u, base), str(st.deaths), int(18 * u), col)
		_text(Vector2(x + 545 * u, base), str(st.assists), int(18 * u), col)
		_text(Vector2(x + 630 * u, base), str(st.score), int(18 * u), col)
		y += row_h
		i += 1


func _draw_scoreboard(sz: Vector2, u: float, my_team: int) -> void:
	if manager.is_ffa():
		_draw_ffa_scoreboard(sz, u)
		return
	var w := 720 * u
	var x := sz.x * 0.5 - w * 0.5
	var y := 160 * u
	draw_rect(Rect2(x - 12 * u, y - 34 * u, w + 24 * u, 420 * u), Color(0.04, 0.05, 0.07, 0.88))
	_text(Vector2(x, y), "PLAYER", int(15 * u), Color(1, 1, 1, 0.6))
	for h in [["K / D / A", 380], ["SCORE", 520], ["CREDITS", 620]]:
		_text(Vector2(x + h[1] * u, y), h[0], int(15 * u), Color(1, 1, 1, 0.6))
	y += 30 * u
	for t in [my_team, 1 - my_team]:
		var rows := []
		for s in manager.stats:
			if s.team == t:
				rows.append(s)
		rows.sort_custom(func(a, b): return a.score > b.score)
		for s in rows:
			var col := Color(0.55, 0.88, 1.0) if t == my_team else Color(1, 0.55, 0.5)
			if not s.alive:
				col.a = 0.5
			var name: String = s.display_name + ("  (you)" if not s.is_bot else "")
			_text(Vector2(x, y), name, int(17 * u), col)
			_text(Vector2(x + 380 * u, y), s.kda(), int(17 * u), col)
			_text(Vector2(x + 520 * u, y), str(s.score), int(17 * u), col)
			if t == my_team:
				_text(Vector2(x + 620 * u, y), str(s.credits), int(17 * u), Color(0.5, 1.0, 0.65, col.a))
			y += 30 * u
		y += 18 * u


## Results: title, score and scoreboard. The way out is a real button (match_main.gd).
func _draw_end(sz: Vector2, u: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.03, 0.04, 0.06, 0.96))
	var my_team := manager.human_stats.team if manager.human_stats else 0
	if manager.is_ffa():
		var rank: Array = (manager as DeathmatchManager).ranking()
		var place := rank.find(manager.human_stats) + 1
		var won := place == 1
		_text(Vector2(0, 88 * u), "VICTORY" if won else "PLACE %d" % place, int(54 * u),
			Color(0.4, 1.0, 0.7) if won else Color(1, 0.85, 0.5), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		_draw_ffa_scoreboard(sz, u)
		_draw_xp(sz, u)
		return
	var w: int = _end_info.get("winner_team", -1)
	var title := "DRAW"
	var col := Color(1, 1, 1)
	if w == my_team:
		title = "VICTORY"
		col = Color(0.4, 1.0, 0.7)
	elif w >= 0:
		title = "DEFEAT"
		col = Color(1, 0.4, 0.35)
	_text(Vector2(0, 74 * u), title, int(54 * u), col, HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	var sc: Array = _end_info.get("score", [0, 0])
	_text(Vector2(0, 112 * u), "%d  —  %d" % [sc[my_team], sc[1 - my_team]], int(28 * u), Color.WHITE,
		HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_draw_scoreboard(sz, u, my_team)
	_draw_xp(sz, u)


## Top right of the results: the XP this match earned, your level and the bar to the next one, and any
## achievement unlocked.
func _draw_xp(sz: Vector2, u: float) -> void:
	if career == null or career.result.is_empty():
		return
	var r: Dictionary = career.result
	var info := Career.level_info(int(Career.data().xp))
	var w := 300 * u
	var x := sz.x - w - 28 * u
	var y := 34 * u
	var gold := Color(1, 0.82, 0.35)
	var lv := int(info[0])
	var up := int(r.level_after) > int(r.level_before)
	_text(Vector2(x, y), "+%d XP" % int(r.xp), int(26 * u), gold)
	_text(Vector2(x, y), ("LEVEL UP!  " if up else "") + "LEVEL %d" % lv, int(18 * u),
		Color(0.5, 1.0, 0.7) if up else Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_RIGHT, w)
	var bar := Rect2(x, y + 14 * u, w, 10 * u)
	draw_rect(bar, Color(1, 1, 1, 0.12))
	draw_rect(Rect2(bar.position, Vector2(w * float(info[1]) / float(info[2]), bar.size.y)), gold)
	_text(Vector2(x, y + 42 * u), "%s  •  %d / %d to level %d" % [Career.title_for(lv), int(info[1]), int(info[2]), lv + 1],
		int(14 * u), Color(1, 1, 1, 0.6))
	_text(Vector2(x, y + 70 * u), "+%s CB" % ShopPanel.number(int(r.xp)), int(20 * u), gold)      # as many as XP (Crates)
	var ach: Array = r.get("achievements", [])
	if not ach.is_empty():
		_text(Vector2(x, y + 94 * u), "UNLOCKED: " + ", ".join(ach), int(15 * u), Color(0.6, 0.85, 1.0), HORIZONTAL_ALIGNMENT_LEFT, w)
