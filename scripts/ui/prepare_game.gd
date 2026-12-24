class_name PrepareGame
extends CanvasLayer
## "Get everything ready?": asked on the main menu once per game version. YES builds both maps behind this screen, looks
## round each one, and plays every ability effect once. The phone's graphics driver compiles a shader the first time it
## has to draw it (that is the stutter in a first match); compiled ones are kept on the phone, so this only needs doing
## once per version. Nothing is downloaded. Also in Settings > Graphics > PREPARE GAME.

const MAPS := ["foundry", "monsoon"]
const MENU := "res://scenes/main.tscn"
const MATCH := "res://scenes/match.tscn"
const STOPS := 14                   # places looked at per map
const FRAMES := 3                   # frames per look
const SCENE_WAIT_MS := 60000        # a scene that never opens: give up, back to the menu

static var running := false
static var forced := false          # tests: ask on a computer too
static var last_ms := 0             # how long the last run took
var _bar: ProgressBar
var _label: Label
var _card: Control
var _stop := false
var _on_closed: Callable


static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "?"))


static func wanted() -> bool:
	return Settings.prepared_version != version() and (forced or OS.has_feature("mobile")) and not running


## The question. `closed` runs when the player says NOT NOW (after YES the menu opens again by itself).
static func ask(tree: SceneTree, closed := Callable()) -> PrepareGame:
	var s := PrepareGame.new()
	s.name = "PrepareGame"
	s._on_closed = closed
	tree.root.add_child(s)
	s._question()
	return s


static func start(tree: SceneTree) -> PrepareGame:
	var s := PrepareGame.new()
	s.name = "PrepareGame"
	tree.root.add_child(s)
	s._run()
	return s


func _init() -> void:
	layer = 95
	process_mode = Node.PROCESS_MODE_ALWAYS


## A dark sheet over everything (its colour hides the maps being built) with a card in the middle.
func _sheet(dark: float) -> VBoxContainer:
	for c in get_children():
		c.queue_free()
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.055, dark)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_card = center
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(660, 0)
	v.add_theme_constant_override("separation", 16)
	center.add_child(v)
	return v


func _text(v: Control, t: String, px: int, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", col)
	v.add_child(l)
	return l


func _button(t: String, col: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 22)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(10)
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	return b


func _question() -> void:
	var v := _sheet(0.9)
	_text(v, "GET EVERYTHING READY?", 34)
	_text(v, "Loads both maps and every ability effect once, so your first matches start faster and stutter less. " \
		+ "Nothing is downloaded. Once per game version.", 21, Color(1, 1, 1, 0.75))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var yes := _button("YES, PREPARE", Color(0.25, 0.7, 0.45), _run)
	yes.name = "Yes"
	row.add_child(yes)
	var no := _button("NOT NOW", Color(1, 1, 1, 0.14), func():
		_done_asking()
		queue_free()
		if _on_closed.is_valid():
			_on_closed.call())
	no.name = "NotNow"
	no.add_to_group("go_back")
	row.add_child(no)
	_text(v, "You can do it later in Settings > Graphics.", 16, Color(1, 1, 1, 0.45))


## Not asked again for this version. Written before the work starts, so a phone that can't finish it isn't asked for ever.
func _done_asking() -> void:
	Settings.prepared_version = version()
	Settings.save_settings()


func _run() -> void:
	if running:
		return
	running = true
	_done_asking()
	var v := _sheet(1.0)
	_text(v, "PREPARING IRONX", 34)
	_label = _text(v, "", 20, Color(1, 1, 1, 0.7))
	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 14)
	_bar.show_percentage = false
	_bar.max_value = 1.0
	var full := StyleBoxFlat.new()
	full.bg_color = Color(1.0, 0.27, 0.33)
	full.set_corner_radius_all(7)
	var empty := full.duplicate() as StyleBoxFlat
	empty.bg_color = Color(1, 1, 1, 0.12)
	_bar.add_theme_stylebox_override("fill", full)
	_bar.add_theme_stylebox_override("background", empty)
	v.add_child(_bar)
	var stop := _button("STOP", Color(1, 1, 1, 0.14), func(): _stop = true)
	stop.name = "Stop"
	stop.add_to_group("go_back")
	v.add_child(stop)
	_text(v, "Keep the game open. This is only needed once per version.", 16, Color(1, 1, 1, 0.45))
	var began := Time.get_ticks_msec()
	var tree := get_tree()
	var keep_setup: Dictionary = GameData.match_setup
	var bus := AudioServer.get_bus_index("Master")
	var had_theme := Sfx.theme_playing()       # leaving the menu fades it out
	var was_muted := AudioServer.is_bus_mute(bus)
	AudioServer.set_bus_mute(bus, true)
	Net.leave()
	for i in MAPS.size():
		if _stop:
			break
		await _map(tree, MAPS[i], float(i) / MAPS.size(), 1.0 / MAPS.size(), i == 0)
	GameData.match_setup = keep_setup
	_say("OPENING THE MENU", 1.0)
	PlayerInput.release_mouse()
	tree.change_scene_to_file(MENU)
	await _scene(tree, MENU)
	if had_theme:
		Sfx.play_theme()
	AudioServer.set_bus_mute(bus, was_muted)
	last_ms = Time.get_ticks_msec() - began
	running = false
	queue_free()


func _say(t: String, k: float) -> void:
	_label.text = t
	_bar.value = k


func _scene(tree: SceneTree, path: String) -> bool:
	var t0 := Time.get_ticks_msec()
	while tree.current_scene == null or tree.current_scene.scene_file_path != path:
		if Time.get_ticks_msec() - t0 > SCENE_WAIT_MS:
			return false
		await tree.process_frame
	for i in 6:
		await tree.process_frame
	return true


func _map(tree: SceneTree, id: String, from: float, part: float, effects: bool) -> void:
	_say("LOADING %s" % MapLayouts.map_name(id).to_upper(), from + part * 0.05)
	await tree.process_frame
	await tree.process_frame
	# A real match that never leaves its buy phase, so nobody fights and nothing is recorded.
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "map": id,
		"agent": GameData.agent_order[0], "overrides": {"buy_time": 9999.0}}
	if tree.current_scene and tree.current_scene.scene_file_path == MATCH:
		tree.change_scene_to_file(MATCH)
		await tree.process_frame
		await tree.process_frame
	else:
		tree.change_scene_to_file(MATCH)
	if not await _scene(tree, MATCH):
		_stop = true
		return
	var ms := tree.current_scene
	for n in ["match_hud", "touch", "buy_menu", "hud"]:
		(ms.get(n) as CanvasItem).visible = false
	var cam := Camera3D.new()
	cam.fov = 80
	cam.far = 400
	ms.add_child(cam)
	cam.make_current()
	var names: Array = FoundryMap.WAYPOINTS.keys()
	for i in STOPS:
		if _stop:
			return
		_say("LOOKING ROUND %s" % MapLayouts.map_name(id).to_upper(), from + part * (0.2 + 0.5 * i / STOPS))
		var p: Array = FoundryMap.WAYPOINTS[names[i * names.size() / STOPS]]
		cam.global_position = Vector3(p[0], 1.7, p[1])
		for q in 4:
			cam.rotation.y = q * PI * 0.5
			for f in FRAMES:
				await tree.process_frame
	if effects and is_instance_valid(ms):
		await _effects(tree, ms.manager.world, cam, from + part * 0.7, part * 0.3)


## Every ability effect once, in front of the camera (nobody is hurt: no damage, no team).
func _effects(tree: SceneTree, w: AbilityWorld, cam: Camera3D, from: float, part: float) -> void:
	var at := cam.global_position - Vector3(0, 1.65, 0) - cam.global_transform.basis.z * 7.0
	var area := {"kind": "area", "radius": 3.0, "duration": 1.5, "dps": 0.0}
	var list := [{"kind": "smoke", "radius": 3.0, "duration": 1.5}, area, area.merged({"style": "orbital", "delay": 0.2}),
		{"kind": "firewall", "yaw": cam.rotation.y + PI * 0.5, "length": 6.0, "height": 3.5, "duration": 1.5, "dps": 0.0, "heal": 0.0},
		{"kind": "blight", "radius": 4.0, "duration": 1.5, "slow": 1.0, "fire_slow": 1.0, "dps": 0.0},
		{"kind": "cataclysm", "radius": 4.0, "delay": 0.3, "concuss": 0.0}]
	for i in list.size():
		if _stop or not is_instance_valid(w):
			return
		_say("PREPARING ABILITIES", from + part * i / list.size())
		w.spawn(list[i].merged({"pos": at, "team": 0, "caster": -1, "label": "Prepare"}))
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 700:
			await tree.process_frame
	if is_instance_valid(w):
		w.clear_all()
