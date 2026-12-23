extends Node
## Sound effect player with pooled 2D and 3D voices. Autoloaded as `Sfx`.
## Sounds live in res://audio/sfx/<name>.wav. Swap the files to change the sound.

const DIR := "res://audio/sfx/"
const THEME := "res://audio/music/intro_theme.ogg"
const THEME_DB := -5.0
const POOL_2D := 12
const POOL_3D := 24          # room for ability sounds on top of gunfire

var _streams: Dictionary = {}
var _p2d: Array[AudioStreamPlayer] = []
var _p3d: Array[AudioStreamPlayer3D] = []
var _i2d := 0
var _i3d := 0
var played: Array = []         # the last sounds played, newest last (tests check these)
var counts: Dictionary = {}     # sound -> times played since start (tests)


## Every sound is decoded once at start-up, so the first shot / first footstep never stalls the game.
const ALL := ["agent_lock", "agent_pick", "bot_down", "buy", "death", "dry_fire", "equip", "hit_body", "hit_head", "jump", "kill_confirm", "kill_devil", "kill_dragon", "kill_galaxy", "kill_magma", "kill_neon", "kill_nightmare", "kill_tiger", "land",
	"reload", "round_lose", "round_start", "round_win", "shot_heavy_pistol", "shot_knife", "shot_pistol",
	"shot_pistol_suppressed", "shot_rifle", "shot_rifle_suppressed", "shot_smg", "shot_sniper",
	"shot_smg_light", "shot_shotgun", "shot_marksman", "shot_burst", "shot_lmg", "spike_beep",
	"spike_defuse", "spike_explode", "spike_plant", "spike_tap", "step",
	"ab_alert", "ab_artillery", "ab_blast", "ab_blight", "ab_boost", "ab_charge", "ab_dart", "ab_dash", "ab_dread",
	"ab_drone", "ab_drone_loop", "ab_fire", "ab_firewall", "ab_flash_charge", "ab_flash_pop", "ab_gust", "ab_heal",
	"ab_lock", "ab_ping", "ab_quake", "ab_revive", "ab_seeker", "ab_shatter", "ab_smoke", "ab_stun", "ab_tele_in",
	"ab_tele_out", "ab_throw", "ab_trap", "ab_ult", "ab_updraft", "ab_wall", "step_stone", "step_tile", "step_wood", "comm_ping", "comm_enemy", "comm_chat"]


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


func _note(sound: String) -> void:
	played.append(sound)
	counts[sound] = int(counts.get(sound, 0)) + 1
	if played.size() > 64:
		played.pop_front()


func play(sound: String, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	_note(sound)
	var s := _stream(sound)
	if s == null:
		return
	var p := _p2d[_i2d]
	_i2d = (_i2d + 1) % POOL_2D
	p.stream = s
	p.volume_db = volume_db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.play()


## A sound that keeps looping on `node` (a drone's rotors) and stops when the node goes away.
func loop_on(node: Node3D, sound: String, volume_db: float = 0.0) -> AudioStreamPlayer3D:
	_note(sound)
	var s := _stream(sound)
	if s == null or node == null:
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = s
	p.volume_db = volume_db
	p.unit_size = 5.0
	p.max_distance = 45.0
	p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	p.autoplay = true
	node.add_child(p)
	return p


func play_at(sound: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> void:
	_note(sound)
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
