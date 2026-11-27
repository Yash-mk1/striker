extends Node
## Player settings, saved to user://settings.cfg. Autoloaded as `Settings`.

signal changed

const PATH := "user://settings.cfg"

var look_sensitivity: float = 1.0      # touch: degrees per screen-height of drag = 180 * this
var ads_sensitivity: float = 0.8
var mouse_sensitivity: float = 0.12    # desktop testing: degrees per pixel
var quality: int = 1                   # 0 low, 1 medium, 2 high
var show_fps: bool = true
var buy_presets: Dictionary = {}       # tier -> preset, see BuyPresets (empty until the player defines them)
var aim_assist: int = 1                # 0 off, 1 low (slows your swipe over an enemy), 2 high
var gyro_ads: bool = false             # phone: tilt to fine-aim while scoped
var gyro_sens: float = 1.0
var footstep_hints: bool = true        # on-screen footstep direction markers (phones can't hear well)
var controls_opacity: float = 0.55
var button_scale: float = 1.0
var crosshair_height: float = 3.0      # degrees the crosshair sits above screen centre (0 = centred)
var button_layout: Dictionary = {}
var infinite_ammo: bool = false        # training only: shots don't use ammo, no reloading     # touch button id -> [anchor x, anchor y, size scale] (custom layout)
var force_touch_ui: bool = false
var player_name: String = "Player%d" % (randi() % 900 + 100)        # show touch controls on desktop for testing


func _ready() -> void:
	load_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	look_sensitivity = cfg.get_value("controls", "look_sensitivity", look_sensitivity)
	ads_sensitivity = cfg.get_value("controls", "ads_sensitivity", ads_sensitivity)
	mouse_sensitivity = cfg.get_value("controls", "mouse_sensitivity", mouse_sensitivity)
	controls_opacity = cfg.get_value("controls", "opacity", controls_opacity)
	button_scale = cfg.get_value("controls", "button_scale", button_scale)
	crosshair_height = cfg.get_value("controls", "crosshair_height", crosshair_height)
	button_layout = cfg.get_value("controls", "button_layout", button_layout)
	infinite_ammo = cfg.get_value("training", "infinite_ammo", infinite_ammo)
	quality = cfg.get_value("video", "quality", quality)
	show_fps = cfg.get_value("video", "show_fps", show_fps)
	aim_assist = cfg.get_value("controls", "aim_assist", aim_assist)
	buy_presets = cfg.get_value("buy", "presets", buy_presets)
	gyro_ads = cfg.get_value("controls", "gyro_ads", gyro_ads)
	gyro_sens = cfg.get_value("controls", "gyro_sens", gyro_sens)
	footstep_hints = cfg.get_value("controls", "footstep_hints", footstep_hints)
	player_name = cfg.get_value("profile", "name", player_name)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "look_sensitivity", look_sensitivity)
	cfg.set_value("controls", "ads_sensitivity", ads_sensitivity)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("controls", "opacity", controls_opacity)
	cfg.set_value("controls", "button_scale", button_scale)
	cfg.set_value("controls", "crosshair_height", crosshair_height)
	cfg.set_value("controls", "button_layout", button_layout)
	cfg.set_value("training", "infinite_ammo", infinite_ammo)
	cfg.set_value("video", "quality", quality)
	cfg.set_value("video", "show_fps", show_fps)
	cfg.set_value("controls", "aim_assist", aim_assist)
	cfg.set_value("buy", "presets", buy_presets)
	cfg.set_value("controls", "gyro_ads", gyro_ads)
	cfg.set_value("controls", "gyro_sens", gyro_sens)
	cfg.set_value("controls", "footstep_hints", footstep_hints)
	cfg.set_value("profile", "name", player_name)
	cfg.save(PATH)
	changed.emit()


func use_touch_ui() -> bool:
	return force_touch_ui or DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") \
		or OS.get_cmdline_user_args().has("--touch")


## Applies render scale / shadow quality to a viewport and sun light.
func apply_quality(vp: Viewport, sun: DirectionalLight3D) -> void:
	var scales := [0.6, 0.8, 1.0]
	vp.scaling_3d_scale = scales[clampi(quality, 0, 2)]
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.msaa_3d = Viewport.MSAA_DISABLED if quality == 0 else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality < 2 else Viewport.SCREEN_SPACE_AA_DISABLED
	if sun:
		sun.shadow_enabled = quality > 0
		sun.directional_shadow_max_distance = 40.0 if quality == 1 else 70.0
