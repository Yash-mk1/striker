extends Node
## Haven-style layout: no sightline from mid into a site or from one site to the other, covered passages,
## tap-again knife switch, and the tappable minimap viewer.
## Run:  godot --headless --fixed-fps 60 --audio-driver Dummy --path . res://tests/layout_tests.tscn
var _passed := 0
var _failed := 0


func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  %s" % what)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	await _wait(40)
	var m: MatchManager = scene.manager
	scene.buy_menu.visible = false
	m.time_left = 9999.0
	await _sightlines(m)
	await _knife_switch(m)
	await _map_view(scene, m)
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _clear(m: MatchManager, a: Vector3, b: Vector3) -> bool:
	var space := m.map.get_world_3d().direct_space_state
	for h in [0.5, 1.0, 1.6]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, h, a.z), Vector3(b.x, h, b.z), Ballistics.MASK_WORLD)
		if space.intersect_ray(q).is_empty():
			return true
	return false


func _sightlines(m: MatchManager) -> void:
	print("-- sightlines")
	m.map.set_barriers(false)   # buy-phase barriers are not walls
	await _wait(2)
	# Count open lines of sight from sample points in mid/courtyard to sample points on each site.
	var mid_pts: Array[Vector3] = []
	for x in [-9.0, -5.0, 0.0, 5.0, 9.0]:
		for z in [-9.0, -4.0, 2.0, 8.0]:
			mid_pts.append(Vector3(x, 0, z))
	for z in [-28.0, -22.0, -14.0]:
		mid_pts.append(Vector3(0, 0, z))
	for z in [14.0, 24.0, 34.0]:
		mid_pts.append(Vector3(0, 0, z))
	var site_a: Array[Vector3] = []
	var site_b: Array[Vector3] = []
	for x in [-40.0, -36.0, -32.0, -28.0, -24.0]:
		for z in [-26.0, -20.0, -14.0, -8.0, -23.0, -17.0]:
			site_a.append(Vector3(x, 0, z))
			site_b.append(Vector3(-x, 0, z))
	var seen_a := 0
	var seen_b := 0
	var cross := 0
	for p in mid_pts:
		for s in site_a:
			if _clear(m, p, s):
				seen_a += 1
				print("    open A line %s -> %s" % [p, s])
		for s in site_b:
			if _clear(m, p, s):
				seen_b += 1
				print("    open B line %s -> %s" % [p, s])
	for a in site_a:
		for b in site_b:
			if _clear(m, a, b):
				cross += 1
	check(seen_a == 0, "nobody in mid / the courtyard can see onto A site (%d open lines)" % seen_a)
	check(seen_b == 0, "nobody in mid / the courtyard can see onto B site (%d open lines)" % seen_b)
	check(cross == 0, "A site and B site cannot see each other (%d open lines)" % cross)
	var roofed := FoundryMap.ROOFED.size()
	check(roofed >= 10 and FoundryMap.ROOFED.has("a_link2") and FoundryMap.ROOFED.has("b_link"), "links, heaven paths, chokes, spawns and lobbies are covered rooms (%d)" % roofed)
	# Bots still find a route from each spawn to each site and into the courtyard.
	for to in ["a_plant", "b_plant", "courtyard"]:
		var ok := true
		for from in ["atk_spawn", "def_spawn"]:
			var path := m.map.path_to(m.map.wp(from), m.map.wp(to))
			ok = ok and path.size() >= 2
		check(ok, "a route exists from both spawns to %s" % to)
	# Every waypoint edge is walkable in a straight line (no wall between linked waypoints).
	var bad := []
	for e in FoundryMap.EDGES:
		if not m.map.clear_walk(m.map.wp(e[0]), m.map.wp(e[1])):
			bad.append("%s-%s" % [e[0], e[1]])
	check(bad.is_empty(), "all waypoint edges are clear of walls %s" % str(bad))


func _knife_switch(m: MatchManager) -> void:
	print("-- tap again for knife")
	var wc: WeaponController = m.human.weapons
	wc.give("wasp")
	wc.equip(0, true)
	PlayerInput.switch_slot = 0
	await _wait(3)
	check(wc.current == 2, "tapping the held primary switches to the knife")
	PlayerInput.switch_slot = 2
	await _wait(3)
	check(wc.current == 0, "tapping the knife again returns to the primary")
	wc.equip(1, true)
	PlayerInput.switch_slot = 1
	await _wait(3)
	check(wc.current == 2, "tapping the held sidearm switches to the knife")
	PlayerInput.switch_slot = 0
	await _wait(3)
	check(wc.current == 0, "tapping the primary from the knife equips the primary")


func _map_view(scene, m: MatchManager) -> void:
	print("-- minimap viewer")
	var mv: MapViewer = scene.map_view
	check(mv != null and not mv.visible, "map viewer exists and starts closed")
	var r: Rect2 = scene.match_hud.minimap_rect()
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.pressed = true
	t.position = r.get_center()
	get_viewport().push_input(t, true)
	await _wait(2)
	check(mv.visible, "tapping the minimap opens the big map")
	await _wait(3)
	var cr: Rect2 = mv._close_rect
	check(cr.size.x > 10.0, "the X button is drawn")
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.pressed = true
	t2.position = cr.get_center()
	get_viewport().push_input(t2, true)
	await _wait(2)
	check(not mv.visible, "tapping X closes it")
	# Not while another menu owns the screen.
	scene.pause.visible = true
	get_viewport().push_input(t, true)
	await _wait(2)
	check(not mv.visible, "the minimap does not open under the pause menu")
	scene.pause.visible = false
