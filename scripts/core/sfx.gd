extends Node
## Sound effect player with pooled 2D and 3D voices. Autoloaded as `Sfx`.
## Sounds live in res://audio/sfx/<name>.wav. Swap the files to change the sound.

const DIR := "res://audio/sfx/"
const THEME := "res://audio/music/intro_theme.ogg"
const THEME_DB := -5.0
const POOL_2D := 12
const POOL_3D := 16

var _streams: Dictionary = {}
var _p2d: Array[AudioStreamPlayer] = []
var _p3d: Array[AudioStreamPlayer3D] = []
var _i2d := 0
var _i3d := 0


## Every sound is decoded once at start-up, so the first shot / first footstep never stalls the game.
const ALL := ["agent_lock", "agent_pick", "bot_down", "buy", "death", "dry_fire", "equip", "hit_body", "hit_head", "jump", "kill_confirm", "land",
	"reload", "round_lose", "round_start", "round_win", "shot_heavy_pistol", "shot_knife", "shot_pistol",
	"shot_pistol_suppressed", "shot_rifle", "shot_rifle_suppressed", "shot_smg", "shot_sniper", "spike_beep",
	"spike_defuse", "spike_explode", "spike_plant", "spike_tap", "step"]


func _ready() -> void:
	for n in ALL:
		_stream(n)
	for i in POOL_2D:
		var p := AudioStreamPlayer.new()
		p.bus = "Master"
		add_child(p)
		_p2d.append(p)
	for i in POOL_3D:
		var p3 := AudioStreamPlayer3D.new()
		p3.unit_size = 6.0
		p3.max_distance = 80.0
		p3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(p3)
		_p3d.append(p3)


func _stream(sound: String) -> AudioStream:
	if _streams.has(sound):
		return _streams[sound]
	var path := DIR + sound + ".wav"
	var s: AudioStream = load(path) if ResourceLoader.exists(path) else null
	_streams[sound] = s
	return s


var _theme: AudioStreamPlayer


## The opening theme: started by the opening screen, plays through once.
func play_theme() -> void:
	if _theme != null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = load(THEME)
	p.volume_db = THEME_DB
	add_child(p)
	p.finished.connect(func():
		if _theme == p:
			_theme = null
		p.queue_free())
	_theme = p
	p.play()


func theme_playing() -> bool:
	return _theme != null and _theme.playing


## Quietly ends the theme (you left the menu).
func fade_theme(seconds: float = 0.6) -> void:
	if _theme == null:
		return
	var p := _theme
	_theme = null
	var tw := p.create_tween()
	tw.tween_property(p, "volume_db", -50.0, seconds)
	tw.tween_callback(p.queue_free)


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(sound)
	if s == null:
		return
	var p := _p2d[_i2d]
	_i2d = (_i2d + 1) % POOL_2D
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()


func play_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	var s := _stream(sound)
	if s == null:
		return
	var p := _p3d[_i3d]
	_i3d = (_i3d + 1) % POOL_3D
	if not p.is_inside_tree():
		return
	p.global_position = pos
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.play()
