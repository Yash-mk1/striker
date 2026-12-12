class_name PerfGovernor
extends Node
## Keeps the game smooth on a phone: if the frame rate stays well under the cap for a few seconds
## (a busy fight, or the phone getting hot and throttling), it lowers the 3D resolution step by step,
## then turns shadows off, then anti-aliasing (and simplifies far meshes sooner). When things are smooth again for a while it slowly gives the quality back,
## never above what the player picked in Settings.

const SAMPLE := 0.5          # seconds per FPS sample
const DROP_AFTER := 4.0      # seconds of low FPS before stepping down
const RAISE_AFTER := 25.0    # seconds of good FPS before stepping back up
const GRACE := 6.0           # seconds after the match starts before the FPS is judged
const STALL := 0.25          # a single frame longer than this is a stall, not sustained slowness
const MIN_SCALE := 0.5
const STEP := 0.1

var viewport: Viewport
var sun: DirectionalLight3D
var level := 0               # 0 = as set; 1.. = steps down (resolution, then shadows)
var _acc := 0.0
var _frames := 0
var _low_t := 0.0
var _good_t := 0.0
var fps_avg := 60.0
# Frame-time telemetry for the on-screen readout.
static var current: PerfGovernor
var worst_ms := 0.0          # slowest frame in the last few seconds
var hitches := 0             # frames that took more than twice the target
var _worst_hold := 0.0
var _worst_now := 0.0
var _clock := 0.0
var _raised_at := -1000.0    # when quality was last given back
var _min_level := 0          # best level allowed (a raise that fails again is not repeated)


static func attach(parent: Node, vp: Viewport, sun_: DirectionalLight3D) -> PerfGovernor:
	var g := PerfGovernor.new()
	g.name = "PerfGovernor"
	g.viewport = vp
	g.sun = sun_
	current = g
	parent.add_child(g)
	Settings.apply_quality(vp, sun_)
	return g


func target_fps() -> float:
	return float(Settings.fps_cap) if Settings.fps_cap > 0 else 60.0


func _exit_tree() -> void:
	if current == self:
		current = null


func _process(dt: float) -> void:
	_clock += dt
	var ms := dt * 1000.0
	_worst_now = maxf(_worst_now, ms)
	_worst_hold += dt
	if _worst_hold >= 3.0:
		worst_ms = _worst_now
		_worst_now = 0.0
		_worst_hold = 0.0
	if ms > maxf(2.0 * 1000.0 / target_fps(), 34.0):
		hitches += 1
	if _clock < GRACE or dt > STALL:
		return      # loading and one-off stalls (a map build, a shader compile) are not "the phone is too slow"
	_acc += dt
	_frames += 1
	if _acc < SAMPLE:
		return
	fps_avg = lerpf(fps_avg, _frames / _acc, 0.5)
	feed(fps_avg, _acc)
	_acc = 0.0
	_frames = 0


## One FPS sample over `span` seconds (separate so tests can drive it).
func feed(fps: float, span: float) -> void:
	if not Settings.auto_quality:
		_min_level = 0
		if level != 0:
			level = 0
			_apply()
		return
	var tgt := target_fps()
	if fps < tgt * 0.8:
		_low_t += span
		_good_t = 0.0
	elif fps > tgt * 0.95:
		_good_t += span
		_low_t = 0.0
	else:
		_low_t = maxf(_low_t - span, 0.0)
	if _low_t >= DROP_AFTER and level < max_level():
		level += 1
		_low_t = 0.0
		if _clock - _raised_at < 90.0:
			# We gave quality back and it was too much: stop trying that level (each change is a small hitch).
			_min_level = level
		_apply()
		Events.toast.emit("Lowered graphics a little to keep it smooth")
	elif _good_t >= RAISE_AFTER and level > _min_level:
		level -= 1
		_good_t = 0.0
		_raised_at = _clock
		_apply()


## One line for the on-screen readout.
func status_line() -> String:
	return "%d FPS  %.1f ms  worst %.0f  hitches %d  •  %d draws  %dk tris  •  Q%d L%d %d%%" % [
		Engine.get_frames_per_second(), 1000.0 / maxf(Engine.get_frames_per_second(), 1.0), worst_ms, hitches,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0),
		Settings.quality, level, int(round(current_scale() * 100.0))]


func max_level() -> int:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return steps + (2 if Settings.quality > 0 else 0)


func current_scale() -> float:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return maxf(Settings.base_render_scale() - STEP * mini(level, steps), MIN_SCALE)


func shadows_on() -> bool:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return Settings.quality > 0 and level <= steps


## Last resort (after resolution and shadows): no MSAA, and LODs kick in twice as early.
func lean_mode() -> bool:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return Settings.quality > 0 and level > steps + 1


func _apply() -> void:
	if viewport:
		viewport.scaling_3d_scale = current_scale()
		var lean := lean_mode()
		viewport.msaa_3d = Viewport.MSAA_DISABLED if (lean or Settings.quality == 0) else Viewport.MSAA_2X
		viewport.mesh_lod_threshold = Settings.lod_threshold() * (2.0 if lean else 1.0)
	if sun:
		sun.shadow_enabled = shadows_on()
