class_name TacticalMap
extends Control
## Full-screen map for map-targeted abilities (e.g. Smokes, Artillery Strike).
## It is the same labelled map as the zoomed minimap, facing the same way. Tap spots, then
## CONFIRM. A smoke shows as a solid disc at its real size, exactly where it will appear
## (smokes near a doorway move into it), with the name of that place. Abilities with a range show only
## the part of the map you can reach from where you stand; a tap outside it does nothing.

signal closed
signal finger_up(index: int)

var bounds := Rect2(-50, -50, 100, 100)   # world XZ shown
var areas: Array = []                       # [x0, x1, z0, z1] walkable rects (Training only)
var manager: MatchManager                   # set in matches: draws the labelled match map
var world: AbilityWorld
var player: Node3D
var _max := 1
var _points: Array[Vector3] = []
var _cb: Callable
var _confirm: Button
var _cancel: Button
var _title: Label
var _hint: Label
var _ability: Dictionary = {}
var _plan_world: AbilityWorld        # set while planning before the round
var _on_remove: Callable
var _refused := 0.0          # 1..0 after a tap out of reach


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 24)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_title)
	_hint = Label.new()
	_hint.add_theme_font_size_override("font_size", 16)
	_hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)
	_confirm = _btn("CONFIRM", Color(0.25, 0.7, 0.45))
	_cancel = _btn("CANCEL", Color(0.4, 0.2, 0.2))
	resized.connect(_layout)


func _process(dt: float) -> void:
	if visible:
		_confirm.text = "PLACE" if _plan_world != null and _plan_world.waiting_for_round() else "CONFIRM"
		_refused = move_toward(_refused, 0.0, dt * 1.6)
		queue_redraw()   # players move and smokes run out while the map is open


## Taps are read straight from the touchscreen (any finger), not from emulated mouse
## clicks: Godot only turns the FIRST finger into a mouse click, so a tap made while
## another finger rests on the joystick never reached the map before.
func _input(event: InputEvent) -> void:
	if not visible:
		return
	var pos := Vector2.INF
	if event is InputEventScreenTouch and event.pressed:
		pos = event.position
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT \
			and event.device != InputEvent.DEVICE_ID_EMULATION:
		pos = event.position   # desktop mouse
	elif event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
		if event is InputEventScreenTouch:
			finger_up.emit(event.index)     # a thumb lifted off the joystick or a button
		get_viewport().set_input_as_handled()   # the map owns the screen while open
		return
	if pos == Vector2.INF:
		return
	get_viewport().set_input_as_handled()
	tap(pos)


## Handles one tap at screen position `pos`: confirm, cancel or place a spot.
func tap(pos: Vector2) -> void:
	if _confirm.get_global_rect().has_point(pos):
		_do_confirm()
	elif _cancel.get_global_rect().has_point(pos):
		if _on_remove.is_valid():
			_on_remove.call()
		cancel()
	elif _map_rect().has_point(pos):
		if not reachable(_to_world(pos)):
			_refused = 1.0
			Sfx.play("dry_fire", -8.0)
			queue_redraw()
			return
		if _points.size() >= _max:
			_points.remove_at(0)
		_points.append(_to_world(pos))
		Sfx.play("equip", -8.0, 1.4)
		_confirm.modulate = Color.WHITE
		queue_redraw()


## Metres this ability reaches from the player (INF = the whole map).
func reach() -> float:
	return float(_ability.get("params", {}).get("range", INF)) if _is_smoke() and player != null else INF


func reachable(at: Vector3) -> bool:
	return player == null or Vector2(at.x - player.global_position.x, at.z - player.global_position.z).length() <= reach()


## Blacks out everything out of reach and draws the edge (it flashes red after a tap outside).
func _draw_reach(r: Rect2, scale: float, u: float) -> void:
	if reach() == INF:
		return
	var c := _to_screen(player.global_position).clamp(r.position, r.end)
	var ring := PackedVector2Array()
	for i in 72:
		ring.append(c + Vector2.from_angle(TAU * i / 72.0) * reach() * scale)
	# Left and right of the player separately: a circle inside a rectangle would leave a hole, which can't be drawn.
	for half in [Rect2(r.position, Vector2(c.x - r.position.x, r.size.y)), Rect2(Vector2(c.x, r.position.y), Vector2(r.end.x - c.x, r.size.y))]:
		if half.size.x < 1.0:
			continue
		var box := PackedVector2Array([half.position, Vector2(half.end.x, half.position.y), half.end, Vector2(half.position.x, half.end.y)])
		for poly in Geometry2D.clip_polygons(box, ring):
			draw_colored_polygon(poly, Color(0.02, 0.03, 0.05, 1.0))
	var edge := Color(0.75, 0.6, 1.0, 0.9).lerp(Color(1.0, 0.3, 0.25), _refused)
	for line in Geometry2D.intersect_polyline_with_polygon(ring + PackedVector2Array([ring[0]]),
			PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])):
		draw_polyline(line, edge, (2.5 + 2.0 * _refused) * u, true)


func cancel() -> void:
	visible = false
	closed.emit()


func _do_confirm() -> void:
	if _points.is_empty():
		Sfx.play("dry_fire", -6.0)
		return
	var pts := _points.duplicate()
	visible = false
	closed.emit()
	_cb.call(pts)


## Before the round: the spots are only placed. CONFIRM says so, and CANCEL removes a plan that is already there.
func plan_mode(w: AbilityWorld, has_plan: bool, on_remove: Callable) -> void:
	_plan_world = w
	_hint.text = _hint.text.replace("CONFIRM", "PLACE").trim_suffix(".") + ".\nThey wait there: tap the ability again when the round starts to use it."
	if has_plan:
		_on_remove = on_remove
		_cancel.text = "REMOVE"


## Spots to start with (placed before).
func preset(spots: Array) -> void:
	for p in spots:
		if _points.size() < _max and reachable(p):
			_points.append(p)
	if not _points.is_empty():
		_confirm.modulate = Color.WHITE
	queue_redraw()


## Where a spot of `ab` really ends up, seen from `from` (smokes move into doorways).
func landing_of(point: Vector3, ab: Dictionary, from: Vector3) -> Vector3:
	return AbilityWorld.smoke_spot(point, from, ab.get("params", {}), world != null and world.snap_enabled()).pos if str(ab.get("type", "")) == "map_smoke" else point


func _btn(t: String, c: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(220, 70)
	b.add_theme_font_size_override("font_size", 24)
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE   # taps are handled in _input
	add_child(b)
	return b


func _layout() -> void:
	var sz := get_viewport_rect().size
	_confirm.position = Vector2(sz.x - 250, sz.y - 180)
	_cancel.position = Vector2(sz.x - 250, sz.y - 95)
	_title.position = Vector2(sz.x - 252, 14)
	_title.size = Vector2(232, 0)
	_hint.position = Vector2(sz.x - 252, 80)
	_hint.size = Vector2(232, 0)


var area_mode := false   # Total Lock: label the tapped spot with the area it seals


func open(max_points: int, cb: Callable, title: String, hint := "", areas_only := false, ability := {}) -> void:
	_max = maxi(max_points, 1)
	_cb = cb
	_points.clear()
	_plan_world = null
	_on_remove = Callable()
	_cancel.text = "CANCEL"
	_ability = ability
	area_mode = areas_only
	_title.text = title.to_upper()
	if hint != "":
		_hint.text = hint.left(1).to_upper() + hint.substr(1)
	else:
		_hint.text = "Tap up to %d spot%s on the map, then CONFIRM" % [_max, "" if _max == 1 else "s"]
		if reach() != INF:
			_hint.text += ". You can only smoke inside the ring (%d m)" % int(reach())
	_refused = 0.0
	_confirm.modulate = Color(1, 1, 1, 0.45)   # lights up once a spot is placed
	visible = true
	_layout()
	queue_redraw()


## As big as the screen allows, left of the title and buttons.
func _map_rect() -> Rect2:
	var sz := get_viewport_rect().size
	var side := minf(sz.y - 24.0, sz.x - 290.0)
	return Rect2(Vector2(maxf((sz.x - 270.0 - side) * 0.5, 10.0), (sz.y - side) * 0.5), Vector2(side, side))


func _flip() -> bool:
	return MapPaint.upright(manager)


func _to_screen(p: Vector3) -> Vector2:
	return MapPaint.to_screen(p, _map_rect(), _flip(), bounds)


func _to_world(s: Vector2) -> Vector3:
	return MapPaint.to_world(s, _map_rect(), _flip(), bounds)


func _is_smoke() -> bool:
	return str(_ability.get("type", "")) == "map_smoke"


## Where a tapped spot really ends up: {pos, snapped, place}. Same rule the ability itself uses.
func landing(point: Vector3) -> Dictionary:
	var pos := point
	var snapped := false
	if _is_smoke() and player != null:
		var spot := AbilityWorld.smoke_spot(point, player.global_position, _ability.get("params", {}),
			world != null and world.snap_enabled())
		pos = spot.pos
		snapped = spot.snapped
	var place := ""
	if manager != null:
		place = FoundryMap.place_name(pos)
	return {"pos": pos, "snapped": snapped, "place": place}


func _draw() -> void:
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.02, 0.03, 0.05, 0.96))
	var r := _map_rect()
	var flip := _flip()
	var scale := r.size.x / bounds.size.x
	var team: int = player.team if player != null and "team" in player else -1
	if manager != null:
		MapPaint.areas(self, r, flip)
	else:
		draw_rect(r, Color(0.12, 0.13, 0.16))
		for a in areas:
			var p0 := _to_screen(Vector3(a[0], 0, a[2]))
			var p1 := _to_screen(Vector3(a[1], 0, a[3]))
			draw_rect(Rect2(p0, p1 - p0).abs(), Color(0.55, 0.58, 0.64, 0.55))
	if manager != null:
		MapPaint.labels(self, manager, r, flip, u)
		MapPaint.live_smokes(self, world, team, r, flip, u, true, bounds)
		MapPaint.people(self, manager, r, flip, u, false)
	else:
		MapPaint.live_smokes(self, world, team, r, flip, u, true, bounds)
		# Training: show the ledges and the bots too, so you know where you are playing.
		for top in Perch.tops(get_tree()):
			var pt := _to_screen(top)
			draw_rect(Rect2(pt - Vector2(7, 7) * u, Vector2(14, 14) * u), Color(0.55, 0.85, 1.0, 0.85))
			draw_rect(Rect2(pt - Vector2(7, 7) * u, Vector2(14, 14) * u), Color(1, 1, 1, 0.8), false, 1.5)
		for b in get_tree().get_nodes_in_group("assist_targets"):
			if b is Node3D and b.visible and b != player:
				draw_circle(_to_screen((b as Node3D).global_position), 4.0 * u, AgentVisuals.enemy_ui_color())
	MapPaint.zones(self, world, r, flip, bounds)
	_draw_reach(r, scale, u)
	if manager == null and player:
		var pp := _to_screen(player.global_position)
		draw_circle(pp, 7, Color(1, 1, 0.5))
		var fwd: Vector3 = player.aim_direction() if player.has_method("aim_direction") else Vector3.FORWARD
		draw_line(pp, pp + Vector2(fwd.x, fwd.z).normalized() * 18, Color(1, 1, 0.5), 3)
	var radius := float(_ability.get("params", {}).get("radius", 0.0))
	var list: Array[String] = []
	for i in _points.size():
		var spot := landing(_points[i])
		var sp := _to_screen(spot.pos)
		if _is_smoke():
			MapPaint.smoke(self, sp, radius * scale, u, "", true)
			MapPaint.text(self, sp + Vector2(-6, 8) * u, str(i + 1), int(24 * u), Color.WHITE)
			var label := "SMOKE %d" % (i + 1)
			if spot.place != "":
				label += "  •  " + str(spot.place)
			MapPaint.name_tag(self, sp + Vector2(0, radius * scale + 4.0 * u), label, u, true)
			list.append("Smoke %d: %s%s" % [i + 1, spot.place if spot.place != "" else "placed",
				"  (moved into the doorway)" if spot.snapped else ""])
			continue
		var gold := Color(1.0, 0.65, 0.2)
		if radius > 0.0:
			draw_circle(sp, radius * scale, Color(gold, 0.28))
			draw_arc(sp, radius * scale, 0, TAU, 48, gold, 2.5 * u, true)
		draw_circle(sp, 12 * u, gold)
		draw_arc(sp, 12 * u, 0, TAU, 24, Color.WHITE, 2 * u, true)
		MapPaint.text(self, sp + Vector2(-5, 6) * u, str(i + 1), int(18 * u), Color.WHITE)
		var where: String = spot.place
		if area_mode:
			var an := AbilityWorld.lock_area_for(_points[i])
			where = ("%s SITE" % an) if an != "Mid" else "MID"
			MapPaint.text(self, sp + Vector2(22, 8) * u, where, int(26 * u), gold)
		if where != "":
			list.append("Spot %d: %s" % [i + 1, where])
	_draw_side_panel(sz, u, list)


## Right column: where each picked spot is, and what the colours mean.
func _draw_side_panel(sz: Vector2, u: float, list: Array[String]) -> void:
	var font := ThemeDB.fallback_font
	var x := sz.x - 252.0
	var hint_h := font.get_multiline_string_size(_hint.text, HORIZONTAL_ALIGNMENT_LEFT, 232, 16).y
	var y := _hint.position.y + hint_h + 42.0
	for line in list:
		draw_multiline_string(font, Vector2(x, y), line, HORIZONTAL_ALIGNMENT_LEFT, 232, 17, 3, Color(1, 0.9, 0.55))
		y += font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, 232, 17, 3).y + 8.0
	y = maxf(y + 10.0, sz.y - 300.0)
	var keys := [[MapPaint.SMOKE_FILL, "Smoke"], [Color(1, 1, 0.6), "You"]]
	if manager != null:
		keys.append_array([[Color(0.45, 0.85, 1.0), "Teammate"], [AgentVisuals.enemy_ui_color(), "Spotted enemy"]])
	for k in keys:
		if y > sz.y - 190.0:
			break
		draw_circle(Vector2(x + 9, y - 5), 8, k[0])
		draw_string(font, Vector2(x + 26, y), k[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.8))
		y += 24.0
