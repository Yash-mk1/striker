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
	await _cover_perches(m, MapLayouts.FOUNDRY)
	scene.queue_free()
	await _wait(5)
	await _monsoon()
	FoundryMap.use("foundry")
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


# ------------------------------------------------------------------ the second map

## High cover blocks take a teleport: aiming Foresight / Zap Rift at the top of one lands you on it.
func _probes(m: MatchManager, L: Dictionary) -> void:
	var before := get_tree().get_nodes_in_group(FoundryProps.PROBE_GROUP).size()
	check(before == (L.roofed.size() if Settings.quality >= 2 else 0), "%s: interior reflection probes only on High (%d)" % [L.id, before])
	var keep := Settings.quality
	Settings.quality = 2
	for p in get_tree().get_nodes_in_group(FoundryProps.PROBE_GROUP):
		p.free()
	FoundryProps.interior_probes(m.map)
	var probes := get_tree().get_nodes_in_group(FoundryProps.PROBE_GROUP)
	var ok: bool = probes.size() == L.roofed.size()
	for p in probes:
		var rp := p as ReflectionProbe
		ok = ok and rp.update_mode == ReflectionProbe.UPDATE_ONCE and rp.interior and rp.box_projection
	check(ok, "High: one probe per covered room (%d), rendered once, box-projected, own indoor ambient" % probes.size())
	for p in probes:
		p.free()
	Settings.quality = keep


func _kitbash_and_bake(m: MatchManager, L: Dictionary) -> void:
	print("-- Kitbash + baked lighting (%s)" % L.id)
	var kb := m.map.find_child("Kitbash", true, false)
	check(kb != null, "the kitbash pass ran")
	var st: Dictionary = m.map.dressing_stats
	check(int(st.get("kitbash_quads", 0)) > 500, "walls got plinths, trims, conduits, ivy and clutter (%d quads)" % int(st.get("kitbash_quads", 0)))
	var vol := MapLook.volume_for(str(L.id))
	check(vol != null, "baked light volume for %s loads as a 3D texture" % L.id)
	if Settings.quality >= 1:
		check(int(st.get("baked_light_meshes", 0)) > 10, "map surfaces use the baked lighting (%d meshes)" % int(st.get("baked_light_meshes", 0)))
	if Settings.quality >= 1:
		var kit := {"tris": 0, "lite": 0, "swap": true, "shadow_only": true}
		for q in m.map.find_children("*kit*_*", "MeshInstance3D", true, false):
			var nm := str((q as Node).name)
			var n: int = (q as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3
			var mq := q as MeshInstance3D
			if nm.contains("kitn"):
				kit.tris += n
				kit.swap = kit.swap and mq.visibility_range_end > 10.0 and mq.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.contains("kitl"):
				kit.lite += n
				kit.swap = kit.swap and mq.visibility_range_begin > 10.0 and mq.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif nm.contains("kito"):
				kit.shadow_only = kit.shadow_only and (q as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		check(kit.tris > 50000 and kit.tris < 420000, "modelled windows, doors, roofs and props, within budget (%d triangles)" % kit.tris)
		check(kit.swap and kit.lite > 10000 and kit.lite < kit.tris * 0.33, "far away a light version takes over (%d triangles for the whole map)" % kit.lite)
		check(kit.shadow_only, "the roof shadow slabs are never drawn on screen")
	# Everything at eye level that is not a real wall must stay flat against one (no collision there).
	for piece in ["door:0", "window:1.30:1.95:arch:0:0:near", "lantern", "barrel", "pot:0"]:
		var out := 0.0
		for sf in FoundryKit.piece(piece):
			var bx: AABB = (sf[1] as Mesh).get_aabb()
			out = maxf(out, bx.end.z)
		check(out < 0.6, "%s sticks out %.2f m at most" % [piece, out])
	# A covered room sees less sky than the open site.
	var img := Image.new()
	img.load_png_from_buffer(FileAccess.get_file_as_bytes("res://assets/textures/light/%s_light.png" % L.id))
	check(img.get_width() == 400 * 20 and img.get_height() == 400, "20 layers of 400 x 400 (0.25 m)")
	var b: Rect2 = L.bounds
	var px := func(x: float, z: float) -> float:     # layer 2 (1.0-1.5 m up)
		return img.get_pixel(800 + int((x - b.position.x) / b.size.x * 400), int((z - b.position.y) / b.size.y * 400)).a
	var site: Array = L.areas.site_a
	var room: Array = L.areas[L.roofed[0]]
	var open_v: float = px.call((site[0] + site[1]) * 0.5, (site[2] + site[3]) * 0.5)
	var room_v: float = px.call((room[0] + room[1]) * 0.5, (room[2] + room[3]) * 0.5)
	check(open_v > room_v + 0.2, "sky openness: site A %.2f, covered %s %.2f" % [open_v, L.roofed[0], room_v])
	# Cover props: every box became something, and nothing solid pokes out past its collision box.
	var plain_boxes := 0
	for c in L.cover:
		if not FoundryMap.is_statue_cover(c) and FoundryCover.kind(c) == "":
			plain_boxes += 1
	check(plain_boxes <= 1, "cover boxes are crates, stone, stalls or containers (%d left plain)" % plain_boxes)
	var worst := 0.0
	for c in L.cover:
		if FoundryMap.is_statue_cover(c) or FoundryCover.kind(c) == "":
			continue
		var parts := {}
		FoundryCover.build(parts, c, 1)
		var half := Vector2(c[2], c[4]) * 0.5
		for k in parts:
			var ab: AABB = (parts[k].st as SurfaceTool).commit().get_aabb()
			worst = maxf(worst, maxf(maxf(float(c[0]) - half.x - ab.position.x, ab.end.x - float(c[0]) - half.x),
				maxf(float(c[1]) - half.y - ab.position.z, ab.end.z - float(c[1]) - half.y)))
	check(worst <= 0.12, "cover props stay on their collision box (%.0f cm at most)" % (worst * 100.0))
	if bool(L.get("puddles", false)):
		check(m.map.find_child("*kbpud*", true, false) != null or Settings.quality < 1, "rain puddles on the open streets")
		var plan := FoundryKitbash.floor_plan()
		var at := func(x: float, z: float) -> float:
			return plan.get_pixel(int((x - b.position.x) * 2), int((z - b.position.y) * 2)).r
		check(at.call((site[0] + site[1]) * 0.5, (site[2] + site[3]) * 0.5) > 0.9 and at.call(b.position.x + 0.5, b.position.y + 0.5) < 0.1,
			"puddle reflections know the streets from the walls")


func _cover_perches(m: MatchManager, L: Dictionary) -> void:
	await _kitbash_and_bake(m, L)
	await _probes(m, L)
	print("-- High blocks Vatic and Deon can teleport onto (%s)" % L.id)
	var high := []
	for c in L.cover:
		if Perch.cover_is_perch(Vector3(c[2], c[3], c[4])) and not FoundryMap.is_statue_cover(c):
			high.append(c)
	check(high.size() >= 4, "%d high blocks on %s are teleport ledges" % [high.size(), L.id])
	check(Perch.tops(get_tree()).size() == L.perches.size() + high.size(), "they are listed with the ledges (%d)" % Perch.tops(get_tree()).size())
	var landed := 0
	var missed := []
	var targets := high.duplicate()
	for pr in L.perches:
		targets.append([pr[0], pr[1], 2.6, 2.8, 2.6])     # the 2.8 m ledges: aim at the upper side
	for c in targets:
		var top := Vector3(c[0], float(c[3]), c[1])
		# Stand 6 m away on open floor and aim at the middle of the top.
		var from := Vector3.INF
		for k in 8:
			var a := TAU * k / 8.0
			var p := top + Vector3(cos(a) * 6.0, 0, sin(a) * 6.0)
			p.y = 0.0
			if m.map.open_floor(p):
				from = p + Vector3(0, 1.62, 0)
				break
		if from == Vector3.INF:
			missed.append(str(c))
			continue
		var spot := m.world.aim_spot(from, (top - from).normalized(), 12.0)
		# On top of it (or of a ledge right in front of it, which is just as good).
		if spot != Vector3.INF and (absf(spot.y - top.y) < 0.2 or spot.y > 1.4):
			landed += 1
		else:
			missed.append("%s -> %s" % [str(c), str(spot)])
	check(landed == targets.size(), "aiming at each block and ledge from the floor lands on top (%d / %d) %s" % [landed, targets.size(), str(missed)])


func _monsoon() -> void:
	print("-- Monsoon (second map)")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "map": "monsoon"}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	await _wait(40)
	var m: MatchManager = scene.manager
	scene.buy_menu.visible = false
	m.time_left = 9999.0
	check(m.map_id == "monsoon" and FoundryMap.MAP_ID == "monsoon" and FoundryMap.AREAS.has("market"), "the match is played on Monsoon")
	check(MapLayouts.resolve("random") in MapLayouts.IDS and MapLayouts.resolve("monsoon") == "monsoon", "a random map is one of the real maps")
	await _cover_perches(m, MapLayouts.MONSOON)
	var L := MapLayouts.MONSOON
	m.map.set_barriers(false)   # buy-phase barriers are not walls
	await _wait(2)
	# Every table refers to things that exist.
	var bad := []
	for w in L.waypoints:
		var p: Array = L.waypoints[w]
		if not m.map.open_floor(Vector3(p[0], 0, p[1])):
			bad.append(w)
	check(bad.is_empty(), "every bot waypoint is on open floor %s" % str(bad))
	bad.clear()
	for e in L.edges:
		if not (L.waypoints.has(e[0]) and L.waypoints.has(e[1])) or not m.map.clear_walk(m.map.wp(e[0]), m.map.wp(e[1])):
			bad.append("%s-%s" % [e[0], e[1]])
	check(bad.is_empty(), "all waypoint edges are clear of walls, cover and ledges %s" % str(bad))
	var names: Array = []
	for d in [L.staging, L.site_waypoint, L.plant_waypoint, L.lurk]:
		names.append_array(d.values())
	names.append_array(L.recon)
	for side in [L.defense_holds, L.post_plant_holds]:
		for k in side:
			for h in side[k]:
				names.append(h[0])
	bad.clear()
	for n in names:
		if not L.waypoints.has(n):
			bad.append(n)
	check(bad.is_empty(), "every hold / staging / lurk spot is a waypoint %s" % str(bad))
	check(L.entrances.size() == L.entrance_names.size(), "every doorway has a name")
	var all_ok := true
	for k in L.callouts:
		all_ok = all_ok and L.areas.has(k)
	for k in L.area_order:
		all_ok = all_ok and L.areas.has(k)
	check(all_ok and L.area_order.size() == L.areas.size(), "callouts and the area lookup cover exactly the map's areas")
	for site in ["A", "B"]:
		var z: Array = L.plant_zones[site]
		var c := Vector3((z[0] + z[1]) * 0.5, 0, (z[2] + z[3]) * 0.5)
		check(FoundryMap.area_at(c) == ("site_a" if site == "A" else "site_b") and FoundryMap.plant_site_at(c) == site,
			"plant zone %s sits on site %s" % [site, site])
	# Routes for bots from both spawns to both plant spots and the market.
	for to in ["a_plant", "b_plant", "market"]:
		var ok := true
		for from in ["atk_spawn", "def_spawn"]:
			ok = ok and m.map.path_to(m.map.wp(from), m.map.wp(to)).size() >= 2
		check(ok, "a route exists from both spawns to %s" % to)
	# Sightlines (barriers are down).
	var mid_pts: Array[Vector3] = []
	for x in [-10.0, -5.0, 0.0, 5.0, 10.0]:
		for z in [-4.0, 1.0, 8.0, 13.0]:
			if m.map.open_floor(Vector3(x, 0, z)):
				mid_pts.append(Vector3(x, 0, z))
	for z in [-30.0, -20.0, -10.0]:
		mid_pts.append(Vector3(0, 0, z))
	for z in [18.0, 26.0]:
		mid_pts.append(Vector3(8, 0, z))
	var site_pts := {"A": [], "B": []}
	for site in ["A", "B"]:
		var r: Array = L.areas["site_a" if site == "A" else "site_b"]
		for i in 5:
			for j in 4:
				var p := Vector3(lerpf(r[0] + 1.5, r[1] - 1.5, i / 4.0), 0, lerpf(r[2] + 1.5, r[3] - 1.5, j / 3.0))
				if m.map.open_floor(p):
					site_pts[site].append(p)
	var seen := {"A": 0, "B": 0}
	for p in mid_pts:
		for site in ["A", "B"]:
			for q in site_pts[site]:
				if _clear(m, p, q):
					seen[site] += 1
					print("    open %s line %s -> %s" % [site, p, q])
	check(seen.A == 0, "nobody in the market, the lane or the canal can see onto A site (%d open lines)" % seen.A)
	check(seen.B == 0, "nobody in the market, the lane or the canal can see onto B site (%d open lines)" % seen.B)
	var cross := 0
	for a in site_pts.A:
		for b in site_pts.B:
			if _clear(m, a, b):
				cross += 1
	check(cross == 0, "A site and B site cannot see each other (%d open lines)" % cross)
	var spawn_lines := 0
	for a in L.spawns.attack:
		for d in L.spawns.defend:
			if _clear(m, Vector3(a[0], 0, a[1]), Vector3(d[0], 0, d[1])):
				spawn_lines += 1
	check(spawn_lines == 0, "the two spawns cannot see each other (%d open lines)" % spawn_lines)
	# Buy-phase barriers keep each team on its side: flood-fill the walkable grid with barriers as walls.
	var reach := func(start: Vector2, side: String) -> Dictionary:
		var blocked: Array = L.barriers[side]
		var seen_c := {}
		var todo := [Vector2i(roundi(start.x), roundi(start.y))]
		while not todo.is_empty():
			var c: Vector2i = todo.pop_back()
			if seen_c.has(c):
				continue
			var x := float(c.x)
			var z := float(c.y)
			if not FoundryMap.is_walkable_point(x, z):
				continue
			var in_barrier := false
			for b in blocked:
				if absf(x - float(b[0])) <= float(b[2]) * 0.5 + 0.5 and absf(z - float(b[1])) <= float(b[3]) * 0.5 + 0.5:
					in_barrier = true
			if in_barrier:
				continue
			seen_c[c] = true
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				todo.append(c + d)
		return seen_c
	var atk: Dictionary = reach.call(Vector2(0, 42), "attack")
	check(not atk.has(Vector2i(0, 30)) and atk.size() < 300, "attackers are held in their spawn during the buy phase (%d cells)" % atk.size())
	var dfd: Dictionary = reach.call(Vector2(0, -42), "defend")
	check(dfd.has(Vector2i(-34, -24)) and dfd.has(Vector2i(33, -22)), "defenders can set up on both sites in the buy phase")
	check(not dfd.has(Vector2i(0, 4)) and not dfd.has(Vector2i(-42, 10)) and not dfd.has(Vector2i(38, 16)),
		"but cannot reach the market, A long or B main")
	# Total Lock and the smoke doorways use this map's doorways.
	check(FoundryMap.snap_to_entrance(Vector3(-41, 0, -13.5)).snapped, "a smoke at A long's door snaps flush into it")
	for k in ["A", "B", "Mid"]:
		check(AbilityWorld.lock_area_for(L.lock_centres[k]) == k, "Total Lock picks %s from a tap there" % k)
	# Look: floors and walls have their own textures, and the map has its baked floor shading.
	check(FoundryDressing.FLOOR["a_long"] == "asphalt_02" and FoundryDressing.WALL["site_a"] == "red_brick_03",
		"Monsoon is dressed in brick and asphalt, not Foundry's stucco")
	check(ResourceLoader.exists(L.floor_ao), "Monsoon has its baked floor shading")
	check(Footsteps.sound_for(Vector3(-17, 0, 3)) == "step_wood", "the tea house's wooden floor sounds like wood")
	var ms: Dictionary = m.map.dressing_stats
	check(int(ms.get("meshes", 0)) > 30, "the map is dressed (%d meshes)" % int(ms.get("meshes", 0)))
	scene.queue_free()
	await _wait(5)
