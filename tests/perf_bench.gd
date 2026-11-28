extends Node
## Perf benchmark. Run headless for script/physics cost, or under xvfb (opengl3) for render counts.
##   godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/perf_bench.tscn -- --mode=swiftplay
var WARM := 240
var SAMPLE := 900

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := "swiftplay"
	var still := false
	for a in args:
		if a.begins_with("--mode="):
			mode = a.substr(7)
		elif a.begins_with("--quality="):
			get_tree().root.get_node("Settings").quality = int(a.substr(10))
		elif a.begins_with("--still"):
			still = true
		elif a.begins_with("--frames="):
			SAMPLE = int(a.substr(9))
			WARM = mini(WARM, 120)
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": mode, "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	await get_tree().process_frame
	for i in 30:
		await get_tree().process_frame
	var m = scene.manager
	if scene.buy_menu:
		scene.buy_menu.visible = false
	m.time_left = 9999.0 if still else 0.05
	for i in WARM:
		await get_tree().process_frame
	var proc: Array[float] = []
	var phys: Array[float] = []
	var objs: Array[float] = []
	var calls: Array[float] = []
	var prims: Array[float] = []
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	var last := t0
	var frame_ms: Array[float] = []
	for i in SAMPLE:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frame_ms.append((now - last) / 1000.0)
		last = now
		proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
		phys.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
		objs.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
		calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		prims.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	print("BENCH mode=%s" % mode)
	print("  script _process  avg %.3f ms  p99 %.3f ms  max %.3f ms" % [_avg(proc), _pct(proc, 0.99), proc.max()])
	print("  physics process  avg %.3f ms  p99 %.3f ms  max %.3f ms" % [_avg(phys), _pct(phys, 0.99), phys.max()])
	print("  wall frame       avg %.3f ms  p99 %.3f ms  max %.3f ms" % [_avg(frame_ms), _pct(frame_ms, 0.99), frame_ms.max()])
	print("  render objects %.0f  draw calls %.0f  primitives %.0f" % [_avg(objs), _avg(calls), _avg(prims)])
	print("  nodes %d  objects %d  orphans %d  mem %.1f MB" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])
	print("  physics 3d active %d  pairs %d  islands %d" % [Performance.get_monitor(Performance.PHYSICS_3D_ACTIVE_OBJECTS), Performance.get_monitor(Performance.PHYSICS_3D_COLLISION_PAIRS), Performance.get_monitor(Performance.PHYSICS_3D_ISLAND_COUNT)])
	get_tree().quit()

func _avg(a: Array[float]) -> float:
	var s := 0.0
	for v in a:
		s += v
	return s / maxf(a.size(), 1)

func _pct(a: Array[float], p: float) -> float:
	var b := a.duplicate()
	b.sort()
	return b[clampi(int(b.size() * p), 0, b.size() - 1)]
