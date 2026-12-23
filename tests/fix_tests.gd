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
	await _dead_controls_tests()
	await _map_tap_tests()
	await _crosshair_tests()
	await _smoke_map_tests()
	await _path_tests()
	await _round_and_results_tests()
	await _icon_and_story_tests()
	await _round_two_tests()
	await _round_three_tests()
	await _phone_input_tests()
	await _drop_seeker_run_tests()
	await _pre_round_hold_tests()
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

	section("Buy menu: layout")
	await _wait(3)
	var vp := get_viewport().get_visible_rect()
	var close: Button = menu.find_child("CloseShop", true, false)
	check(close != null and vp.encloses(close.get_global_rect()), "the CLOSE button is on screen (%s)" % str(close.get_global_rect() if close else ""))
	check(vp.grow(1.0).encloses(menu._panel.get_global_rect()), "the whole shop fits on screen")
	var table: Control = menu.find_child("GunTable", true, false)
	check(table != null and table.get_child_count() == BuyMenu.COLUMNS.size(), "guns sit in a table of %d columns with headings" % BuyMenu.COLUMNS.size())
	var listed := []
	for c in BuyMenu.COLUMNS:
		listed.append_array(c[1])
	var buyable := []
	for w in GameData.weapons.values():
		if str(w.get("slot", "")) in ["primary", "sidearm"]:
			buyable.append(str(w.id))
	buyable.sort()
	listed.sort()
	check(listed == buyable, "every buyable gun is in the table once")
	close.emit_signal("pressed")
	check(not menu.visible, "CLOSE shuts the shop")
	menu.open()
	menu.visible = false


func _shown(t: TouchControls, id: String) -> bool:
	for b in t.buttons:
		if b.id == id:
			return b.shown
	return false


func _dead_controls_tests() -> void:
	section("Dead: no buttons, no quick chat; a Shifa revive brings everything back")
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var t: TouchControls = ms.touch
	var p: Player = m.human
	var st := m.human_stats
	ms.buy_menu.visible = false
	st.armor = 50
	p.health.reset(50)
	await _wait(3)
	check(_shown(t, "fire") and _shown(t, "jump") and _shown(t, "comms") and not _shown(t, "spec_next"), "alive: FIRE, JUMP and COMMS are there")
	var charges: Dictionary = p.kit.charges.duplicate()
	p.kit.ult_points = 3
	p.health.take_hit({"amount": 999, "zone": "head", "attacker": "test", "weapon": "raptor"})
	await _wait(3)
	check(not st.alive and t.dead, "the player is dead")
	var left := []
	for b in t.buttons:
		if b.shown:
			left.append(b.id)
	left.sort()
	check(not _shown(t, "fire") and not _shown(t, "comms") and not _shown(t, "jump") and not _shown(t, "ab_C") and not _shown(t, "slot_0"),
		"dead: the game buttons are gone (left: %s)" % str(left))
	check(_shown(t, "menu") and _shown(t, "spec_next"), "only the menu, scoreboard and NEXT (watch a teammate) stay")
	PlayerInput.comms_open = true
	PlayerInput.comms_send = true
	await _wait(2)
	check(not PlayerInput.comms_open and not PlayerInput.comms_send, "quick chat can't be opened or sent while dead")
	# Shifa (or anyone) revives us.
	var mate: Node3D = null
	for s in m.stats:
		if s.team == st.team and s != st:
			mate = m.bodies[s.id]
			break
	m.revive_body(p, mate)
	await _wait(4)
	check(st.alive and p.health.alive and p.health.health == 100, "revived: alive with 100 health")
	check(p.health.armor == 50, "the shield comes back (%d)" % p.health.armor)
	check(p.weapons.state() != null and p.weapons.arms.visible and p.camera.current, "guns in hand, arms visible, own camera back")
	check(p.kit.charges == charges and p.kit.ult_points >= 3, "ability charges and ultimate points are kept (%s -> %s, ult %d)" % [str(charges), str(p.kit.charges), p.kit.ult_points])
	check(not t.dead and _shown(t, "fire") and _shown(t, "jump") and _shown(t, "comms") and _shown(t, "ab_C") and not _shown(t, "spec_next"),
		"every button is back (and NEXT is gone)")
	var hb_ok := true
	for hb in p._hitboxes:
		hb_ok = hb_ok and hb.collision_layer == Ballistics.MASK_HITBOX
	check(hb_ok, "and you can be shot again")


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


func _smoke_map_tests() -> void:
	section("Smoke screen: labelled map, true spot, solid smoke")
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var tm: TacticalMap = ms.tactical
	var p: Player = m.human
	check(tm.manager == m and tm.world == m.world, "the placement screen draws the real match map")
	var rect := Rect2(100, 20, 600, 600)
	var w_pos := Vector3(-22, 0, 13)
	for flip in [true, false]:
		var back := MapPaint.to_world(MapPaint.to_screen(w_pos, rect, flip), rect, flip)
		check(back.distance_to(w_pos) < 0.01, "a tap maps back to the same place (%s)" % ("attacking" if flip else "defending"))
	check(MapPaint.to_screen(w_pos, rect, true) != MapPaint.to_screen(w_pos, rect, false), "defenders see it turned round, like the zoomed map")
	check(FoundryMap.ENTRANCE_NAMES.size() == FoundryMap.ENTRANCES.size(), "every doorway has a name")
	var door: Array = FoundryMap.ENTRANCES[0]
	var ab: Dictionary = GameData.agent("major").abilities.E
	var keep := p.global_position
	p.global_position = Vector3(float(door[0]), 0.1, float(door[1]) + 15.0)
	tm.player = p
	tm.open(1, func(_x): pass, "Smokes", "", false, ab)
	var land: Dictionary = tm.landing(Vector3(float(door[0]) + 1.5, 0, float(door[1]) + 1.0))
	check(land.snapped and land.place == FoundryMap.ENTRANCE_NAMES[0], "near a doorway it shows the doorway it will fill (%s)" % land.place)
	var real: Dictionary = AbilityWorld.smoke_spot(Vector3(float(door[0]) + 1.5, 0, float(door[1]) + 1.0), p.global_position, ab.params, true)
	check((land.pos as Vector3).distance_to(real.pos) < 0.01, "the marker is exactly where the smoke will appear")
	var open_spot: Dictionary = tm.landing(Vector3(0, 0, 0))
	check(not open_spot.snapped and open_spot.place != "", "in the open it names the area (%s)" % open_spot.place)
	var far: Dictionary = AbilityWorld.smoke_spot(p.global_position + Vector3(0, 0, -500), p.global_position, ab.params, false)
	check(absf((far.pos as Vector3).distance_to(Vector3(p.global_position.x, 0, p.global_position.z)) - float(ab.params.range)) < 0.01,
		"out of range spots are pulled back to the ability's range")
	tm._points.clear()
	tm.tap(tm._to_screen(p.global_position + Vector3(0, 0, -10)))
	check(tm._points.size() == 1, "a tap inside your reach places the smoke")
	var keep_ability := tm._ability
	tm._ability = ab.duplicate(true)
	tm._ability.params.range = 12.0
	tm.tap(tm._to_screen(p.global_position + Vector3(0, 0, -20)))
	check(tm._points.size() == 1 and tm._points[0].distance_to(p.global_position) < 11.0, "a tap outside your reach is refused, nothing moves")
	tm._ability = {"type": "orbital", "params": {"radius": 7.0}}
	check(tm.reach() == INF, "abilities without a range keep the whole map")
	tm._ability = keep_ability
	tm.visible = false
	p.global_position = keep
	m.world.clear_all()
	m.world.spawn({"kind": "smoke", "pos": Vector3(0, 0, 0), "radius": 4.1, "duration": 3.0, "team": p.team})
	await _wait(60)
	check(m.world.smokes_of(p.team).size() == 1, "your team's smoke shows on the map")
	check(m.world.smokes_of(1 - p.team).is_empty(), "enemies don't see it on theirs")
	var cloud: AbilityWorld.SmokeCloud = null
	for e in m.world.effects.values():
		if e is AbilityWorld.SmokeCloud:
			cloud = e
	var mat := cloud._mesh.material_override as StandardMaterial3D
	check(mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_color.a == 1.0, "the smoke is completely solid")
	await _wait(100)
	check(mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and mat.albedo_color.a < 1.0, "it only turns see-through while fading out")
	m.world.clear_all()


func _round_and_results_tests() -> void:
	section("Round headings and the side switch")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "blaze",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(40)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var hud: MatchHud = ms.match_hud
	var swap := int(m.mode.swap_after)
	check(hud.round_heading().title == "ROUND 1" and not hud.round_heading().important, "round 1 is headed ROUND 1")
	m.round_no = swap
	check(str(hud.round_heading().note).begins_with("LAST ROUND BEFORE SWITCH"), "round %d says it's the last before the switch" % swap)
	m.round_no = swap - 1
	var st := m.human_stats
	st.credits = 8000
	st.primary = "raptor"
	st.armor = 50
	st.kit.charges.C = st.kit.max_charges("C")
	st.kit.ult_points = st.kit.ult_needed()
	st.kills = 7
	m.score = [2, 1]
	m.start_round()   # the last round before the switch: everything is kept
	check(st.primary == "raptor" and st.kit.ult_points == st.kit.ult_needed(), "before the switch you keep gear and ultimate points")
	m.loss_streak = [3, 0]
	m.start_round()   # first round of the new half
	check(str(hud.round_heading().note).begins_with("SIDES SWITCHED"), "the next round says sides switched")
	check(st.primary == "" and st.armor == 0 and st.credits == int(m.mode.economy.start), "guns, shields and credits reset")
	var fresh := true
	for slot in ["C", "Q", "E"]:
		var a: Dictionary = st.kit.ability(slot)
		if int(st.kit.charges[slot]) != int(a.get("start", 0)):
			fresh = false
	check(fresh and st.kit.ult_points == 0, "abilities and ultimate points reset")
	check(m.loss_streak == [0, 0], "the loss bonus resets")
	check(m.score == [2, 1] and st.kills == 7, "the score and your K/D carry on")

	section("Match over: a button out of the results screen")
	check(not ms.end_actions.visible, "no results button during the match")
	m.score = [int(m.mode.rounds_to_win) - 1, 0]
	m._end_round({"winner_side": m.side_of_team(0), "reason": "elimination"})
	m.time_left = 0.2
	var waited := 0
	while m.phase != MatchManager.Phase.MATCH_END and waited < 60 * 20:
		await _wait(10)
		waited += 10
	await _wait(10)
	check(m.phase == MatchManager.Phase.MATCH_END, "the match ended")
	if is_instance_valid(hud.ceremony):
		check(not ms.end_actions.visible, "the button waits for the MVP moment")
		hud.ceremony.queue_free()   # a tap skips it
		await _wait(10)
	await get_tree().process_frame
	await get_tree().process_frame
	check(ms.end_actions.visible, "the button appears on the results screen")
	check(not ms.touch.visible and not ms.buy_menu.visible and not ms.map_view.visible, "game controls and menus are gone")
	var btn := ms.end_actions.find_child("LeaveResults", true, false) as Button
	check(btn != null and btn.text == "BACK TO LOBBY", "it says BACK TO LOBBY")
	if btn:
		var at: Vector2 = get_tree().root.get_final_transform() * btn.get_global_rect().get_center()
		for down in [true, false]:
			var e := InputEventScreenTouch.new()
			e.index = 0
			e.position = at
			e.pressed = down
			Input.parse_input_event(e)
			await get_tree().process_frame
			await get_tree().process_frame
		for _i in 40:    # the loading screen holds for a moment first
			await _wait(15)
			if get_tree().current_scene != null and get_tree().current_scene.scene_file_path == "res://scenes/main.tscn":
				break
		var now := get_tree().current_scene
		check(now != null and now.scene_file_path == "res://scenes/main.tscn", "tapping it with a finger goes back (%s)" % (now.scene_file_path if now else "?"))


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


## Every ability has its own icon (no slot letters on screen) and every agent has an origin and a story.
func _icon_and_story_tests() -> void:
	section("Ability icons and agent stories")
	var missing: Array[String] = []
	var seen := {}
	var no_story: Array[String] = []
	var long_enough := true
	for id in GameData.agent_order:
		for sl in ["C", "Q", "E", "X"]:
			var tex := GameData.ability_icon(id, sl)
			if tex == null:
				missing.append("%s_%s" % [id, sl])
			else:
				seen[tex.get_image().get_data().hex_encode().md5_text()] = true
		var a := GameData.agent(id)
		if str(a.get("title", "")) == "" or str(a.get("origin", "")) == "" or str(a.get("story", "")) == "":
			no_story.append(id)
		long_enough = long_enough and str(a.get("story", "")).length() > 400
	check(missing.is_empty(), "every ability has an icon (missing: %s)" % str(missing))
	check(seen.size() == GameData.agent_order.size() * 4, "no two abilities share a picture (%d different)" % seen.size())
	check(no_story.is_empty() and long_enough, "every agent has a title, an origin and a full story")
	check(GameData.world_lore != "", "the shared world has a short introduction")

	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var sel := AgentSelect.open(get_tree().current_scene, {"current": "deon"})
	await _wait(20)
	var letters := 0
	var icons_ok := true
	for sl in sel._ab_btns:
		var b: Button = sel._ab_btns[sl]
		letters += 1 if b.text != "" else 0
		icons_ok = icons_ok and b.icon == GameData.ability_icon("deon", sl)
	check(letters == 0 and icons_ok, "agent select shows the agent's four icons instead of C / Q / E / X")
	sel._show_ability("E")
	var pressed := 0
	for sl in sel._ab_btns:
		pressed += 1 if (sel._ab_btns[sl] as Button).button_pressed else 0
	check(pressed == 1 and (sel._ab_btns["E"] as Button).button_pressed, "only the ability being read is highlighted")
	check(sel._ab_icon.texture == GameData.ability_icon("deon", "E") and not sel._ab_name.text.contains("["),
		"the description shows the icon, with no slot letter")
	check(sel._origin_lbl.text.contains("Cape Town"), "agent select shows where the agent is from")
	sel.show_story()
	await _wait(5)
	var open_ok: bool = is_instance_valid(sel.story_panel)
	var close: Button = sel.story_panel.find_child("CloseStory", true, false) if open_ok else null
	check(open_ok and close != null, "STORY opens the agent's story with a CLOSE button")
	if close != null:
		close.pressed.emit()
		await _wait(5)
	check(not is_instance_valid(sel.story_panel), "CLOSE shuts the story page")


## Playtest round: Watcher pickup, Firewall through walls, straight-line gust, crosshair that follows
## the spray, Training exit, dark Veil, arrows only for runners.
func _round_two_tests() -> void:
	var rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child(rs)
	await _wait(20)
	var p: Player = rs.player
	var w: AbilityWorld = rs.world
	var bot: TrainingBot = rs.map.lane_bots[0]
	rs.set_bots_strafe(false)
	rs.set_duel_bot(false)
	var home := p.global_position

	section("Watcher: pick it up from the button")
	rs.set_agent("deon")
	p.kit.unlimited = false
	p.kit.charges.C = 1
	p.global_position = bot.global_position + Vector3(0, 0, 25)
	p.rotation = Vector3(0, PI, 0)
	await _wait(5)
	PlayerInput.ability_slot = "C"
	await _wait(5)
	check(w.trap_of(p) == null and p.weapons.held_kind == "trap", "the first tap takes it out")
	PlayerInput.ability_slot = "C"
	await _wait(5)
	check(w.trap_of(p) != null and p.kit.charges.C == 0, "the second tap places it where you aim")
	p.global_position = w.trap_of(p).global_position + Vector3(1.0, 0.05, 0)
	await _wait(5)
	check(PlayerInput.trap_note == "PICK UP", "standing by it, the button says PICK UP (%s)" % PlayerInput.trap_note)
	var spot := p.global_position
	p.global_position += Vector3(9, 0, 0)
	await _wait(5)
	check(PlayerInput.trap_note == "PLACED", "further than 5 m it says PLACED")
	PlayerInput.ability_slot = "C"
	await _wait(8)
	check(w.trap_of(p) != null, "and a tap from there leaves it where it is")
	p.global_position = spot
	await _wait(5)
	PlayerInput.ability_slot = "C"
	await _wait(8)
	check(w.trap_of(p) == null and p.kit.charges.C == 1, "back beside it, a tap picks it up and returns the charge")
	PlayerInput.ability_slot = "C"
	await _wait(5)
	PlayerInput.ability_slot = "C"
	await _wait(5)
	var trap: AbilityWorld.Trap = w.trap_of(p)
	check(trap != null, "placed again")
	trap.armed = true      # it has just spotted someone
	await _wait(3)
	check(PlayerInput.trap_note == "", "once it has spotted someone the button offers nothing")
	check(not w.activate(p, "C", {}) and p.kit.charges.C == 0 and is_instance_valid(trap), "and it can't be picked up")
	w.clear_all()

	section("Firewall goes through walls")
	rs.set_agent("blaze")
	p.kit.fill_for_training()
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8, 4, 0.6)
	cs.shape = box
	wall.add_child(cs)
	rs.add_child(wall)
	p.global_position = home
	p.rotation = Vector3.ZERO
	wall.global_position = home + Vector3(0, 2, -5)
	await _wait(5)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": Vector3(0, 0, -1)}), "Firewall cast at a wall 5 m ahead")
	var fire: AbilityWorld.FireWall = w.effects.values().filter(func(e): return e is AbilityWorld.FireWall)[0]
	check(absf(float(fire.spec.length) - 12.0) < 0.01, "the full 12 m comes out (%.1f)" % float(fire.spec.length))
	await _wait(6)
	check(fire.reach > 0.5 and fire.reach < 8.0, "it races outward rather than appearing at once (%.1f m after 0.1 s)" % fire.reach)
	await _wait(60)
	check(absf(fire.reach - 12.0) < 0.01, "and reaches 12 m, past the wall")
	var lit: int = fire._blockers.filter(func(b): return b.collision_layer == AbilityWorld.MASK_SMOKE).size()
	check(lit == fire._blockers.size(), "every piece blocks vision once the fire gets there")
	wall.queue_free()
	w.clear_all()

	section("Enraged Gust is a straight line")
	rs.set_agent("aria")
	p.kit.fill_for_training()
	var line_bot: TrainingBot = rs.map.lane_bots[0]
	line_bot.health.reset(0)
	line_bot.status.clear()
	var ahead := line_bot.global_position
	var cases := [[Vector3(0, 0, 18), true, "18 m straight ahead (out of the old 12 m circle)"],
		[Vector3(7, 0, 6), false, "7 m off to the side"], [Vector3(0, 0, -6), false, "6 m behind her"],
		[Vector3(0, 0, 27), false, "27 m ahead, past the end"]]
	for c in cases:
		line_bot.status.clear()
		p.global_position = ahead + (c[0] as Vector3)
		await _wait(3)
		p.kit.fill_for_training()
		w.activate(p, "X", {"origin": p.eye_position(), "dir": Vector3(0, 0, -1)})
		await _wait(3)
		check(line_bot.status.has("float") == bool(c[1]), "%s: %s" % [c[2], "lifted" if c[1] else "untouched"])
		w.clear_all()
	line_bot.status.clear()
	p.global_position = home
	p.velocity = Vector3.ZERO

	section("Crosshair follows the spray")
	p.rotation = Vector3.ZERO
	p.weapons.give("raptor")
	await _wait(90)
	var was := Settings.crosshair_follows_spray
	Settings.crosshair_follows_spray = true
	var still := p.aim_screen_point()
	check(p.weapons.spray_climb().length() < 0.05, "before firing it sits on the aim point")
	PlayerInput.fire_held = true
	await _wait(30)
	var climb := p.weapons.spray_climb()
	var shots: int = p.weapons.state().shots_in_burst
	var want := Ballistics.recoil_path_point(p.weapons.state().def, shots)
	check(shots >= 4 and climb.y > 1.0, "spraying moves it up (%.1f deg after %d shots)" % [climb.y, shots])
	check(climb.distance_to(want) < 0.6, "to where the next bullet goes (off by %.2f deg)" % climb.distance_to(want))
	var moved_up := p.aim_screen_point().y - p.aim_screen_point(climb).y
	check(moved_up > 5.0, "on screen that is %.0f px above the old spot" % moved_up)
	PlayerInput.fire_held = false
	await _wait(70)
	check(p.weapons.spray_climb().length() < 0.1, "it glides back once you stop")
	check(still.distance_to(p.aim_screen_point()) < 3.0, "to the same place as before")
	Settings.crosshair_follows_spray = true
	Settings.save_settings()
	Settings.crosshair_follows_spray = false
	Settings.load_settings()
	check(Settings.crosshair_follows_spray, "the switch is remembered after saving")
	Settings.crosshair_follows_spray = was
	Settings.save_settings()

	section("Arrows only for runners")
	check(Player.running_pace(6.75, true, false), "running shows an arrow")
	check(not Player.running_pace(GameData.p("walk_speed", 3.8), true, false), "walking (shift / light push) doesn't")
	check(not Player.running_pace(GameData.p("walk_speed", 3.8) * 1.15, true, false), "not even walking with a boost")
	check(not Player.running_pace(2.6, true, true) and not Player.running_pace(6.75, true, true), "crouching doesn't")
	check(not Player.running_pace(6.75, false, false), "jumping or falling doesn't")
	check(not Player.running_pace(37.0, true, false), "a dash doesn't")

	section("Veil is dark purple")
	var veil: Array = GameData.agent("vatic").abilities.E.params.color
	var dark := w.spawn({"kind": "smoke", "pos": home + Vector3(0, 0, -12), "radius": 4.0, "duration": 5.0, "color": veil}) as AbilityWorld.SmokeCloud
	var grey := w.spawn({"kind": "smoke", "pos": home + Vector3(30, 0, -12), "radius": 4.0, "duration": 5.0}) as AbilityWorld.SmokeCloud
	check(dark.color.b > dark.color.r and dark.color.r > dark.color.g and dark.color.get_luminance() < 0.2, "dark and purple")
	check(grey.color == AbilityWorld.SmokeCloud.GREY, "other smokes stay grey")
	check(w.smoke_at(dark.global_position + Vector3(0, 1.5, 0)) == dark, "inside it, the screen takes its colour")
	rs.set_agent("vatic")
	p.kit.fill_for_training()
	w.clear_all()
	await _wait(2)
	w.activate(p, "E", {"targets": [home + Vector3(0, 0, -15)]})
	var cast: Array = w.effects.values().filter(func(e): return e is AbilityWorld.SmokeCloud)
	check(cast.size() == 1 and cast[0].color.get_luminance() < 0.2, "Vatic's own Veil comes out that way")

	section("Training has an exit")
	rs._open_menu()
	await _wait(10)
	var leave: Button = rs.menu.find_child("ExitTraining", true, false)
	check(leave != null and leave.is_visible_in_tree() and leave.text == "EXIT TRAINING", "EXIT TRAINING sits at the top of the pause menu")
	if leave != null:
		var view := get_viewport().get_visible_rect()
		check(view.encloses(leave.get_global_rect()), "fully on screen")
	rs.queue_free()
	await _wait(5)



## Third round of fixes: no shooting mid-cast, one ultimate at a time, Rolling Thunder only hops bots
## off the floor, a spare gun on a second tap in the shop, the Core waiting in spawn, Watcher aimed.
func _round_three_tests() -> void:
	section("Abilities and guns don't overlap")
	var rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child(rs)
	await _wait(20)
	var p: Player = rs.player
	var w: AbilityWorld = rs.world
	rs.set_agent("blaze")
	await _wait(5)
	var ws: WeaponState = p.weapons.state()
	var ammo := ws.ammo
	p.weapons.set_held("fire")
	PlayerInput.fire_held = true
	await _wait(6)
	check(p.weapons.state().ammo == ammo, "holding an ability, FIRE doesn't shoot")
	p.weapons.set_held("")
	await _wait(6)
	check(p.weapons.state().ammo == ammo, "and keeping FIRE held after it is put away still doesn't (let go first)")
	PlayerInput.fire_held = false
	await _wait(2)
	p.weapons.cast_lock = 0.4
	PlayerInput.fire_held = true
	await _wait(4)
	check(p.weapons.state().ammo == ammo, "right after a cast the gun can't fire")
	PlayerInput.fire_held = false
	await _wait(30)
	PlayerInput.fire_held = true
	await _wait(3)
	PlayerInput.fire_held = false
	check(p.weapons.state().ammo < ammo or Settings.infinite_ammo, "a moment later it fires again")

	section("One ultimate at a time")
	check(w.activate(p, "X", {"origin": p.eye_position(), "dir": -p.global_transform.basis.z}), "Holyfire goes off")
	check(w.ult_busy(p) > 10.0, "and runs for its 15 s (%.0f s left)" % w.ult_busy(p))
	check(not w.activate(p, "X", {"origin": p.eye_position(), "dir": -p.global_transform.basis.z}),
		"pressing it again while it burns does nothing (Training refills it, but not twice at once)")
	w._ult_until.clear()
	rs.set_agent("tremor")
	await _wait(5)
	var bot: TrainingBot = rs.map.lane_bots[0]
	var to_bot := bot.global_position - p.global_position
	var aim := {"origin": p.eye_position(), "dir": Vector3(to_bot.x, 0, to_bot.z).normalized()}
	check(w.activate(p, "X", aim), "Rolling Thunder goes off")
	check(not w.activate(p, "X", aim), "and can't be stacked while it's still going")
	var top := bot.global_position.y
	for i in 150:
		await get_tree().physics_frame
		top = maxf(top, bot.global_position.y)
	check(top < 1.5, "a bot it hits hops, it doesn't fly (peak %.2f m)" % top)
	check(AbilityWorld.ult_length({"type": "rolling_thunder", "params": {"delay": 1.0, "concuss": 6.0}}) == 7.0,
		"the next Rolling Thunder only after the first has finished")

	section("Watcher is aimed, like the Zap Rift")
	w._ult_until.clear()
	rs.set_agent("deon")
	await _wait(5)
	var fwd := -p.global_transform.basis.z
	var aim_dir := (fwd * 6.0 + Vector3(0, -1.6, 0)).normalized()
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": aim_dir, "place": true}), "Watcher placed where you aim")
	var trap: Node3D = w.trap_of(p)
	var d := Vector2(trap.global_position.x - p.global_position.x, trap.global_position.z - p.global_position.z).length() if trap else 0.0
	check(trap != null and d > 3.0, "out at the aimed spot, not at your feet (%.1f m)" % d)

	section("Stun Grenade: held, then thrown on a second tap")
	w.clear_all()
	rs.set_agent("major")
	await _wait(5)
	p.kit.unlimited = false
	p.kit.charges.C = 1
	var stuns := func() -> Array:
		return w.effects.values().filter(func(e): return e is AbilityWorld.Projectile and is_instance_valid(e) \
			and str(e.spec.get("look", "")) == "grenade")
	PlayerInput.ability_slot = "C"
	await _wait(40)
	check(p.weapons.held_kind == "grenade" and stuns.call().is_empty() and p.kit.charges.C == 1, "the first tap puts the grenade in his hand (and it stays there)")
	PlayerInput.ability_slot = "C"
	await _wait(3)
	check(stuns.call().size() == 1 and p.kit.charges.C == 0 and PlayerInput.held_kind == "", "the second tap throws it")
	await _wait(24)
	check(p.weapons.held_kind == "" and p.weapons.held_item == null, "the arm follows through and the gun comes back")
	await _wait(70)
	w.clear_all()

	section("Molotov: a bottle in the hand, thrown on a second tap")
	p.kit.charges.Q = 1
	var bottles := func() -> Array:
		return w.effects.values().filter(func(e): return e is AbilityWorld.Projectile and is_instance_valid(e) \
			and str(e.spec.get("look", "")) == "molotov")
	for again in 2:      # twice: the bottle must be back in the hand the second time
		p.kit.charges.Q = 1
		PlayerInput.ability_slot = "Q"
		await _wait(40)
		var shown: bool = p.weapons.held_item != null and p.weapons.held_item.get_children().all(func(c): return not (c is Node3D) or c.visible)
		check(p.weapons.held_kind == "molotov" and shown and bottles.call().is_empty() and p.kit.charges.Q == 1, "the first tap takes the burning bottle out, and it stays in the hand")
		PlayerInput.ability_slot = "Q"
		await _wait(3)
		check(bottles.call().size() == 1 and p.kit.charges.Q == 0, "the second tap throws it")
		await _wait(100)
		w.clear_all()

	section("Knife swing")
	for kind in 2:
		var start: Array = WeaponController.swing_pose(kind, 0.0)
		var stop: Array = WeaponController.swing_pose(kind, 1.0)
		check((start[0] as Vector3).is_zero_approx() and (stop[0] as Vector3).is_zero_approx(), "cut %d starts and ends on guard" % (kind + 1))
	p.weapons.equip(WeaponController.SLOT_NAMES.find("melee"), true)
	await _wait(10)
	var first: int = p.weapons._swing_kind
	PlayerInput.fire_held = true
	await _wait(3)
	PlayerInput.fire_held = false
	check(p.weapons._swing >= 0.0 and p.weapons._swing_kind != first, "FIRE swings the knife, the other way each time")
	await _wait(50)
	check(p.weapons._swing < 0.0, "and it returns to guard")
	p.weapons.equip(0, true)

	section("Flashorb flies like Phoenix's Curveball")
	var fw := -p.global_transform.basis.z
	var cb: Node3D = w.spawn({"kind": "curveball", "pos": p.eye_position() + fw * 0.6, "vel": (fw * 0.25 + Vector3.DOWN).normalized() * 27.0,
		"side": 1.0, "pop": 0.4, "curve": 85.0, "blind": 1.1, "range": 35.0, "team": -1, "caster": -1})
	await _wait(8)
	check(is_instance_valid(cb) and not cb.is_queued_for_deletion() and cb.bounced() >= 1, "thrown at the floor it doesn't pop on contact: it bounces")
	var hop_y: float = cb.global_position.y if is_instance_valid(cb) else 0.0
	check(hop_y > p.global_position.y + 0.05, "a little hop up off the floor (%.2f m)" % (hop_y - p.global_position.y))
	var flashes: Array = []
	var on_spawn := func(spec): if str(spec.kind) == "flash": flashes.append(spec)
	w.effect_spawned.connect(on_spawn)
	await _wait(25)
	w.effect_spawned.disconnect(on_spawn)
	check((not is_instance_valid(cb) or cb.is_queued_for_deletion()) and flashes.size() == 1, "then it pops on its fuse")
	var cb2: Node3D = w.spawn({"kind": "curveball", "pos": p.eye_position() + fw * 0.6 + Vector3(0, 6, 0), "vel": fw * 27.0,
		"side": 1.0, "pop": 0.4, "curve": 85.0, "blind": 1.1, "range": 35.0, "team": -1, "caster": -1})
	await _wait(14)
	if is_instance_valid(cb2):
		var v: Vector3 = cb2.vel
		check(v.normalized().dot(fw) < 0.85, "thrown straight it hooks to the side it was thrown")

	section("Every ability has its own sound")
	# The generic sounds abilities used to borrow; none of these may come from an ability any more.
	# ("land" and "jump" are left out: those are you landing / jumping after Highglide, which is right.)
	var borrowed := ["equip", "shot_knife", "shot_sniper", "spike_plant", "spike_explode", "spike_defuse", "buy", "round_start"]
	var skip_types := ["revive", "ability_weapon", "ult_weapon"]   # need a dead ally / are guns, not sounds
	var missing: Array = []
	var bad: Array = []
	for aid in GameData.agent_order:
		w.clear_all()
		rs.set_agent(aid)
		await _wait(3)
		p.global_position = Vector3(p.global_position.x, p.global_position.y, p.global_position.z)
		for slot in ["C", "Q", "E", "X"]:
			var ab: Dictionary = p.kit.ability(slot)
			if str(ab.get("type", "")) in skip_types:
				continue
			p.kit.fill_for_training()
			p.health.health = 50                 # so a heal has something to heal
			Sfx.played.clear()
			# Turn round until the ability can be used (wall charges need a wall in front of them).
			for k in 12:
				var look := Vector3(sin(k * TAU / 12.0), 0, cos(k * TAU / 12.0))
				var spot := p.global_position + look * 8.0
				if w.activate(p, slot, {"origin": p.eye_position(), "dir": (look + Vector3(0, -0.15, 0)).normalized(),
						"targets": [spot], "confirm": true}):
					break
			await _wait(150)
			var heard: Array = Sfx.played.filter(func(n): return str(n).begins_with("ab_"))
			if heard.is_empty():
				missing.append("%s %s (%s)" % [aid, ab.get("name", slot), ab.get("type", "")])
			for n in Sfx.played:
				if n in borrowed:
					bad.append("%s %s: %s" % [aid, ab.get("name", slot), n])
			if slot == "X" and not "ab_ult" in Sfx.played:
				missing.append("%s ultimate cast swell" % aid)
			if p.get("drone") != null:
				p.drone = null
			if not p.health.alive:
				p.health.reset(0)
		w.clear_all()
	check(missing.is_empty(), "every ability makes an ability sound%s" % ("" if missing.is_empty() else ": silent " + str(missing)))
	check(bad.is_empty(), "no ability borrows a footstep / gun / Core sound any more%s" % ("" if bad.is_empty() else ": " + str(bad)))
	var dl: AudioStreamWAV = load("res://audio/sfx/ab_drone_loop.wav")
	check(dl != null and dl.loop_mode == AudioStreamWAV.LOOP_FORWARD, "the drone's rotor buzz loops")
	rs.queue_free()
	await _wait(5)

	section("Shop: a spare gun, the Core waits in spawn")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	check(m.spike.state == Spike.State.DROPPED and m.spike_on_start_spot, "the Core is on the floor at the start")
	var ahead: Vector3 = m.spike.global_position - m.map.spawn_transform("attack", 2).origin
	check(ahead.z < -2.0 and absf(ahead.x) < 0.5, "in front of the attackers' spawn")
	var carriers := 0
	for s in m.stats:
		if s.has_spike:
			carriers += 1
	check(carriers == 0, "nobody is handed it")
	m.human.global_position = m.spike.global_position + Vector3(0.3, 0.05, 0)
	await _wait(3)
	check(m.human_stats.has_spike, "walk over it and it's yours")
	var before := m._pickups.size()
	check(m.human_buy("weapon", "sidekick"), "tapping the Sidekick you carry buys another one")
	check(m._pickups.size() == before + 1 and m._pickups[-1].id == "sidekick", "the old one drops in front of you")
	check(m.human_stats.sidearm == "sidekick", "you hold the new one")
	m.human_stats.credits = 0
	check(not m.human_buy("weapon", "sidekick") or GameData.weapon("sidekick").price == 0, "a spare still costs its price")

	section("Ultimate orbs: hold USE for a second, exposed")
	m.phase = MatchManager.Phase.COMBAT
	m.time_left = 999.0
	PlayerInput.interact_held = false
	m.human_stats.has_spike = false
	var orb_at: Vector3 = MatchManager.ORB_SPOTS[0]
	m.human.global_position = orb_at + Vector3(0.8, 0.05, 0)
	var pts: int = m.human_stats.kit.ult_points
	await _wait(80)
	check(not m._orbs[0].taken, "walking over an orb doesn't take it")
	PlayerInput.interact_held = true
	await _wait(20)
	check(m.human.interacting and m.human.taking_orb and not m.human.crouched, "holding USE: taking it, standing, hands busy")
	check(m.orb_progress.has(m.human_stats.id), "with a progress bar")
	await _wait(60)
	PlayerInput.interact_held = false
	check(m._orbs[0].taken and m.human_stats.kit.ult_points == pts + 1, "after a second it's yours: +1 ultimate point")
	check(not m.human.interacting, "and your hands are free again")

	section("Touch buttons are icons")
	for id in ["fire", "fire2", "ads", "jump", "crouch", "reload", "buy", "score", "menu", "use"]:
		var probe := Control.new()
		add_child(probe)
		probe.draw.connect(func(): check(ButtonIcons.draw(probe, id, Vector2(50, 50), 30.0, Color.WHITE), "%s has an icon" % id))
		probe.queue_redraw()
		await _wait(2)
		probe.queue_free()


func _finger(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	get_tree().root.push_input(e, true)


func _phone_input_tests() -> void:
	section("Fingers, phone calls and the Back button")
	Settings.force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "map": "foundry", "agent": "aria", "side": "attack", "difficulty": "normal", "human": true}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(60)
	var ms = get_tree().current_scene
	check(ms.buy_menu.visible, "the shop is open at the start")
	Back.go_back()
	check(not ms.buy_menu.visible, "Back closes the shop")
	ms.manager.time_left = 0.01
	await _wait(20)
	var tc: TouchControls = ms.touch
	var stick := Vector2(200, 500)
	_finger(0, stick, true)
	var d := InputEventScreenDrag.new()
	d.index = 0
	d.position = stick + Vector2(0, -80)
	d.relative = Vector2(0, -80)
	get_tree().root.push_input(d, true)
	var by := {}
	for b in tc.buttons:
		by[b.id] = b
	_finger(2, by.fire.center, true)
	await _wait(2)
	check(PlayerInput.move.y > 0.1 and PlayerInput.fire_held, "running and firing")
	var mini: Vector2 = ms.match_hud.minimap_rect().get_center()
	_finger(1, mini, true)
	_finger(1, mini, false)
	await _wait(3)
	check(ms.map_view.visible, "the big map is open")
	_finger(0, stick, false)
	_finger(2, by.fire.center, false)
	await _wait(2)
	check(PlayerInput.move == Vector2.ZERO and not PlayerInput.fire_held, "lifting your thumbs under the map stops you")
	Back.go_back()
	await _wait(2)
	check(not ms.map_view.visible and not ms.pause.visible, "Back closes the map first")
	check(tc._joy_touch == -1 and by.fire.touch == -1, "the stick and FIRE are free for the next press")
	# Crouch button and a respawn
	tc._press(by.crouch)
	check(PlayerInput.crouch_held and tc._is_toggled(by.crouch), "crouch on, button lit")
	PlayerInput.reset()
	check(not tc._is_toggled(by.crouch), "a respawn turns the light off too")
	tc._press(by.crouch)
	check(PlayerInput.crouch_held, "and the next tap crouches again")
	# Phone call
	PlayerInput.move = Vector2(0, 1)
	PlayerInput.fire_held = true
	PlayerInput.ability_slot = "C"
	ms.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(PlayerInput.move == Vector2.ZERO and not PlayerInput.fire_held and PlayerInput.ability_slot == "", "a phone call lets go of everything")
	# Back in a match
	check(not get_tree().quit_on_go_back, "Back never closes the app by itself")
	Back.go_back()
	check(ms.pause.visible, "Back pauses the match")
	var st := SettingsScreen.open(ms.pause)
	await _wait(3)
	Back.go_back()
	await _wait(3)
	check(not is_instance_valid(st) and ms.pause.visible, "Back closes Settings, the pause menu stays")
	Back.go_back()
	check(not ms.pause.visible, "Back again resumes")
	# Main menu
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(30)
	Settings.tutorial_done = true
	for n in get_tree().get_nodes_in_group("go_back"):
		if n.is_visible_in_tree():
			n.pressed.emit()          # the first-launch tutorial offer
	await _wait(2)
	# Credits (the gun models are CC BY: their authors must be named in the app)
	var cp: Node = SettingsScreen.open(get_tree().current_scene)
	await _wait(3)
	var shown := ""
	if cp:
		for rt in cp.find_children("*", "Label", true, false):
			shown += rt.text
	check(cp != null and shown.contains("Bl4ckGh0st") and shown.contains("Matija") and shown.contains("CC BY 4.0"), "Settings names the model authors (credits)")
	Back.go_back()
	await _wait(2)
	check(not is_instance_valid(cp) or cp.is_queued_for_deletion(), "and Back closes it")
	var asked := [0]
	var old: Callable = Back.quit
	Back.quit = func(): asked[0] += 1
	var ag := AgentSelect.open(get_tree().current_scene, {"current": "aria", "browse": true})
	await _wait(3)
	Back.go_back()
	await _wait(3)
	check(not is_instance_valid(ag) and asked[0] == 0, "Back closes agent select")
	Back.go_back()
	check(asked[0] == 0, "Back on the main menu asks first")
	Back.go_back()
	check(asked[0] == 1, "a second Back exits")
	Back.quit = old


## Dropping your gun, the Seeker's flight, the gun carried low on the run, real bullets in Basics, Deathmatch without agent select.
func _drop_seeker_run_tests() -> void:
	section("Drop your gun")
	GameData.match_setup = {"mode": "standard", "side": "attack", "difficulty": "easy", "human": true, "map": "foundry", "agent": "scout"}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var sc = get_tree().current_scene
	var m: MatchManager = sc.manager
	var me: CombatantStats = m.human_stats
	sc.buy_menu.visible = false
	me.credits = 9000
	m.time_left = 999.0
	m.human_buy("weapon", "raptor")
	await _wait(5)
	var credits := me.credits
	var h: Player = m.human
	check(h.weapons.slots[0] != null and h.weapons.current == 0, "bought a Raptor")
	h.weapons.slots[0].ammo = 7
	var n := m._pickups.size()
	var drop_btn: Variant = null
	for b in sc.touch.buttons:
		if b.id == "drop":
			drop_btn = b
	check(drop_btn != null and drop_btn.shown, "the DROP button shows while you hold your main gun")
	sc.touch._press(drop_btn)
	await _wait(3)
	check(h.weapons.slots[0] == null and h.weapons.current == 1 and m._pickups.size() == n + 1, "DROP throws it down and you hold your sidearm")
	check(not drop_btn.shown, "and the button goes away")
	var gun: Dictionary = m._pickups[-1]
	check(h.global_position.distance_to(gun.node.global_position) < 3.4, "it lies in front of you (%.1f m)" % h.global_position.distance_to(gun.node.global_position))
	await _wait(60)
	check(h.weapons.slots[0] == null, "it doesn't jump straight back into your hands")
	check(not m.human_sell("weapon", "primary") and me.credits == credits, "a gun you gave away can't be sold back")
	var there: Vector3 = gun.node.global_position
	var was := h.global_position
	h.global_position = was + (was - there).normalized() * 2.0 + Vector3(0, 0.1, 0)
	await _wait(3)
	gun.erase("by")
	h.global_position = Vector3(there.x, was.y, there.z)
	await _wait(5)
	check(h.weapons.slots[0] != null and h.weapons.slots[0].ammo == 7, "walk over it later and you have it back, with the same 7 bullets")
	var mate: CombatantStats = null
	for s in m.stats:
		if s.team == me.team and s != me:
			mate = s
	var mb: BotCombatant = m.bodies[mate.id]
	mb.drop_primary()
	m.request_drop()
	await _wait(2)
	mb.global_position = m._pickups[-1].node.global_position
	await _wait(4)
	check(mb.loadout().primary == "raptor", "a teammate without a gun picks up the one you dropped")

	section("Seeker follows round corners")
	var foe: BotCombatant = null
	for s in m.stats:
		if s.team != me.team:
			foe = m.bodies[s.id]
	for s in m.stats:
		if s != me and m.bodies[s.id] != foe:
			m.bodies[s.id].global_position = Vector3(0, -40, 0)
			m.bodies[s.id].set_physics_process(false)
	foe.set_physics_process(false)
	foe.health.reset(0)
	# Two walkable spots that can't see each other, about 12 m apart.
	var a := Vector3.INF
	var b := Vector3.INF
	var g: AStar3D = m.map.graph
	for i in g.get_point_ids():
		for j in g.get_point_ids():
			var pa := g.get_point_position(i)
			var pb := g.get_point_position(j)
			if pa.distance_to(pb) < 9.0 or pa.distance_to(pb) > 16.0 or a != Vector3.INF:
				continue
			var way := m.map.path_to(pa, pb)
			if way.size() < 3 or way.size() > 5 or m.world._clear_line(pa + Vector3(0, 1.1, 0), pb + Vector3(0, 1.1, 0)):
				continue
			a = pa
			b = pb
	check(a != Vector3.INF, "found a corner to fly round")
	foe.global_position = Vector3(b.x, 0.05, b.z)
	var hp := foe.health.health
	var sk = m.world.spawn({"kind": "seeker", "pos": a + Vector3(0, 1.3, 0), "dir": (b - a).normalized(), "speed": 15.0, "hp": 40, "damage": 30,
		"reveal": 2.0, "lock": 35.0, "turn": 220.0, "duration": 6.0, "team": me.team, "caster": me.id, "label": "Seeker"})
	sk.target = foe            # it saw them just before they stepped behind the wall
	sk._lost = 0.01
	for k in 300:
		await get_tree().physics_frame
		if not is_instance_valid(sk):
			break
	check(foe.health.health <= hp - 30, "it flies round the corner and hits (%d -> %d)" % [hp, foe.health.health])
	# Fired at the floor and into a wall: it carries on instead of blowing up in your face.
	foe.global_position = Vector3(0, -40, 0)
	var s2 = m.world.spawn({"kind": "seeker", "pos": h.eye_position(), "dir": Vector3(0.3, -0.8, 0.5).normalized(), "speed": 15.0, "hp": 40, "damage": 30,
		"reveal": 2.0, "lock": 35.0, "turn": 220.0, "duration": 6.0, "team": me.team, "caster": me.id, "label": "Seeker"})
	var lowest := 9.0
	for k in 90:
		await get_tree().physics_frame
		if is_instance_valid(s2):
			lowest = minf(lowest, s2.global_position.y)
	check(is_instance_valid(s2) and lowest > 0.0, "a shot into the floor skims along it and flies on")
	if is_instance_valid(s2):
		check(s2.global_position.y > 0.5 and s2.global_position.y < 3.0, "level at chest height (%.1f m)" % s2.global_position.y)
		s2.finish()

	section("Running")
	foe.global_position = Vector3(a.x, 0.05, a.z)
	foe.target = null
	foe._ready_t = 0.0
	foe._anim_state = "run"
	foe._anim.play("run")
	for k in 40:
		foe._update_gait(1.0 / 60.0)
	check(foe._hold_ik.carry > 0.95, "the gun comes down across the body on a run")
	foe._ready_t = 0.9
	for k in 10:
		foe._update_gait(1.0 / 60.0)
	check(foe._hold_ik.carry < 0.1, "and is back up within a sixth of a second to shoot")
	check(absf(foe._anim.get_animation("run").length - 0.6) < 0.01, "the new run cycle is in")

	section("Basics has real bullets; Deathmatch needs no agent")
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	Settings.infinite_ammo = true
	Settings.tutorial_done = true
	var rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child(rs)
	await _wait(20)
	var t: Tutorial = rs.start_tutorial()
	check(not rs.player.weapons.infinite_ammo(), "no unlimited ammo during Basics")
	t.step = 4
	t._begin_step()
	var ws: WeaponState = rs.player.weapons.state()
	check(ws.ammo < int(ws.def.mag), "at RELOAD the magazine isn't full (%d / %d)" % [ws.ammo, int(ws.def.mag)])
	PlayerInput.reload_requested = true
	await _wait(4)
	check(t.step == 5, "so tapping R does something")
	t.finish()
	check(rs.player.weapons.infinite_ammo(), "afterwards Training is unlimited again")
	rs.queue_free()
	await _wait(3)
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var mm = get_tree().current_scene
	Settings.last_agent = "shifa"
	mm.pick_mode("deathmatch")
	await _wait(2)
	check(mm.find_children("*", "AgentSelect", true, false).is_empty() and get_tree().root.find_children("*", "AgentSelect", true, false).is_empty()
		and GameData.match_setup.get("mode") == "deathmatch" and GameData.match_setup.get("agent") == "shifa", "Deathmatch starts at once, as the agent you played last")
	var t0 := Time.get_ticks_msec()
	while not (get_tree().current_scene is Node and get_tree().current_scene.get("manager") != null) and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	await _wait(10)
	var dm = get_tree().current_scene
	check(dm.manager is DeathmatchManager and not dm.manager.can_drop(), "and nobody drops guns in Deathmatch")


## Before the round: abilities can be taken out and stay in the hand, but nothing leaves it until the round starts.
func _pre_round_hold_tests() -> void:
	section("Hold abilities before the round")
	var held_ok := 0
	for id in ["aria", "blaze", "major", "scout", "shifa", "tremor", "vatic", "deon"]:
		GameData.match_setup = {"mode": "standard", "side": "attack", "difficulty": "easy", "human": true, "map": "foundry", "agent": id}
		get_tree().change_scene_to_file("res://scenes/match.tscn")
		await _wait(30)
		var sc = get_tree().current_scene
		var m: MatchManager = sc.manager
		var p: Player = m.human
		var ai: AbilityInput = p.get_parent().find_children("*", "AbilityInput", true, false)[0] if not p.get_parent().find_children("*", "AbilityInput", true, false).is_empty() else sc.ability_input
		sc.buy_menu.visible = false
		PlayerInput.reset()
		m.time_left = 999.0
		p.status.clear()
		await _wait(3)
		var kit: AbilityKit = p.kit
		for slot in ["C", "Q", "E"]:
			kit.charges[slot] = kit.max_charges(slot)
		kit.ult_points = kit.ult_needed()
		for slot in ["C", "Q", "E", "X"]:
			var ab := kit.ability(slot)
			if AbilityInput.pre_hold_kind(ab) == "":
				continue
			var had: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
			var before: int = m.world.effects.size()
			var tag := "%s %s" % [id, ab.name]
			PlayerInput.ability_slot = slot
			await _wait(40)              # longer than the automatic throw takes in a round
			var out: bool = ai.holding == slot and p.weapons.held_item != null and p.weapons.held_item.visible and PlayerInput.held_wait
			PlayerInput.ability_slot = slot
			await _wait(3)
			PlayerInput.swipe_throw = 1
			await _wait(3)
			var now: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
			var kept: bool = ai.holding == slot and now == had and m.world.effects.size() == before
			check(out and kept, "%s: comes out, stays in the hand, can't be used yet" % tag)
			held_ok += int(out and kept)
			# The barriers drop with it in the hand.
			m.phase = MatchManager.Phase.COMBAT
			m.elapsed = 0.0
			await _wait(3)
			check(ai.holding == slot and not PlayerInput.held_wait, "%s: still in the hand when the round starts" % tag)
			if str(ab.type) == "heal":
				p.health.health = 40
			if str(ab.type) in ["aftershock", "flashpoint"]:
				_face_a_wall(p)
			if slot == "Q" and str(ab.type) == "curveball":
				PlayerInput.swipe_throw = 1
			else:
				PlayerInput.ability_slot = slot
			await _wait(3)
			now = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
			check(ai.holding == "" and now < had, "%s: then one %s uses it" % [tag, "swipe" if str(ab.type) == "curveball" else "tap"])
			if p.drone != null and is_instance_valid(p.drone):
				p.drone.finish()
			m.world.clear_all()
			p.status.clear()
			m.phase = MatchManager.Phase.BUY
			m.time_left = 999.0
			await _wait(45)
		await _plan_tests(id, sc, m, p, ai)
		if id == "blaze":
			PlayerInput.ability_slot = "Q"
			await _wait(4)
			PlayerInput.switch_slot = 2
			await _wait(4)
			check(ai.holding == "" and kit.charges.Q >= 1, "switching weapon puts it away, no charge lost")
		elif id == "major":
			await _walk_out_of_range(sc, m, p, ai)
		elif id == "deon":
			PlayerInput.ability_slot = "Q"
			await _wait(40)
			var leech: WeaponState = p.weapons.state()
			check(p.weapons.ult_weapon_id() == "leech", "Deon can have the Leech in his hand")
			var n := leech.ammo
			PlayerInput.fire_held = true
			await _wait(20)
			PlayerInput.fire_held = false
			check(leech.ammo == n and kit.charges.Q == n, "and it doesn't fire before the round (%d bullets)" % n)
			m.phase = MatchManager.Phase.COMBAT
			await _wait(3)
			PlayerInput.fire_held = true
			await _wait(6)
			PlayerInput.fire_held = false
			check(kit.charges.Q < n, "it does once the round is on")
	check(held_ok == 17, "all 17 hand abilities can be held (%d)" % held_ok)


func _face_a_wall(p: Player) -> void:
	for k in 24:
		p.rotation.y = TAU * k / 24.0
		var hit := AbilityWorld.current._wall_hit(p.eye_position(), p.aim_direction(), 9.0)
		if not hit.is_empty() and not AbilityWorld.current.wall_through(p.eye_position(), p.aim_direction(), 9.0, 6.0).is_empty():
			return


func _press(slot: String, frames := 4) -> void:
	PlayerInput.ability_slot = slot
	await _wait(frames)


## Map abilities: placed before the round, nothing goes off, one tap uses them in the round.
func _plan_tests(id: String, sc, m: MatchManager, p: Player, ai: AbilityInput) -> void:
	var kit: AbilityKit = p.kit
	var map = sc.tactical
	for slot in ["C", "Q", "E", "X"]:
		var ab := kit.ability(slot)
		if not str(ab.get("targeting", "")) in ["map", "map_one"]:
			continue
		var tag := "%s %s" % [id, ab.name]
		if slot != "X":
			kit.charges[slot] = kit.max_charges(slot)
		kit.ult_points = kit.ult_needed()
		var had: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
		var effects: int = m.world.effects.size()
		await _press(slot)
		check(map.visible and map._confirm.text == "PLACE", "%s: the map opens before the round" % tag)
		var spot := p.global_position + Vector3(2, 0, 2)
		map._points.append(spot)
		map._do_confirm()
		await _wait(20)
		var now: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
		check(not map.visible and now == had and m.world.effects.size() == effects and PlayerInput.plans.has(slot),
			"%s: the spot is kept, nothing is fired or spent" % tag)
		await _press(slot)
		check(map.visible and map._points.size() == 1 and map._cancel.text == "REMOVE", "%s: opening it again shows the spot" % tag)
		map.tap(map._cancel.get_global_rect().get_center())
		await _wait(3)
		check(not map.visible and not PlayerInput.plans.has(slot), "%s: REMOVE takes it away" % tag)
		await _press(slot)
		map._points.append(spot)
		map._do_confirm()
		await _wait(3)
		m.phase = MatchManager.Phase.COMBAT
		m.elapsed = 0.0
		await _wait(5)
		now = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
		check(PlayerInput.plans.has(slot) and now == had, "%s: the start of the round doesn't fire it" % tag)
		await _press(slot)
		now = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
		check(not map.visible and now < had and not PlayerInput.plans.has(slot), "%s: then one tap uses it" % tag)
		m.world.clear_all()
		p.status.clear()
		m.phase = MatchManager.Phase.BUY
		m.time_left = 999.0
		await _wait(45)
	if id in ["aria", "shifa", "blaze"]:
		kit.ult_points = kit.ult_needed()
		for slot in ["C", "Q", "E", "X"]:
			if str(kit.ability(slot).get("name", "")) in ["Excel", "Boost", "Holyfire", "Resurrection"]:
				var had: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
				await _press(slot)
				var now: int = kit.charges.get(slot, 0) if slot != "X" else kit.ult_points
				check(ai.holding == "" and not map.visible and now == had, "%s stays locked before the round" % kit.ability(slot).name)
	if id == "deon":
		await _innate_hunter_tests(sc, m, p)


func _walk_out_of_range(sc, m: MatchManager, p: Player, ai: AbilityInput) -> void:
	var map = sc.tactical
	p.kit.charges.E = p.kit.max_charges("E")
	var reach := float(p.kit.ability("E").params.range)
	await _press("E")
	map._points.append(p.global_position + Vector3(2, 0, 2))
	map._do_confirm()
	ai._plans["E"].append(p.global_position + Vector3(reach + 5.0, 0, 0))
	await _wait(3)
	m.phase = MatchManager.Phase.COMBAT
	m.elapsed = 0.0
	await _wait(3)
	var had: int = p.kit.charges.E
	await _press("E")
	check(map.visible and map._points.size() == 1 and p.kit.charges.E == had, "a smoke out of reach opens the map, with the spots still in range")
	map.cancel()
	m.phase = MatchManager.Phase.BUY
	m.time_left = 999.0
	await _wait(5)
	await _press("E")
	map._points.append(p.global_position + Vector3(2, 0, 2))
	map._do_confirm()
	await _wait(3)
	p.kit.charges.E = 0
	await _wait(3)
	check(not PlayerInput.plans.has("E"), "a plan without charges is dropped")


func _innate_hunter_tests(_sc, m: MatchManager, p: Player) -> void:
	p.kit.ult_points = p.kit.ult_needed()
	await _press("X", 100)
	check(p.weapons.ult_weapon_id() == "innate_hunter", "Innate Hunter comes out before the round")
	var gun: WeaponState = p.weapons.slots[3]
	if gun == null:
		return
	PlayerInput.ads_active = true
	await _wait(30)
	check(p.weapons.ads, "it can be scoped before the round")
	var n := gun.ammo
	PlayerInput.fire_held = true
	await _wait(20)
	check(gun.ammo == n, "but it doesn't shoot")
	PlayerInput.fire_held = false
	PlayerInput.ads_active = false
	m.human_stats.credits = 9000
	m._apply_human_loadout()
	await _wait(3)
	check(p.weapons.slots[3] == gun, "shopping doesn't take it away")
	p.weapons.equip(3)
	await _wait(100)
	m.phase = MatchManager.Phase.COMBAT
	m.elapsed = 0.0
	await _wait(5)
	PlayerInput.fire_held = true
	await _wait(5)
	PlayerInput.fire_held = false
	check(gun.ammo == n - 1, "it shoots once the round is on")
	p.weapons.set_loadout("", "sidekick")
	check(p.weapons.slots[3] == null, "a new round takes it away")
	m.phase = MatchManager.Phase.BUY
	m.time_left = 999.0
	await _wait(5)
