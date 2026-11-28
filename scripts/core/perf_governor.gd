class_name PerfGovernor
extends Node
## Keeps the game smooth on a phone: if the frame rate stays well under the cap for a few seconds
## (a busy fight, or the phone getting hot and throttling), it lowers the 3D resolution step by step,
## then turns shadows off. When things are smooth again for a while it slowly gives the quality back,
## never above what the player picked in Settings.

const SAMPLE := 0.5          # seconds per FPS sample
const DROP_AFTER := 4.0      # seconds of low FPS before stepping down
const RAISE_AFTER := 25.0    # seconds of good FPS before stepping back up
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


static func attach(parent: Node, vp: Viewport, sun_: DirectionalLight3D) -> PerfGovernor:
	var g := PerfGovernor.new()
	g.name = "PerfGovernor"
	g.viewport = vp
	g.sun = sun_
	parent.add_child(g)
	Settings.apply_quality(vp, sun_)
	return g


func target_fps() -> float:
	return float(Settings.fps_cap) if Settings.fps_cap > 0 else 60.0


func _process(dt: float) -> void:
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
		_apply()
		Events.toast.emit("Lowered graphics a little to keep it smooth")
	elif _good_t >= RAISE_AFTER and level > 0:
		level -= 1
		_good_t = 0.0
		_apply()


func max_level() -> int:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return steps + (1 if Settings.quality > 0 else 0)


func current_scale() -> float:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return maxf(Settings.base_render_scale() - STEP * mini(level, steps), MIN_SCALE)


func shadows_on() -> bool:
	var steps := int(round((Settings.base_render_scale() - MIN_SCALE) / STEP))
	return Settings.quality > 0 and level <= steps


func _apply() -> void:
	if viewport:
		viewport.scaling_3d_scale = current_scale()
	if sun:
		sun.shadow_enabled = shadows_on()
