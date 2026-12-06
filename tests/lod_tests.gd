extends Node
## Animation LOD: far bodies step their skeleton on a slower cadence but stay correct; near bodies update every frame.
var _passed := 0
var _failed := 0

func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  %s" % what)

func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	var m: MatchManager = scene.manager
	scene.buy_menu.visible = false
	m.time_left = 9999.0     # stay in buy phase so nothing dies
	print("-- interval table")
	check(BotCombatant.lod_interval_for(5.0, true) == 1, "close and visible: every frame")
	check(BotCombatant.lod_interval_for(30.0, true) == 2, "mid range: every 2nd tick")
	check(BotCombatant.lod_interval_for(60.0, true) == 3, "far: every 3rd tick")
	check(BotCombatant.lod_interval_for(5.0, false) > 3, "off-screen: slow")
	check(BotCombatant.lod_interval_for(120.0, true) > 3, "very far: slow")

	print("-- live bodies")
	var bots: Array = []
	for s in m.stats:
		if s.is_bot:
			bots.append(m.bodies[s.id])
	var near: BotCombatant = bots[0]
	var far: BotCombatant = bots[1]
	var cam := get_viewport().get_camera_3d()
	check(cam != null, "a camera exists")
	# Put one bot right in front of the camera and one far away in view, and make both run.
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	near.global_position = cam.global_position + fwd * 8.0
	near.global_position.y = 0.05
	far.global_position = cam.global_position + fwd * 55.0
	far.global_position.y = 0.05
	for b in [near, far]:
		b.set("_prev_pos", b.global_position)
	await get_tree().process_frame
	for b in [near, far]:
		(b._anim as AnimationPlayer).play("run")
	for i in 30:
		await get_tree().process_frame
	check(near._lod_interval == 1, "near body: automatic every-frame update (interval %d)" % near._lod_interval)
	check(far._lod_interval >= 2, "far body: stepped update (interval %d)" % far._lod_interval)
	check(far._anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL, "far animation is stepped manually")
	check(near._anim.callback_mode_process == AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE, "near animation is automatic")

	# Count how often the far body's pose really changes over 60 physics frames.
	var sk: Skeleton3D = far._lod_skel
	var bone := sk.find_bone("Head")
	var nsk: Skeleton3D = near._lod_skel
	var nbone := nsk.find_bone("Head")
	var last := sk.get_bone_global_pose(bone).origin
	var nlast := nsk.get_bone_global_pose(nbone).origin
	var changes := 0
	var nchanges := 0
	for i in 60:
		await get_tree().physics_frame
		var now := sk.get_bone_global_pose(bone).origin
		if now.distance_to(last) > 0.000001:
			changes += 1
		last = now
		var nnow := nsk.get_bone_global_pose(nbone).origin
		if nnow.distance_to(nlast) > 0.000001:
			nchanges += 1
		nlast = nnow
	print("  near body pose changed %d times, far body %d times in 60 ticks (far interval %d)" % [nchanges, changes, far._lod_interval])
	check(nchanges >= 50, "near pose changes nearly every tick (%d)" % nchanges)
	check(changes <= 60 / far._lod_interval + 2, "far pose updates at the reduced rate")
	check(changes >= 60 / far._lod_interval - 3, "far pose still keeps animating (not frozen)")

	# Hands stay on the gun even when stepped. Measured on the drawn pose (skeleton_updated fires after
	# the hold IK runs); outside that signal the skeleton reports the animation pose without the IK.
	var gun: Node3D = far._gun
	var grip := gun.find_child("GripR", true, false) as Node3D
	if grip:
		var hand_bone := sk.find_bone("hand_r")
		var hand_d := [-1.0]
		var on_drawn := func() -> void:
			var gp := (sk.global_transform.affine_inverse() * grip.global_transform).origin
			hand_d[0] = sk.get_bone_global_pose(hand_bone).origin.distance_to(gp)
		sk.skeleton_updated.connect(on_drawn)
		for i in 12:
			await get_tree().process_frame
		sk.skeleton_updated.disconnect(on_drawn)
		check(hand_d[0] >= 0.0 and hand_d[0] < 0.12, "far body: right hand is on the grip (%.3f m)" % hand_d[0])

	# Walk the near body away: it should switch to a slower cadence by itself, and back again.
	near.global_position = cam.global_position + fwd * 70.0
	near.global_position.y = 0.05
	for i in 30:
		await get_tree().process_frame
	check(near._lod_interval >= 2, "moved far away: switches to stepped updates")
	near.global_position = cam.global_position + fwd * 6.0
	near.global_position.y = 0.05
	for i in 30:
		await get_tree().process_frame
	check(near._lod_interval == 1, "came back close: every-frame updates again")
	# Behind the camera = out of view.
	near.global_position = cam.global_position - fwd * 10.0 + Vector3(0, -cam.global_position.y + 0.05, 0)
	for i in 30:
		await get_tree().process_frame
	check(near._lod_interval == 1, "close but behind (within 18 m): still full rate")
	near.global_position = cam.global_position - fwd * 30.0 + Vector3(0, -cam.global_position.y + 0.05, 0)
	for i in 30:
		await get_tree().process_frame
	check(near._lod_interval >= 8, "behind the camera and beyond close range: slow")

	# Dead body settles and stops updating.
	near.health.take_hit({"amount": 999, "zone": "body", "attacker": "T", "weapon": "T"})
	near.global_position = cam.global_position + fwd * 5.0
	for i in 20:
		await get_tree().process_frame
	check(not near.health.alive, "bot died")
	check(near._lod_interval == 1, "dying body plays its death animation at full rate")
	for i in 220:
		await get_tree().process_frame
	check(near._lod_interval >= 8, "a body lying still stops costing frame time")
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
