extends Node
## Player settings, saved to user://settings.cfg. Autoloaded as `Settings`.

signal changed

const PATH := "user://settings.cfg"

var look_sensitivity: float = 1.0      # touch: degrees per screen-height of drag = 180 * this
var ads_sensitivity: float = 0.8
var mouse_sensitivity: float = 0.12    # desktop testing: degrees per pixel
var quality: int = 1                   # 0 low, 1 medium, 2 high, 3 ultra
var show_fps: bool = false
var fps_cap: int = 60                  # 30 / 60 / 90 / 120 (0 = no cap)
var render_scale: float = 0.0          # 0 = from quality; else 0.5..1.0 of the screen resolution
var auto_quality: bool = true
# Test switches for the two map optimisations whose cost differs from phone to phone (both off = as before the perf pass).
var occlusion_culling: bool = false    # skip what is hidden behind walls (saves GPU work, costs CPU every frame)
var map_batching: bool = false         # merge map props into fewer meshes (fewer draw calls; takes effect next match)
var prepared_version := ""            # the game version this phone was prepared for (see PrepareGame)
var new_fx := true                    # abilities drawn with Effekseer (see Efk); off = the older particles
var enemy_outline: int = 1             # 0 off, 1 red, 2 yellow, 3 purple (see AgentVisuals.OUTLINE_COLORS)
var tutorial_done: bool = false          # drop resolution/shadows when the FPS dips (heat, busy fights)
var buy_presets: Dictionary = {}       # tier -> preset, see BuyPresets (empty until the player defines them)
var aim_assist: int = 1                # 0 off, 1 low (slows your swipe over an enemy), 2 high
var gyro_ads: bool = false             # phone: tilt to fine-aim while scoped
var gyro_sens: float = 1.0
var footstep_hints: bool = true        # on-screen footstep direction markers (phones can't hear well)
var controls_opacity: float = 0.55
var button_scale: float = 1.0
var crosshair_height: float = 3.0      # degrees the crosshair sits above screen centre (0 = centred)
var crosshair_follows_spray := false   # crosshair, sights and scope climb with the bullets while spraying
# Crosshair look (Settings > Crosshair; drawn by Crosshair.draw)
var crosshair_style: int = 0           # 0 cross that opens with spread, 1 fixed cross, 2 dot, 3 circle
var crosshair_color: int = 0           # index into Crosshair.COLORS
var crosshair_size: float = 1.0        # line length (x 7 px at 720p)
var crosshair_thickness: float = 2.0
var crosshair_gap: float = 4.0         # inner gap at rest
var crosshair_outline := true
var crosshair_dot := true
var gun_skins: Dictionary = {}         # gun id -> finish id (GunSkins.FINISHES), first-person look only
var button_layout: Dictionary = {}
var infinite_ammo: bool = true         # training only: magazines and ability charges never go down     # touch button id -> [anchor x, anchor y, size scale] (custom layout)
var force_touch_ui: bool = false
var play_choice: Dictionary = {}       # main menu: the mode, bots, map and side you queued with last
var last_agent := ""                  # the agent you locked in last (Deathmatch starts as them)
var player_name: String = "Player%d" % (randi() % 900 + 100)        # show touch controls on desktop for testing


const RUN_FLAG := "user://running.flag"
var last_session_crashed := false   # the game didn't close cleanly last time (see Profile > error log)


func _ready() -> void:
	load_settings()
	last_session_crashed = FileAccess.file_exists(RUN_FLAG)
	_set_run_flag(true)
	get_tree().scene_changed.connect(_on_scene_changed)
	_on_scene_changed.call_deferred()


## Menus (intro, main menu, lobby) don't need the match frame rate. Phones with 90/120 Hz screens
## would otherwise run the 3D lobby at full refresh and warm up before the match even starts
## (mobile shooters cap their lobbies the same way). The match and range set their own cap.
const MENU_FPS := 30


## Before the player picks a limit: 90 on phones whose screen can show it, 60 otherwise.
func default_fps_cap() -> int:
	return 90 if OS.has_feature("mobile") and DisplayServer.screen_get_refresh_rate() > 85.0 else 60


func menu_fps() -> int:
	if not OS.has_feature("mobile"):
		return fps_cap
	return mini(MENU_FPS, fps_cap) if fps_cap > 0 else MENU_FPS


func _on_scene_changed() -> void:
	var sc := get_tree().current_scene
	if sc == null:
		return
	var p := sc.scene_file_path
	if p.ends_with("match.tscn") or p.ends_with("range.tscn"):
		return
	Engine.max_fps = menu_fps()


## A flag file exists while the game is in the foreground; a clean exit or going to the background
## removes it. Found at start-up = the last session crashed.
func _set_run_flag(on: bool) -> void:
	if on:
		var f := FileAccess.open(RUN_FLAG, FileAccess.WRITE)
		if f:
			f.store_string(Time.get_datetime_string_from_system())
	elif FileAccess.file_exists(RUN_FLAG):
		DirAccess.remove_absolute(RUN_FLAG)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PREDELETE:
			_set_run_flag(false)
		NOTIFICATION_APPLICATION_RESUMED:
			_set_run_flag(true)


## The newest log file's last lines (for "copy error log").
static func read_log_tail(lines := 200) -> String:
	var dir := "user://logs"
	var best := ""
	var best_t := 0
	var d := DirAccess.open(dir)
	if d == null:
		return ""
	for f in d.get_files():
		if not f.ends_with(".log"):
			continue
		var t := FileAccess.get_modified_time(dir + "/" + f)
		if t >= best_t:
			best_t = t
			best = dir + "/" + f
	if best == "":
		return ""
	var all := FileAccess.get_file_as_string(best).split("\n")
	return "\n".join(all.slice(maxi(0, all.size() - lines)))


func load_settings() -> void:
	fps_cap = default_fps_cap()
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	var sk = cfg.get_value("skins", "guns", {})
	gun_skins = sk if sk is Dictionary else {}
	look_sensitivity = cfg.get_value("controls", "look_sensitivity", look_sensitivity)
	ads_sensitivity = cfg.get_value("controls", "ads_sensitivity", ads_sensitivity)
	mouse_sensitivity = cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity)
	controls_opacity = cfg.get_value("controls", "opacity", controls_opacity)
	button_scale = cfg.get_value("controls", "button_scale", button_scale)
	crosshair_height = cfg.get_value("controls", "crosshair_height", crosshair_height)
	crosshair_follows_spray = bool(cfg.get_value("controls", "crosshair_follows_spray", crosshair_follows_spray))
	button_layout = cfg.get_value("controls", "button_layout", button_layout)
	crosshair_style = clampi(int(cfg.get_value("crosshair", "style", crosshair_style)), 0, 3)
	crosshair_color = clampi(int(cfg.get_value("crosshair", "color", crosshair_color)), 0, 6)
	crosshair_size = clampf(float(cfg.get_value("crosshair", "size", crosshair_size)), 0.4, 2.5)
	crosshair_thickness = clampf(float(cfg.get_value("crosshair", "thickness", crosshair_thickness)), 1.0, 5.0)
	crosshair_gap = clampf(float(cfg.get_value("crosshair", "gap", crosshair_gap)), 0.0, 14.0)
	crosshair_outline = bool(cfg.get_value("crosshair", "outline", crosshair_outline))
	crosshair_dot = bool(cfg.get_value("crosshair", "dot", crosshair_dot))
	infinite_ammo = cfg.get_value("training", "infinite_ammo2", infinite_ammo)
	quality = cfg.get_value("video", "quality", quality)
	fps_cap = cfg.get_value("video", "fps_cap", fps_cap)
	render_scale = cfg.get_value("video", "render_scale", render_scale)
	auto_quality = cfg.get_value("video", "auto_quality", auto_quality)
	occlusion_culling = bool(cfg.get_value("video", "occlusion_culling", occlusion_culling))
	map_batching = bool(cfg.get_value("video", "map_batching", map_batching))
	prepared_version = str(cfg.get_value("video", "prepared_version", prepared_version))
	new_fx = bool(cfg.get_value("video", "new_fx", new_fx))
	enemy_outline = clampi(int(cfg.get_value("video", "enemy_outline", enemy_outline)), 0, 3)
	tutorial_done = cfg.get_value("profile", "tutorial_done", tutorial_done)
	show_fps = cfg.get_value("video", "show_fps", show_fps)
	show_fps = cfg.get_value("video", "show_fps", show_fps)
	aim_assist = cfg.get_value("controls", "aim_assist", aim_assist)
	buy_presets = migrate_presets(cfg.get_value("buy", "presets", buy_presets))
	gyro_ads = cfg.get_value("controls", "gyro_ads", gyro_ads)
	gyro_sens = cfg.get_value("controls", "gyro_sens", gyro_sens)
	footstep_hints = cfg.get_value("controls", "footstep_hints", footstep_hints)
	player_name = cfg.get_value("profile", "name", player_name)
	play_choice = cfg.get_value("profile", "play_choice", play_choice)
	last_agent = str(cfg.get_value("profile", "last_agent", last_agent))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("controls", "ads_sensitivity", ads_sensitivity)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "opacity", controls_opacity)
	cfg.set_value("controls", "button_scale", button_scale)
	cfg.set_value("controls", "crosshair_height", crosshair_height)
	cfg.set_value("controls", "crosshair_follows_spray", crosshair_follows_spray)
	cfg.set_value("controls", "button_layout", button_layout)
	cfg.set_value("crosshair", "style", crosshair_style)
	cfg.set_value("crosshair", "color", crosshair_color)
	cfg.set_value("crosshair", "size", crosshair_size)
	cfg.set_value("crosshair", "thickness", crosshair_thickness)
	cfg.set_value("crosshair", "gap", crosshair_gap)
	cfg.set_value("crosshair", "outline", crosshair_outline)
	cfg.set_value("crosshair", "dot", crosshair_dot)
	cfg.set_value("training", "infinite_ammo2", infinite_ammo)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "fps_cap", fps_cap)
	cfg.set_value("video", "render_scale", render_scale)
	cfg.set_value("video", "auto_quality", auto_quality)
	cfg.set_value("video", "occlusion_culling", occlusion_culling)
	cfg.set_value("video", "map_batching", map_batching)
	cfg.set_value("video", "prepared_version", prepared_version)
	cfg.set_value("video", "new_fx", new_fx)
	cfg.set_value("video", "enemy_outline", enemy_outline)
	cfg.set_value("profile", "tutorial_done", tutorial_done)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("buy", "presets", buy_presets)
	cfg.set_value("controls", "gyro_ads", gyro_ads)
	cfg.set_value("controls", "gyro_sens", gyro_sens)
	cfg.set_value("controls", "footstep_hints", footstep_hints)
	cfg.set_value("profile", "name", player_name)
	cfg.set_value("profile", "play_choice", play_choice)
	cfg.set_value("profile", "last_agent", last_agent)
	cfg.set_value("skins", "guns", gun_skins)
	cfg.save(PATH)
	changed.emit()


func use_touch_ui() -> bool:
	return force_touch_ui or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or OS.get_cmdline_user_args().has("--touch")


## Applies render scale / shadow quality to a viewport and sun light.
func base_render_scale() -> float:
	if render_scale > 0.0:
		return clampf(render_scale, 0.5, 1.0)
	return [0.6, 0.8, 1.0, 1.0][clampi(quality, 0, 3)]


func apply_quality(vp: Viewport, sun: DirectionalLight3D) -> void:
	Engine.max_fps = fps_cap
	vp.scaling_3d_scale = base_render_scale()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.mesh_lod_threshold = lod_threshold()
	vp.use_occlusion_culling = occlusion_culling
	# Anisotropic filtering samples a texture several times per pixel at grazing angles (floors):
	# off on Low, 2x on Medium, 4x on High.
	vp.anisotropic_filtering_level = [Viewport.ANISOTROPY_DISABLED, Viewport.ANISOTROPY_2X, Viewport.ANISOTROPY_4X, Viewport.ANISOTROPY_16X][clampi(quality, 0, 3)]
	# One anti-aliasing method only: MSAA on Medium/High. (FXAA on top of MSAA was an extra full-screen
	# pass for a barely visible gain, and Low has no AA at all; the render-scale upscale already softens edges.)
	# High: 4x. Phone GPUs resolve MSAA inside their on-chip tiles, so 4x costs little over 2x and the
	# thin edges (rails, gun barrels, window frames) stop crawling.
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_4X, Viewport.MSAA_4X][clampi(quality, 0, 3)]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	# 16-bit shadow map: half the memory traffic; 1024 is plenty for the one-cascade Medium shadow.
	RenderingServer.directional_shadow_atlas_set_size([1024, 1024, 2048, 4096][clampi(quality, 0, 3)], true)
	# Softer shadow edges: PCF taps are cheap next to the extra full-screen passes we already skip.
	RenderingServer.directional_soft_shadow_filter_set_quality(
		[RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][clampi(quality, 0, 3)])
	apply_sun(sun)
	apply_environment(vp.find_world_3d().environment if vp.find_world_3d() else null)


## Mesh LOD: how many pixels of error a simplified mesh may show before the full one is used.
## Higher = the auto-generated LODs (characters, guns, props) kick in closer. Like the mobile
## shooters' per-tier LOD bias: Low swaps to simple meshes early, High keeps detail.
func lod_threshold() -> float:
	return [4.0, 2.0, 1.0, 0.5][clampi(quality, 0, 3)]


## Shadow settings per quality: Low none, Medium one cascade, High two, Ultra four and further.
func apply_sun(sun: DirectionalLight3D) -> void:
	if sun == null:
		return
	sun.shadow_enabled = quality > 0
	sun.directional_shadow_mode = [DirectionalLight3D.SHADOW_ORTHOGONAL, DirectionalLight3D.SHADOW_ORTHOGONAL,
		DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS][clampi(quality, 0, 3)]
	sun.directional_shadow_max_distance = [25.0, 32.0, 55.0, 90.0][clampi(quality, 0, 3)]
	sun.shadow_blur = [1.0, 1.4, 1.8, 1.6][clampi(quality, 0, 3)]


## Glow is a chain of full-screen passes: only on High and Ultra.
func apply_environment(env: Environment) -> void:
	if env == null:
		return
	env.glow_enabled = quality >= 2
	if quality >= 2:
		# Soft bloom round the brightest things (sun-lit walls, furnace glow, ability effects), like Valorant's.
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
		env.glow_intensity = 0.55
		env.glow_strength = 1.0
		env.glow_bloom = 0.06
		env.glow_hdr_threshold = 0.95
		env.glow_hdr_scale = 2.0
		for lvl in 7:
			env.set_glow_level(lvl, 1.0 if lvl in [2, 4, 5] else 0.0)


## Weapon ids from before the IRONX rename, so saved buy presets keep working.
const OLD_GUN_IDS := {"classic": "sidekick", "ghost": "hush", "sheriff": "hammer", "spectre": "wasp",
	"phantom": "kestrel", "vandal": "raptor", "operator": "longbow"}


static func migrate_presets(p: Dictionary) -> Dictionary:
	var out := p.duplicate(true)
	for tier in out:
		var pr: Dictionary = out[tier]
		for k in ["gun", "side"]:
			if OLD_GUN_IDS.has(str(pr.get(k, ""))):
				pr[k] = OLD_GUN_IDS[str(pr[k])]
	return out
