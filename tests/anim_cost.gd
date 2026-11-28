extends Node
## Measures how much of a frame the character animation / IK / label work costs.
func _measure(label: String, frames := 300) -> float:
	var s := 0.0
	var phys := 0.0
	for i in frames:
		await get_tree().process_frame
		s += Performance.get_monitor(Performance.TIME_PROCESS)
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	print("  %-34s process %.3f ms  physics %.3f ms" % [label, s / frames * 1000.0, phys / frames * 1000.0])
	return s / frames

func _all(root: Node, cls: String) -> Array:
	return root.find_children("*", cls, true, false)

func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	scene.buy_menu.visible = false
	scene.manager.time_left = 9999.0     # stay in the buy phase: bots idle, steady state
	for i in 200:
		await get_tree().process_frame
	print("COST (headless, desktop CPU) - buy phase, 9 idle characters")
	var aps := _all(scene, "AnimationPlayer")
	var mods := _all(scene, "SkeletonModifier3D")
	var skels := _all(scene, "Skeleton3D")
	var labels := _all(scene, "Label3D")
	var bones := 0
	for sk in skels:
		bones += (sk as Skeleton3D).get_bone_count()
	print("  animation players %d, modifiers %d, skeletons %d, bones total %d, Label3D %d" % [aps.size(), mods.size(), skels.size(), bones, labels.size()])
	await _measure("baseline A")
	for m in mods:
		(m as SkeletonModifier3D).active = false
	await _measure("IK modifiers off")
	for m in mods:
		(m as SkeletonModifier3D).active = true
	await _measure("baseline B")
	for a in aps:
		(a as AnimationPlayer).active = false
	await _measure("animation players off")
	for a in aps:
		(a as AnimationPlayer).active = true
	await _measure("baseline C")
	for sk in skels:
		(sk as Skeleton3D).visible = false
	await _measure("skeleton meshes hidden")
	for sk in skels:
		(sk as Skeleton3D).visible = true
	await _measure("baseline D")
	for l in labels:
		(l as Label3D).visible = false
	await _measure("Label3D hidden")
	get_tree().quit()
