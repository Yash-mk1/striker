class_name LoadingScreen
extends CanvasLayer
## The screen between "PLAY" and the first round. It goes up before the match scene starts building, so
## the tap answers at once instead of freezing on the menu. While it is up it loads the heavy files
## (agent models, guns, the match scene) on a background thread with a real progress bar, switches
## scenes, then stays until the match has drawn a few frames (the first frames compile shaders and
## upload textures, which is where phones used to hitch) and fades out. Files load one after another,
## never all at once (that froze phones at 51%: see _run).
##
## Use LoadingScreen.go(get_tree(), "res://scenes/match.tscn") instead of change_scene_to_file.

const MIN_SECONDS := 1.4          # never a flash: long enough to read the tip
const STARTUP_MIN_SECONDS := 3.0  # the opening screen: long enough to see the artwork with the theme
const STARTUP_ART := preload("res://assets/brand/intro_art.png")
const VIDEO_PATH := "res://assets/video/loading_loop.ogv"   # gameplay loop behind the bar (muted)
const VIDEO_DIM := 0.38           # dark veil over the video so the text stays readable
const SETTLE_FRAMES := 24         # frames the new scene draws behind the screen before it lifts
const ITEM_STALL_MS := 12000      # a warm-up file that makes no progress this long is left for later
const SLOW_NOTE_MS := 6000        # after this long on one file, the status names it
const TIPS := [
	"Crouch to plant and defuse the spike.",
	"Smokes block sight, not bullets. Spray the edges.",
	"Counter-strafe: stop moving a moment before you shoot to be accurate.",
	"Peek wide with a flash. Peek tight without one.",
	"Save a round when you cannot win it. Credits carry over.",
	"Your ultimate charges from kills, orbs and plants.",
	"Listen for footsteps: running is loud, walking is quiet.",
	"Reload behind cover, never in the open.",
	"Zap Rift works before the round too; set it up in the buy phase.",
	"Heal between fights. Armour does not come back on its own.",
]
const RED := Color(1.0, 0.27, 0.33)
const BG_TOP := Color(0.028, 0.032, 0.06)
const BG_BOTTOM := Color(0.09, 0.035, 0.07)

static var _busy := false
## Resources loaded by the opening screen, kept so the first match doesn't load them again.
static var warm: Array = []
## Every file the last screen asked the loader for, in order (tests check they went one at a time).
static var requested: Array = []
static var most_at_once := 0
var _target := ""
var _startup := false             # the opening screen at app start (artwork background, warms the match files)
var _bar: ColorRect
var _bar_glow: ColorRect
var _status: Label
var _pct: Label
var _spinner: Control
var _root: Control
var _shown := 0.0
var _progress := 0.0
var _shown_progress := 0.0
var _video: VideoStreamPlayer
var _art: Control
var _skipped: Array = []          # warm-up files given up on (left to load when the match needs them)


## Starts a load. Does nothing if one is already running (a double tap on PLAY).
static func go(tree: SceneTree, scene_path: String, startup := false) -> void:
	if _busy:
		return
	_busy = true
	var s := LoadingScreen.new()
	s.name = "LoadingScreen"
	s._target = scene_path
	s._startup = startup
	tree.root.add_child.call_deferred(s)


## Everything worth having in memory before the first frame of a match.
static func preload_list(scene_path: String) -> Array:
	var out := [scene_path]
	if not (scene_path.ends_with("match.tscn") or scene_path.ends_with("range.tscn")):
		return out.filter(func(p): return ResourceLoader.exists(p))   # menus: nothing heavy to warm up
	for id in GameData.agent_order:
		out.append(AgentVisuals.model_path({"id": id}))
	var dir := DirAccess.open("res://models/weapons")
	if dir:
		for f in dir.get_files():
			if f.ends_with(".glb"):
				out.append("res://models/weapons/" + f)
	return out.filter(func(p): return ResourceLoader.exists(p))


func _ready() -> void:
	layer = 100
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_run.call_deferred()


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP     # taps must not reach the menu underneath
	add_child(_root)
	var grad := Gradient.new()
	grad.set_color(0, BG_TOP)
	grad.set_color(1, BG_BOTTOM)
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_from = Vector2(0.2, 0.0)
	gt.fill_to = Vector2(0.8, 1.0)
	var bg := TextureRect.new()
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)
	_build_video()
	if _startup:
		_build_startup_art()
	else:
		_build_title()
	_build_progress()


## A muted loop of real gameplay filling the screen (cropped to cover it), under a dark veil.
func _build_video() -> void:
	if not ResourceLoader.exists(VIDEO_PATH):
		return
	var stream := load(VIDEO_PATH) as VideoStream
	if stream == null:
		return
	_video = VideoStreamPlayer.new()
	_video.stream = stream
	_video.loop = true
	_video.expand = true
	_video.volume_db = -80.0
	_video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_video)
	_fit_video()
	_video.play()
	var veil := ColorRect.new()
	veil.color = Color(0.02, 0.02, 0.05, VIDEO_DIM)
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(veil)


## Fill the screen keeping the video's shape: crop the overflow instead of stretching.
func _fit_video() -> void:
	if _video == null:
		return
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	var aspect := 16.0 / 9.0
	var tex := _video.get_video_texture()
	if tex and tex.get_height() > 0:
		aspect = float(tex.get_width()) / float(tex.get_height())
	var sz := Vector2(vs.x, vs.x / aspect)
	if sz.y < vs.y:
		sz = Vector2(vs.y * aspect, vs.y)
	_video.size = sz
	_video.position = (vs - sz) * 0.5


## Opening screen: the boot artwork, with a dark band at the bottom so the bar and text stay readable.
func _build_startup_art() -> void:
	var edge := ColorRect.new()
	edge.color = Intro.BG
	edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(edge)
	if _video != null:
		edge.visible = false      # the video shows round the artwork instead
	var art := TextureRect.new()
	_art = art
	art.texture = STARTUP_ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(art)
	var shade := Gradient.new()
	shade.set_color(0, Color(0, 0, 0, 0))
	shade.set_color(1, Color(0, 0, 0, 0.8))
	var st := GradientTexture2D.new()
	st.gradient = shade
	st.fill_from = Vector2(0.5, 0.0)
	st.fill_to = Vector2(0.5, 1.0)
	var band := TextureRect.new()
	band.texture = st
	band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	band.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	band.offset_top = -170
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(band)


func _build_title() -> void:
	# Diagonal slashes, the same angle as the game's logo.
	var slashes := _Slashes.new()
	slashes.set_anchors_preset(Control.PRESET_FULL_RECT)
	slashes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(slashes)

	var title := Label.new()
	title.text = "IRONX"
	title.add_theme_font_size_override("font_size", 88)
	title.add_theme_color_override("font_color", Color(1, 1, 1, 0.96))
	title.add_theme_color_override("font_outline_color", RED)
	title.add_theme_constant_override("outline_size", 3)
	title.set_anchors_preset(Control.PRESET_CENTER)
	title.grow_horizontal = Control.GROW_DIRECTION_BOTH
	title.grow_vertical = Control.GROW_DIRECTION_BOTH
	title.offset_top = -120
	title.offset_bottom = -20
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(title)

	var setup := GameData.match_setup
	var agent := GameData.agent(str(setup.get("agent", "")))
	var mode_name := str(GameData.mode(str(setup.get("mode", ""))).get("name", ""))
	var line := Label.new()
	var who := str(agent.get("name", "")).to_upper()
	line.text = "%s%s%s" % [who, "   •   " if who != "" and mode_name != "" else "", mode_name.to_upper()]
	line.add_theme_font_size_override("font_size", 24)
	line.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	line.set_anchors_preset(Control.PRESET_CENTER)
	line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	line.offset_top = -10
	line.offset_bottom = 30
	line.offset_left = -400
	line.offset_right = 400
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(line)


func _build_progress() -> void:
	# Progress bar along the bottom, with a soft glow under it.
	var track := ColorRect.new()
	track.color = Color(1, 1, 1, 0.1)
	track.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	track.offset_left = 60
	track.offset_right = -60
	track.offset_top = -92
	track.offset_bottom = -88
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(track)
	_bar_glow = ColorRect.new()
	_bar_glow.color = Color(RED.r, RED.g, RED.b, 0.28)
	_bar_glow.position = Vector2(0, -5)
	_bar_glow.size = Vector2(0, 14)
	_bar_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_bar_glow)
	_bar = ColorRect.new()
	_bar.color = RED
	_bar.size = Vector2(0, 4)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(_bar)

	_status = Label.new()
	_status.text = "LOADING"
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_status.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_status.offset_left = 60
	_status.offset_top = -80
	_status.offset_bottom = -50
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_status)
	_pct = Label.new()
	_pct.text = "0%"
	_pct.add_theme_font_size_override("font_size", 18)
	_pct.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_pct.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_pct.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_pct.offset_right = -60
	_pct.offset_top = -80
	_pct.offset_bottom = -50
	_pct.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_pct)

	var tip := Label.new()
	tip.text = "TIP   " + str(TIPS[randi() % TIPS.size()])
	tip.add_theme_font_size_override("font_size", 17)
	tip.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	tip.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	tip.offset_left = 60
	tip.offset_top = -42
	tip.offset_bottom = -14
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(tip)

	# A turning diamond, so it is obvious the game has not hung.
	_spinner = _Spinner.new()
	_spinner.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_spinner.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_spinner.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_spinner.offset_right = -60
	_spinner.offset_bottom = -110
	_spinner.custom_minimum_size = Vector2(34, 34)
	_spinner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_spinner)


func _process(dt: float) -> void:
	_shown += dt
	if _video != null:
		_fit_video()
		if _art != null and _shown > 1.6:
			# The opening artwork gives way to the gameplay loop.
			_art.modulate.a = move_toward(_art.modulate.a, 0.0, dt * 1.5)
	_shown_progress = move_toward(_shown_progress, _progress, dt * 1.4)   # eases, never jumps
	var track_w: float = (_bar.get_parent() as Control).size.x
	_bar.size.x = track_w * _shown_progress
	_bar_glow.size.x = track_w * _shown_progress
	_pct.text = "%d%%" % int(round(_shown_progress * 100.0))


func _set_stage(text: String, progress: float) -> void:
	_status.text = text
	_progress = maxf(_progress, progress)


## Guns are merged and ability textures drawn the first time they are needed, which used to freeze a frame in the
## middle of a fight. Do all of it here, one piece per frame. Both are kept, so only the first match pays.
static var warmed := false


func _warm_first_uses(tree: SceneTree) -> void:
	if warmed:
		return
	_set_stage("PREPARING EFFECTS", 0.72)
	await ModelFactory.prewarm(tree)
	for kind in Vfx.KINDS:
		Vfx.tex(kind)
		await tree.process_frame
	warmed = true


func _run() -> void:
	var tree := get_tree()
	await tree.process_frame        # let the screen draw once before any work
	await tree.process_frame
	requested.clear()
	most_at_once = 0
	var list := preload_list(_target)
	if _startup:
		# Also warm the agents and guns now, so PLAY gets to the map sooner.
		for p in preload_list("res://scenes/match.tscn"):
			if p.ends_with(".glb") and not p in list:
				list.append(p)
	# One file at a time. Asking for all of them at once filled every loader thread on a phone; the
	# loaders then waited on the renderer while the renderer waited for a free thread to compile its
	# shaders, and the game froze for good (the "stuck at 51%" screen). One at a time always leaves
	# threads free, and a file already in memory is skipped.
	var total := list.size()
	_set_stage("LOADING AGENTS AND WEAPONS", 0.0)
	for n in total:
		var p: String = list[n]
		if p != _target and ResourceLoader.has_cached(p):
			if _startup:
				warm.append(ResourceLoader.load(p))      # already in memory: this returns at once
			_set_stage("LOADING AGENTS AND WEAPONS", 0.7 * (n + 1) / float(total))
			continue
		if ResourceLoader.load_threaded_request(p) != OK:
			continue
		requested.append(p)
		var busy := 0
		for q in requested:
			if ResourceLoader.load_threaded_get_status(q) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				busy += 1
		most_at_once = maxi(most_at_once, busy)
		var started := Time.get_ticks_msec()
		var last_move := started
		var last_f := -1.0
		while true:
			var prog := []
			var st := ResourceLoader.load_threaded_get_status(p, prog)
			if st != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				break
			var f: float = float(prog[0]) if not prog.is_empty() else 0.0
			var now := Time.get_ticks_msec()
			if f > last_f + 0.001:
				last_f = f
				last_move = now
			_set_stage("LOADING AGENTS AND WEAPONS", 0.7 * (n + f) / float(total))
			if p != _target and now - last_move > ITEM_STALL_MS:
				# A warm-up file that stopped moving: don't wait on it, the match loads what it needs.
				_skipped.append(p)
				break
			if now - started > SLOW_NOTE_MS:
				_status.text = "STILL LOADING — %s" % p.get_file().get_basename().replace("_", " ").to_upper()
			await tree.process_frame
		_set_stage("LOADING AGENTS AND WEAPONS", 0.7 * (n + 1) / float(total))
		if not _skipped.is_empty():
			break
	var packed := ResourceLoader.load_threaded_get(_target) as PackedScene
	if packed == null:
		packed = load(_target) as PackedScene
	if _startup:
		for p in list:
			if p != _target and not p in _skipped and ResourceLoader.load_threaded_get_status(p) == ResourceLoader.THREAD_LOAD_LOADED:
				warm.append(ResourceLoader.load_threaded_get(p))
	if _target.ends_with("match.tscn") or _target.ends_with("range.tscn"):
		await _warm_first_uses(tree)
	_set_stage("OPENING THE MENU" if _startup else "BUILDING THE MAP", 0.75)
	await tree.process_frame        # draw the new label before the scene builds (that call blocks)
	await tree.process_frame
	tree.change_scene_to_packed(packed)
	_set_stage("GETTING READY", 0.9)
	# Wait for the new scene, then for it to draw a while.
	var waited := 0
	while tree.current_scene == null or tree.current_scene.scene_file_path != _target:
		await tree.process_frame
		waited += 1
		if waited > 600:
			break
	for i in SETTLE_FRAMES:
		await tree.process_frame
		_progress = 0.9 + 0.1 * float(i + 1) / float(SETTLE_FRAMES)
	while _shown < (STARTUP_MIN_SECONDS if _startup else MIN_SECONDS):
		await tree.process_frame
	_set_stage("READY", 1.0)
	_shown_progress = 1.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	await tw.finished
	_busy = false
	queue_free()


## Soft diagonal bands behind the title.
class _Slashes extends Control:
	func _draw() -> void:
		var s := size
		var cols := [Color(1.0, 0.27, 0.33, 0.06), Color(1.0, 1.0, 1.0, 0.03), Color(1.0, 0.27, 0.33, 0.04)]
		var xs := [0.12, 0.30, 0.78]
		var ws := [0.07, 0.025, 0.1]
		for i in 3:
			var x: float = s.x * xs[i]
			var w: float = s.x * ws[i]
			draw_colored_polygon(PackedVector2Array([
				Vector2(x + s.y * 0.25, 0), Vector2(x + w + s.y * 0.25, 0),
				Vector2(x + w - s.y * 0.25, s.y), Vector2(x - s.y * 0.25, s.y)]), cols[i])


class _Spinner extends Control:
	func _process(_dt: float) -> void:
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var a := Time.get_ticks_msec() * 0.004
		var r := 13.0
		var pts := PackedVector2Array()
		for i in 4:
			var ang := a + i * PI * 0.5
			pts.append(c + Vector2(cos(ang), sin(ang)) * r)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1.0, 0.27, 0.33, 0.95), 2.5, true)
		draw_circle(c, 2.5, Color(1, 1, 1, 0.85))
