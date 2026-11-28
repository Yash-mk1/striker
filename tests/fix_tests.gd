extends Node
## Regression tests for the bugs found playing on the phone:
## stacking/selling abilities, shield OWNED label, map taps with a second finger,
## raised crosshair, bot paths around walls and bots getting unstuck.
## Run:  godot --headless --fixed-fps 60 --path . res://tests/fix_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	# Survive scene changes: move this test node under the root.
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	Settings.force_touch_ui = true
	await _buy_tests()
	await _map_tap_tests()
	await _crosshair_tests()
	await _path_tests()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(n: String) -> void:
	_section = n
	print("\n-- %s" % n)


func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func _wait(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _button(menu: BuyMenu, kind: String, id: String) -> Dictionary:
	for e in menu._buttons:
		if e.kind == kind and e.id == id:
			return e
	return {}


func _buy_tests() -> void:
	section("Buy menu: abilities stack and sell back")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var menu: BuyMenu = ms.buy_menu
	var st := m.human_stats
	st.credits = 3000
	menu.open()
	await _wait(2)
	var start: int = st.kit.charges.C
	var cap: int = st.kit.max_charges("C")
	menu._on_item("ability", "C")
	menu._on_item("ability", "C")
	check(st.kit.charges.C == mini(start + 2, cap), "tapping Smokescreen twice buys two charges (%d -> %d / %d)" % [start, st.kit.charges.C, cap])
	var credits_now := st.credits
	var sell: Button = _button(menu, "ability", "C").get("sell")
	check(sell != null and not sell.disabled, "SELL is available for charges bought this round")
	menu._on_sell_ability("C")
	check(st.kit.charges.C == mini(start + 2, cap) - 1 and st.credits == credits_now + st.kit.price("C"),
		"SELL refunds one charge (%d credits back)" % st.kit.price("C"))
	menu._on_sell_ability("C")
	menu._on_sell_ability("C")
	check(st.kit.charges.C == start, "you can't sell charges you didn't buy this round")
	menu.refresh()
	check(sell.disabled, "SELL greys out when nothing is left to sell")
	menu._on_item("ability", "Q")
	menu._on_item("ability", "Q")
	check(st.kit.charges.Q == st.kit.max_charges("Q"), "Highglide fills to %d charges" % st.kit.max_charges("Q"))

	section("Buy menu: shields")
	st.credits = 3000
	menu._on_item("armor", "heavy")
	menu.refresh()
	var light: Button = _button(menu, "armor", "light").button
	var heavy: Button = _button(menu, "armor", "heavy").button
	check("OWNED" in heavy.text, "Heavy Shield shows OWNED")
	check(not ("OWNED" in light.text), "Light Shield does NOT show OWNED when you have heavy")
	check(light.disabled, "Light Shield can't be bought over a heavy one")
	menu._on_item("armor", "heavy")
	check(st.armor == 0, "tapping Heavy again sells it back")
	st.armor = 25          # a light shield kept from last round
	st.buy_refunds.clear()
	menu._on_item("armor", "heavy")
	menu._on_item("armor", "heavy")
	check(st.armor == 25, "selling a heavy gives back the light shield you already had")
	menu.visible = false


func _map_tap_tests() -> void:
	section("Tactical map taps (Smokes / Artillery Strike)")
	var ms = get_tree().current_scene
	var tm: TacticalMap = ms.tactical
	var got := []
	tm.open(2, func(pts): got.append_array(pts), "Smokes")
	await _wait(2)
	var r := tm._map_rect()
	# A tap from a SECOND finger (index 1) while the first rests on the joystick.
	var t := InputEventScreenTouch.new()
	t.index = 1
	t.pressed = true
	t.position = r.get_center()
	get_viewport().push_input(t, true)   # already in viewport coordinates
	await _wait(2)
	check(tm._points.size() == 1, "a second-finger tap places a spot")
	var t2 := InputEventScreenTouch.new()
	t2.index = 0
	t2.pressed = true
	t2.position = r.position + r.size * 0.25
	get_viewport().push_input(t2, true)   # already in viewport coordinates
	await _wait(2)
	check(tm._points.size() == 2, "a second spot can be placed")
	var c := InputEventScreenTouch.new()
	c.index = 0
	c.pressed = true
	c.position = tm._confirm.get_global_rect().get_center()
	get_viewport().push_input(c, true)   # already in viewport coordinates
	await _wait(2)
	check(got.size() == 2 and not tm.visible, "CONFIRM sends both spots and closes the map")
	tm.open(1, func(_p): got.append("x"), "Artillery Strike")
	await _wait(2)
	tm.tap(tm._confirm.get_global_rect().get_center())
	check(tm.visible, "CONFIRM with no spot keeps the map open")
	tm.tap(tm._cancel.get_global_rect().get_center())
	check(not tm.visible, "CANCEL closes it")


func _crosshair_tests() -> void:
	section("Raised crosshair")
	var ms = get_tree().current_scene
	var p: Player = ms.manager.human
	await _wait(20)
	var sz := get_viewport().get_visible_rect().size
	var pt := p.aim_screen_point()
	check(pt.y < sz.y * 0.5 - 10.0, "crosshair sits above the middle of the screen (%.0f px up)" % (sz.y * 0.5 - pt.y))
	check(absf(pt.x - sz.x * 0.5) < 2.0, "and stays centred left-right")
	# It must still be exactly where bullets go.
	var dir := p.aim_direction()
	var ray := p.camera.project_ray_normal(pt)
	check(ray.angle_to(dir) < deg_to_rad(0.2), "the raised crosshair is exactly on the bullet path")
	PlayerInput.ads_active = true
	p.weapons.ads = true
	await _wait(30)
	check(absf(p.aim_screen_point().y - pt.y) < 2.0, "aiming down sights keeps the aim point where the crosshair was (%.1f px)" % absf(p.aim_screen_point().y - pt.y))
	check(p.camera.project_ray_normal(p.aim_screen_point()).angle_to(p.aim_direction()) < deg_to_rad(0.2), "and it's still exactly on the bullet path while zoomed")
	PlayerInput.ads_active = false


func _path_tests() -> void:
	section("Bot paths and getting unstuck")
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var map: FoundryMap = m.map
	map.set_barriers(false)   # buy-phase spawn barriers would block paths out of spawn
	await _wait(2)
	var bad := 0
	var total := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 200:
		var a := Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
		var b := Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
		if not map.open_floor(a) or not map.open_floor(b):
			continue
		total += 1
		var path := map.path_to(a, b)
		if path.is_empty() or not map.clear_walk(a, path[0]):
			bad += 1
			if bad < 6:
				print("    start blocked: ", a, " -> ", path[0] if not path.is_empty() else "none")
			continue
		for k in range(1, path.size()):
			if not map.clear_walk(path[k - 1], path[k]):
				bad += 1
				if bad < 6:
					print("    segment blocked: ", path[k - 1], " -> ", path[k], " (", k, "/", path.size() - 1, ")")
				break
	check(total > 50 and bad == 0, "every path segment is walkable, no walls in the way (%d paths, %d bad)" % [total, bad])
	var inside := Vector3.INF
	for i in 400:
		var q := Vector3(rng.randf_range(-40, 40), 0, rng.randf_range(-40, 40))
		if FoundryMap.is_walkable_point(q.x, q.z) and not map.open_floor(q):
			inside = q
			break
	if inside != Vector3.INF:
		var pth := map.path_to(Vector3(0, 0, 30), inside)
		check(pth.size() > 0 and map.open_floor(pth[pth.size() - 1]), "a goal inside cover is moved to open floor")

	# A bot ordered to walk straight into a wall recovers instead of pushing forever.
	var bot: BotCombatant = null
	for b in m.team_bodies(0) + m.team_bodies(1):
		if b is BotCombatant:
			bot = b
			break
	m.set_physics_process(false)    # freeze team AI orders for this test
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(8, 3, 0.5)
	cs.shape = bs
	wall.add_child(cs)
	ms.add_child(wall)
	wall.global_position = bot.global_position + Vector3(0, 1.5, 2.0)
	var goal := bot.global_position + Vector3(0, 0, 6.0)
	bot.order = {"type": "move", "pos": goal}
	bot._path = PackedVector3Array([goal])
	bot._path_i = 0
	bot._path_goal = goal
	bot.manager.phase = MatchManager.Phase.COMBAT
	var start := bot.global_position
	await _wait(60 * 6)
	var gave_up: bool = Vector2(bot.order.pos.x - goal.x, bot.order.pos.z - goal.z).length() > 0.5
	var slid: bool = bot.global_position.distance_to(start) > 1.5
	check(gave_up or slid or bot.global_position.distance_to(goal) < 1.5,
		"a bot blocked by a wall slides around it or gives up (moved %.1f m)" % bot.global_position.distance_to(start))
	wall.queue_free()
