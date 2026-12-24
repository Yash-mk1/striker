extends Node
## UX batch tests: settings screen and button layout editor, crosshair height, tap-to-pick-up
## guns, third-person gun holding (hands on the gun), the 3D lobby stage, and self-flash.
## Run:  godot --headless --fixed-fps 60 --path . res://tests/ux_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	Settings.force_touch_ui = true
	_pick_math_tests()
	_composition_tests()
	_tap_fire_tests()
	_lobby_pick_tests()
	await _layout_tests()
	await _settings_screen_tests()
	await _stage_tests()
	_map_art_tests()
	_banner_tests()
	_slot_tests()
	await _match_tests()
	await _crouch_interact_tests()
	await _outline_tests()
	await _comms_tests()
	await _training_tests()
	await _aim_tests()
	await _mobile_tests()
	await _select_tests()
	await _intro_tests()
	await _career_tests()
	await _crosshair_tests()
	await _lobby_flow_tests()
	await _skin_tests()
	await _crate_tests()
	await _living_skin_tests()
	Settings.button_layout = {}
	Settings.crosshair_height = 3.0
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


func _pick_math_tests() -> void:
	section("Tap-to-pick-up targeting")
	var guns := [Vector3(0, 0.08, -3), Vector3(2.5, 0.08, -3), Vector3(0, 0.08, -9)]
	var eye := Vector3(0, 1.6, 0)
	var at_first: Vector3 = ((guns[0] as Vector3) - eye).normalized()
	check(MatchManager.pick_target(guns, Vector3.ZERO, eye, at_first) == 0, "tapping on a gun selects that gun")
	check(MatchManager.pick_target(guns, Vector3.ZERO, eye, (guns[1] - eye).normalized()) == 1, "tapping on the other gun selects it")
	check(MatchManager.pick_target(guns, Vector3.ZERO, eye, (guns[2] - eye).normalized()) == -1, "guns too far away can't be picked up")
	check(MatchManager.pick_target(guns, Vector3.ZERO, eye, Vector3(0, 0.3, -1).normalized()) == -1, "tapping the sky picks nothing")
	check(MatchManager.pick_target(guns, Vector3.ZERO, eye, -at_first) == -1, "guns behind you aren't picked")


func _roles(agents: Array) -> Array:
	var out := []
	for a in agents:
		out.append(str(GameData.agent(str(a)).role))
	out.sort()
	return out


func _team(roster: Array, t: int) -> Array:
	var out := []
	for e in roster:
		if int(e.team) == t:
			out.append(e.agent)
	return out


func _composition_tests() -> void:
	section("Bots pick agents by team composition")
	var rng := RandomNumberGenerator.new()
	for seed in 20:
		rng.seed = seed
		var humans := [{"name": "A", "team": 0, "peer": 1, "agent": "aria"}, {"name": "B", "team": 0, "peer": 2, "agent": "blaze"},
			{"name": "C", "team": 0, "peer": 3, "agent": "vatic"}]
		var r := MatchManager.build_roster(humans, 5, rng)
		var roles := _roles(_team(r, 0))
		if seed == 0:
			check(roles.count("Anchor") == 1 and roles.count("Recon") == 1,
				"2 duelists + 1 controller: the two bots take a sentinel and an initiator (%s)" % ", ".join(roles))
		elif roles.count("Anchor") != 1 or roles.count("Recon") != 1:
			check(false, "seed %d gave %s" % [seed, ", ".join(roles)])
	var solo_ok := true
	var all_roles_ok := true
	for seed in 20:
		rng.seed = seed
		var r := MatchManager.build_roster([{"name": "Me", "team": 0, "peer": 1, "agent": "scout"}], 5, rng)
		var team := _team(r, 0)
		var roles := _roles(team)
		if team[0] != "scout":
			solo_ok = false
		for role in Roster.ROLE_PRIORITY:
			if roles.count(role) < 1:
				all_roles_ok = false
		var uniq := {}
		for a in team:
			uniq[a] = true
		if uniq.size() != 5:
			all_roles_ok = false
		var foe_roles := _roles(_team(r, 1))
		for role in Roster.ROLE_PRIORITY:
			if foe_roles.count(role) < 1:
				all_roles_ok = false
	check(solo_ok, "a solo player keeps the agent he picked")
	check(all_roles_ok, "bots fill around him: every team has a duelist, controller, initiator and sentinel, no repeats")
	rng.seed = 3
	var r2 := MatchManager.build_roster([{"name": "Me", "team": 0, "peer": 1, "agent": ""}], 5, rng)
	var rr := _roles(_team(r2, 0))
	check(rr.count("Control") >= 1 and rr.count("Anchor") >= 1, "a 'random' player also gets a sensible team (%s)" % ", ".join(rr))


func _tap_fire_tests() -> void:
	section("Tapping and bursting")
	var v := GameData.weapon("raptor")
	var rng := RandomNumberGenerator.new()
	var ws := WeaponState.new(v)
	var idx := ws.consume_shot()
	check(idx == 0 and Ballistics.recoil_offset(v, idx, rng) == Vector2.ZERO, "the first bullet goes exactly where you aim (no recoil)")
	ws.tick(0.35)
	check(ws.consume_shot() == 0, "Raptor tapping at ~3 shots/s: every shot is a fresh first shot")
	var w2 := WeaponState.new(v)
	for i in 3:
		w2.consume_shot()
		w2.tick(w2.fire_interval())
	var third := Ballistics.recoil_path_point(v, 2)
	check(third.y > 0.5, "a 3-round burst climbs a little (3rd bullet %.1f° up)" % third.y)
	for i in 40:
		w2.tick(1.0 / 60.0)
	check(w2.consume_shot() == 0, "after a short pause (~0.7 s) the burst is fully reset")


func _lobby_pick_tests() -> void:
	section("Lobby: one of each agent per team")
	var saved: Dictionary = Net.players.duplicate(true)
	Net.players = {1: {"name": "Piyush", "team": 0, "agent": "aria"}, 2: {"name": "Rahul", "team": 0, "agent": ""},
		3: {"name": "Aman", "team": 1, "agent": "vatic"}}
	check(Net.agent_taken_by("aria", 0, 2) == 1, "Aria shows as taken by Piyush for his teammate")
	check(Net.agent_taken_by("aria", 1, 3) == 0, "the other team can still pick Aria")
	check(Net.agent_taken_by("aria", 0, 1) == 0, "your own pick isn't crossed out for you")
	Net.players[3]["agent"] = "aria"
	Net.players[3]["team"] = 0
	Net.clear_clashing_agent(3)
	check(Net.players[3].agent == "", "switching to a team that already has your agent resets you to random")
	Net._apply_agent_pick(2, "aria")
	check(Net.players[2].agent == "", "the host refuses a second Aria on the same team")
	Net.players = saved


func _layout_tests() -> void:
	section("Touch buttons: custom layout and tap")
	Settings.button_layout = {}
	var tc := TouchControls.new()
	add_child(tc)
	await _wait(2)
	var fire: TouchControls.TButton = null
	for b in tc.buttons:
		if b.id == "fire":
			fire = b
	check(fire != null, "fire button exists")
	var default_anchor := fire.anchor
	var default_r := fire.r
	Settings.button_layout = {"fire": [0.5, 0.5, 1.5]}
	tc._layout()
	check(fire.anchor.is_equal_approx(Vector2(0.5, 0.5)), "a saved layout moves the button")
	check(absf(fire.r - default_r * 1.5) < 0.5, "a saved layout resizes just that button (%.0f -> %.0f)" % [default_r, fire.r])
	var snap := tc.layout_snapshot()
	check(snap.has("fire") and snap.size() == 1, "only changed buttons are saved")
	Settings.button_layout = {}
	tc._layout()
	check(fire.anchor.is_equal_approx(default_anchor), "reset layout puts buttons back")
	# Edit mode: drag a button
	tc.edit_mode = true
	var sz := tc.get_viewport_rect().size
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.position = fire.center
	down.pressed = true
	tc._on_touch(down)
	check(tc.selected_id == "fire", "edit mode: touching a button selects it")
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = sz * Vector2(0.3, 0.4)
	tc._on_drag(drag)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.position = drag.position
	up.pressed = false
	tc._on_touch(up)
	check(fire.anchor.distance_to(Vector2(0.3, 0.4)) < 0.01, "edit mode: dragging moves the button")
	check(Settings.button_layout.has("fire"), "the new position is stored in settings")
	tc.set_button_scale("fire", 1.3)
	check(absf(float(Settings.button_layout.fire[2]) - 1.3) < 0.01, "size slider changes one button's size")
	tc.edit_mode = false
	Settings.button_layout = {}
	tc._layout()
	# Quick tap in the aiming area emits `tapped`
	var got: Array = []
	tc.tapped.connect(func(p): got.append(p))
	var t0 := InputEventScreenTouch.new()
	t0.index = 3
	t0.position = sz * Vector2(0.55, 0.35)
	t0.pressed = true
	tc._on_touch(t0)
	var t1 := t0.duplicate() as InputEventScreenTouch
	t1.pressed = false
	tc._on_touch(t1)
	check(got.size() == 1, "a quick tap on the world is reported (for picking up guns)")
	var d0 := t0.duplicate() as InputEventScreenTouch
	d0.position = sz * Vector2(0.55, 0.35)
	tc._on_touch(d0)
	var d1 := d0.duplicate() as InputEventScreenTouch
	d1.pressed = false
	d1.position = sz * Vector2(0.75, 0.35)
	tc._on_touch(d1)
	check(got.size() == 1, "a swipe to look around is not a tap")
	tc.queue_free()


func _settings_screen_tests() -> void:
	section("Settings screen")
	var host := Control.new()
	add_child(host)
	var s := SettingsScreen.open(host)
	await _wait(2)
	check(s.is_inside_tree(), "settings screen opens")
	var tabs := s.find_children("*", "TabContainer", true, false)
	check(tabs.size() == 1 and (tabs[0] as TabContainer).get_tab_count() == 6, "it has Controls, Crosshair, Buy presets, Graphics, Profile and Credits tabs")
	var sliders := s.find_children("*", "HSlider", true, false)
	check(sliders.size() >= 5, "controls tab has sliders for sensitivity, crosshair, button size and opacity (%d)" % sliders.size())
	var ed := LayoutEditor.new()
	s.add_child(ed)
	await _wait(2)
	check(ed._touch.edit_mode, "layout editor shows the buttons in edit mode")
	ed.queue_free()
	var closed := [false]
	s.closed.connect(func(): closed[0] = true)
	s._close()
	check(closed[0], "SAVE & CLOSE closes the screen")
	host.queue_free()
	check(Player.AIM_RAISE_MAX >= 8.0 and Settings.crosshair_height <= Player.AIM_RAISE_MAX, "crosshair height is adjustable from centre up")


func _stage_tests() -> void:
	section("3D lobby stage")
	var st := LobbyStage.new()
	add_child(st)
	st.set_lineup([{"agent": "aria", "name": "Piyush", "team": 0}, {"agent": "scout", "name": "", "team": 0}, {"agent": "shifa", "name": "", "team": 0}])
	await _wait(3)
	check(st._slots.get_child_count() == 3, "one pad per agent")
	var bodies := st._slots.find_children("*", "Skeleton3D", true, false)
	check(bodies.size() == 3, "agents stand on the pads")
	var iks := st._slots.find_children("*", "HoldIK", true, false)
	check(iks.size() == 3, "lobby agents hold their guns")
	st.set_lineup([{"agent": "vatic", "name": "Piyush", "team": 0}])
	await _wait(2)
	check(st._slots.get_child_count() == 1, "picking another agent rebuilds the line-up")
	st.queue_free()


func _map_art_tests() -> void:
	section("Map look (Foundry art pass)")
	Settings.quality = 1
	var fm := FoundryMap.new()
	add_child(fm)
	fm.build()
	var st: Dictionary = fm.dressing_stats
	check(int(st.get("meshes", 0)) >= 30 and int(st.get("meshes", 0)) <= 94, "walls/floors merged into %d meshes (few draw calls; +1 for leaf cards)" % int(st.get("meshes", 0)))
	var grey := 0
	for n in fm.proto_visuals:
		if is_instance_valid(n) and n is Node:
			for c in (n as Node).get_children():
				if c is MeshInstance3D and not c.is_queued_for_deletion() and c.name != "PerchLip":   # teleport-ledge glow stays
					grey += 1
	check(grey == 0, "the grey prototype meshes are gone")
	var bodies := fm.find_children("*", "StaticBody3D", true, false).size()
	check(bodies >= 30, "collision is still there (%d static bodies)" % bodies)
	check(fm.find_child("TigerStatue", true, false) != null, "the tiger statue stands in the library")
	var statue_cols := FoundryMap.COVER.filter(func(c): return FoundryMap.is_statue_cover(c)).size()
	check(statue_cols == 2, "the statue blocks bullets (plinth + body collision)")
	var space := fm.get_world_3d().direct_space_state
	await get_tree().physics_frame
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0, 2.5, 6), Vector3(0, 2.5, -6)))
	check(not hit.is_empty() and absf(hit.position.z) < 1.5, "a shot through the tiger's body hits it")
	check(FoundryDressing.area_of(-30, -20) == "site_a" and FoundryDressing.WALL["site_a"] == "stucco_terracotta", "A site is terracotta stucco")
	check(FoundryDressing.WALL["site_b"] == "stucco_lavender" and FoundryDressing.FLOOR["courtyard"] == "wood_floor", "B is lavender stucco, mid is the library")
	var hi := FoundryDressing.material("red_brick_03")
	check(hi is ORMMaterial3D and (hi as BaseMaterial3D).normal_enabled, "Medium/High: normal + roughness maps")
	Settings.quality = 0
	var lo := FoundryDressing.material("red_brick_03")
	check(not (lo is ORMMaterial3D), "Low: plain colour textures only (cheaper)")
	Settings.quality = 1
	var sky_ok := false
	for c in fm.get_children():
		if c is WorldEnvironment and (c as WorldEnvironment).environment.sky.sky_material is PanoramaSkyMaterial:
			sky_ok = true
	check(sky_ok, "the sunset sky is used")
	fm.queue_free()


func _banner_tests() -> void:
	section("Kill banner, Leech sight, skyline")
	Settings.button_layout = {}
	var pl: Array = KillBanner.placement()
	check((pl[0] as Vector2).x < 0.55 and (pl[0] as Vector2).y > 0.5, "kill banner defaults to the middle-left of the lower half (your layout)")
	Settings.button_layout = {KillBanner.ID: [0.6, 0.3, 1.4]}
	pl = KillBanner.placement()
	check((pl[0] as Vector2).is_equal_approx(Vector2(0.6, 0.3)) and is_equal_approx(float(pl[1]), 1.4), "its position and size follow the button layout")
	var tc := TouchControls.new()
	add_child(tc)
	tc._process(0.0)
	var kb: TouchControls.TButton = null
	for b in tc.buttons:
		if b.id == KillBanner.ID:
			kb = b
	check(kb != null and not kb.shown, "the banner isn't a tappable button in play")
	tc.edit_mode = true
	tc._process(0.0)
	check(kb.shown, "it shows up in the layout editor so it can be dragged")
	var fl: TouchControls.TButton = null
	for b in tc.buttons:
		if b.id == FpsLine.ID:
			fl = b
	check(fl != null and fl.shown, "the FPS counter is in the layout editor too")
	check(tc._button_at(fl.center) == fl, "and can be grabbed there")
	tc.edit_mode = false
	tc._process(0.0)
	check(not fl.shown and tc._button_at(fl.center) != fl, "in play it doesn't catch touches")
	tc.queue_free()
	Settings.button_layout = {FpsLine.ID: [0.2, 0.9, 1.3]}
	var fp: Array = FpsLine.placement()
	check((fp[0] as Vector2).is_equal_approx(Vector2(0.2, 0.9)) and is_equal_approx(float(fp[1]), 1.3), "the FPS counter goes where you dragged it")
	Settings.button_layout = {}
	check(GameData.weapon("leech").has("reflex"), "Leech has the reflex sight")
	var hh := ModelFactory.weapon_for(GameData.weapon("leech"))
	var sight := hh.find_child("Sight", true, false) as Node3D
	check(sight != null and sight.position.y > 0.06, "aiming goes through the sight window")
	hh.free()
	check(not GameData.weapon("sidekick").has("reflex") and not GameData.weapon("hammer").has("reflex"), "other pistols stay as they were")
	var ring := FoundryProps.skyline_ring()
	check(ring.mesh != null and ring.get_aabb().size.x > 300.0, "skyline backdrop wraps the whole map")
	check((ring.material_override as BaseMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED, "the backdrop is a flat image (cheap, unlit)")
	ring.free()


func _slot_tests() -> void:
	section("Weapon slots, gait")
	var tc := TouchControls.new()
	add_child(tc)
	var ids := tc.buttons.map(func(b): return b.id)
	check(not ids.has("switch"), "the SWAP button is gone")
	check(ids.has("slot_0") and ids.has("slot_1") and ids.has("slot_2"), "primary / secondary / knife buttons instead")
	var s1: TouchControls.TButton = null
	for b in tc.buttons:
		if b.id == "slot_1":
			s1 = b
	PlayerInput.switch_slot = -1
	tc._press(s1)
	check(PlayerInput.consume_switch() == 1, "tapping the secondary slot switches to the pistol")
	await _wait(2)
	check(tc._button_at(s1.center + Vector2(s1.r * 1.1, 0)) == s1, "the slot box is easy to hit (wide tap area)")
	tc.queue_free()
	check(WeaponIcons.generic_kind(GameData.weapon("raptor")) == "rifle" and WeaponIcons.generic_kind(GameData.weapon("sidekick")) == "pistol" \
		and WeaponIcons.generic_kind(GameData.weapon("knife")) == "knife" and WeaponIcons.generic_kind(GameData.weapon("longbow")) == "sniper",
		"each slot shows the right kind of gun (fallback shapes)")
	var seen := {}
	for wid in GameData.weapons:
		var k := WeaponIcons.kind_of(GameData.weapons[wid])
		check(k == wid and WeaponIcons._texture(k) != null, "%s has its own picture" % wid)
		seen[k] = true
	check(seen.size() == GameData.weapons.size(), "every gun's picture is different (%d)" % seen.size())


func _match_tests() -> void:
	section("In a match")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "blaze",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	# Self flash
	m.phase = MatchManager.Phase.COMBAT
	m.world.flash_pop(p.eye_position() + p.look_direction() * 4.0, 2.0, 35.0, p)
	check(p.status.has("blind"), "your own flash blinds you if you look at it")
	p.status.clear()
	m.world.flash_pop(p.eye_position() - p.look_direction() * 4.0, 2.0, 35.0, p)
	check(not p.status.has("blind"), "looking away keeps you safe")
	p.status.clear()
	# Hands on the gun
	var bot: BotCombatant = null
	for b in m.team_bodies(p.team):
		if b is BotCombatant:
			bot = b
			break
	check(bot != null and bot._hold_ik != null, "bots hold their gun with IK")
	if bot and bot._hold_ik:
		# Leaning, flinching, recoil and aiming never carry the head out of its hitbox.
		var hsk := bot._model.find_child("Skeleton3D", true, false) as Skeleton3D
		var hb := hsk.find_bone("Head")
		bot.set_physics_process(false)
		var worst := 0.0
		var ref := Vector3.INF
		for c in [[0.0, Vector2.ZERO], [0.6, Vector2(0.05, 0.05)], [-0.6, Vector2(-0.05, 0.05)], [0.0, Vector2(0.05, -0.05)], [0.5, Vector2(0, -0.05)]]:
			bot._hold_ik.aim_pitch = c[0]
			bot._hold_ik.lean = c[1]
			bot._hold_ik.fire()
			await hsk.skeleton_updated
			await hsk.skeleton_updated
			var hp := hsk.get_bone_global_pose(hb).origin
			if ref == Vector3.INF:
				ref = hp
			worst = maxf(worst, hp.distance_to(ref))
		check(worst < 0.11, "the head stays inside its hitbox while leaning and aiming (moves %.3f m)" % worst)
		bot._hold_ik.aim_pitch = 0.0
		bot._hold_ik.lean = Vector2.ZERO
	if bot:
		bot.set_physics_process(false)
		bot.give_primary("raptor")
		await _wait(6)
		var sk := bot._model.find_child("Skeleton3D", true, false) as Skeleton3D
		await sk.skeleton_updated   # read the pose after the IK step
		var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_r"))).origin
		var lhand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l"))).origin
		var gr := bot._gun.find_child("GripR", true, false) as Node3D
		var gl := bot._gun.find_child("GripL", true, false) as Node3D
		check(gr != null and hand.distance_to(gr.global_position) < 0.16, "right hand is on the rifle grip (%.2f m)" % (hand.distance_to(gr.global_position) if gr else 9.0))
		var on_gun := 9.0
		if gl and gr:
			on_gun = lhand.distance_to(Geometry3D.get_closest_point_to_segment(lhand, gr.global_position, gl.global_position))
		check(on_gun < 0.14, "left hand is on the gun, between grip and handguard (%.2f m)" % on_gun)
		bot.drop_primary()
		bot._build_gun_model(GameData.weapon("sidekick"))
		await _wait(6)
		await sk.skeleton_updated
		hand = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_r"))).origin
		lhand = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("hand_l"))).origin
		check(hand.distance_to(lhand) < 0.2, "pistol: both hands together on the gun (%.2f m apart)" % hand.distance_to(lhand))
		gr = bot._gun.find_child("GripR", true, false) as Node3D
		check(gr != null and hand.distance_to(gr.global_position) < 0.16, "pistol: hand on the grip, not floating")
	# Tap to pick up
	m._spawn_pickup("longbow", p.global_position + p.look_direction() * Vector3(2.5, 0, 2.5))
	await _wait(2)
	var gun_node: Node3D = m._pickups.back().node
	check(gun_node.get_node_or_null("Hint") != null, "dropped guns show TAP TO PICK UP")
	await _wait(2)
	check((gun_node.get_node("Hint") as Label3D).visible, "the hint shows when you're close")
	var eye := p.eye_position()
	check(not m.tap_pickup(p, eye, Vector3.UP), "tapping the sky picks up nothing")
	check(m.tap_pickup(p, eye, (gun_node.global_position - eye).normalized()), "tapping the gun picks it up")
	check(p.loadout().primary == "longbow", "you now hold the Longbow")
	m._spawn_pickup("wasp", p.global_position + p.look_direction() * Vector3(2.0, 0, 2.0))
	await _wait(2)
	var g2: Node3D = m._pickups.back().node
	var n_before := m._pickups.size()
	check(m.tap_pickup(p, eye, (g2.global_position - eye).normalized()), "tap another gun to swap")
	check(p.loadout().primary == "wasp", "you hold the new gun")
	var dropped_op := false
	for e in m._pickups:
		if e.id == "longbow":
			dropped_op = true
	check(dropped_op and m._pickups.size() == n_before, "your old gun is dropped where the new one was")
	# Signal wiring: a tap on screen reaches the match
	var cam := get_viewport().get_camera_3d()
	check(cam != null and ms.touch.tapped.is_connected(ms._on_world_tap), "screen taps are wired to picking up")
	check(ms.touch.weapon_provider.is_valid() and ms.touch.weapon_provider.call() == p.weapons, "slot buttons read your loadout")
	# Infinite ammo is training-only
	Settings.infinite_ammo = true
	check(not p.weapons.infinite_ammo(), "infinite ammo never applies in real matches")
	Settings.infinite_ammo = false
	# Smooth movement: eased acceleration, gait follows speed
	if bot:
		bot.set_physics_process(true)
		bot.velocity = Vector3.ZERO
		var v0 := Vector3(bot.velocity.x, 0, bot.velocity.z).length()
		check(v0 < 0.01, "bot starts from standing")
		bot.set_physics_process(false)
		bot._vel_est = Vector3(0, 0, 0)
		bot._anim_state = "walk"
		bot._vel_est = bot.global_transform.basis.z * -3.0   # walking backwards
		bot._update_gait(0.5)
		check(bot._anim.speed_scale < 0.0, "walking backwards plays the walk cycle in reverse")
		bot._vel_est = -bot.global_transform.basis.x * 3.5     # strafing right
		for i in 20:
			bot._update_gait(0.05)
		check(absf(bot._twist) > 0.3 and is_equal_approx(bot._hold_ik.torso_twist, -bot._twist), "strafing turns the legs, the torso keeps aiming")
		bot._vel_est = bot.global_transform.basis.z * 6.75
		bot._anim_state = "run"
		for i in 20:
			bot._update_gait(0.05)
		check(bot._anim.speed_scale > 1.0 and bot._anim.speed_scale < 1.3, "run cycle speed matches running speed (%.2f)" % bot._anim.speed_scale)
	# Kill banner from real kill events
	var hud = ms.hud
	var foe_team := 1 - p.team
	hud._kb_t = 0.0
	Events.kill.emit({"attacker": p.display_name, "victim": "Bot", "headshot": false, "attacker_id": p.stats.id,
		"attacker_team": p.team, "victim_team": foe_team})
	check(hud._kb_t > 0.0 and not hud._kb_head and hud._kb_count == 1, "killing an enemy shows the skull banner")
	Events.kill.emit({"attacker": p.display_name, "victim": "Bot2", "headshot": true, "attacker_id": p.stats.id,
		"attacker_team": p.team, "victim_team": foe_team})
	check(hud._kb_head and hud._kb_count == 2, "a headshot kill shows the bullet through the skull (2nd kill counted)")
	hud._kb_t = 0.0
	Events.kill.emit({"attacker": "Someone", "victim": "Bot3", "headshot": true, "attacker_id": 9999,
		"attacker_team": p.team, "victim_team": foe_team})
	check(hud._kb_t == 0.0, "other people's kills don't show your banner")
	Events.kill.emit({"attacker": p.display_name, "victim": "Mate", "attacker_id": p.stats.id,
		"attacker_team": p.team, "victim_team": p.team})
	check(hud._kb_t == 0.0, "team kills don't show it")
	m.phase = MatchManager.Phase.BUY


func _head_height(body: Node) -> float:
	for hb in body._hitboxes:
		if hb.zone == "head":
			return (hb.get_child(0) as CollisionShape3D).position.y
	return -1.0


func _crouch_interact_tests() -> void:
	section("Crouching to plant and defuse the Core")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "blaze",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var m: MatchManager = get_tree().current_scene.manager
	var p: Player = m.human
	check(p.height_limit == INF, "matches have no height barrier")
	m.phase = MatchManager.Phase.COMBAT
	m.time_left = 9999.0
	var parked := 0
	for s in m.stats:
		s.has_spike = false
		var other: Node3D = m.bodies[s.id]
		if other != p:
			other.set_physics_process(false)
			other.global_position = Vector3(36.0, 0.05, 30.0 + parked)
			parked += 1
	p.stats.has_spike = true
	m.spike.set_carried(p)        # the Core starts on the floor now: hand it over
	var spot := Vector3(-33.0, 0.05, -17.0)
	p.global_position = spot
	PlayerInput.crouch_held = false
	PlayerInput.interact_held = false
	await _wait(30)
	check(not p.crouched and p.head.position.y > 1.55, "standing before planting")
	PlayerInput.interact_held = true
	await _wait(45)
	check(p.interacting and p.crouched, "planting makes you crouch")
	check(p.head.position.y < 1.2, "the camera drops with it (%.2f m)" % p.head.position.y)
	check(absf(_head_height(p) - 1.11) < 0.03, "and so does your head hitbox (%.2f m)" % _head_height(p))
	check(float(m.plant_progress.get(p.stats.id, 0.0)) > 0.4, "the plant progresses while crouched")
	check(absf(BotCombatant.crouch_drop_of(p) - 0.55) < 0.001, "bots know to aim lower at a crouched player")
	var net_row: Array = m.net_bodies().filter(func(r): return r[0] == p.stats.id)[0]
	check((int(net_row[3]) & MatchManager.STANCE_CROUCH) != 0, "friends see you crouched (network crouch flag)")
	PlayerInput.interact_held = false
	await _wait(30)
	check(not p.crouched and p.head.position.y > 1.55, "letting go stands you back up")
	PlayerInput.crouch_held = true
	PlayerInput.interact_held = true
	await _wait(20)
	PlayerInput.interact_held = false
	await _wait(20)
	check(p.crouched, "if you were holding crouch yourself, you stay crouched")
	PlayerInput.crouch_held = false
	await _wait(20)
	# A bot (stands in for AI bots and friends' bodies on the host) defusing
	var bot: BotCombatant = null
	for s in m.stats:
		if s.team != m.attacking_team() and m.bodies[s.id] is BotCombatant:
			bot = m.bodies[s.id]
			break
	p.stats.has_spike = false
	m.spike.plant_at(spot, "A", 45.0)
	p.global_position = Vector3(-26.0, 0.05, -10.0)
	bot.controller = "remote"
	bot.net_on_floor = true
	bot.global_position = spot + Vector3(1.0, 0.0, 0.0)
	bot.set_physics_process(true)
	bot.wants_interact = false
	await _wait(10)
	var eye_up := bot.eye_position().y - bot.global_position.y
	check(not bot.crouching and absf(_head_height(bot) - 1.66) < 0.01, "bot stands before defusing")
	bot.wants_interact = true
	await _wait(40)
	check(bot.interacting and bot.crouching, "defusing makes a bot or friend crouch")
	check(bot._anim_state == "crouch" and is_equal_approx(bot._model.scale.y, 1.0),
		"with the crouch animation, not squashed")
	check(absf(_head_height(bot) - 1.11) < 0.02, "head hitbox drops (%.2f m)" % _head_height(bot))
	check(eye_up - (bot.eye_position().y - bot.global_position.y) > 0.45, "and its eyes drop too")
	await bot._model.find_child("Skeleton3D", true, false).skeleton_updated
	var sk := bot._model.find_child("Skeleton3D", true, false) as Skeleton3D
	var head_y := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin.y - bot.global_position.y
	check(head_y < 1.25, "the model's head is down with the hitbox (head bone %.2f m)" % head_y)
	bot.net_target(bot.global_position, bot.rotation.y, false, "")
	await _wait(5)
	check(bot.crouching, "a late network update doesn't stand a defuser up")
	check(m.defuse_progress > 0.4, "the defuse progresses while crouched (%.1f s)" % m.defuse_progress)
	bot.wants_interact = false
	await _wait(20)
	check(not bot.crouching and absf(_head_height(bot) - 1.66) < 0.01, "it stands again after letting go")
	m.phase = MatchManager.Phase.BUY


func _intro_tests() -> void:
	section("Opening screen, theme music and app icon")
	check(ProjectSettings.get_setting("application/run/main_scene") == "res://scenes/intro.tscn", "the game opens on the opening screen")
	check(ResourceLoader.exists(str(ProjectSettings.get_setting("application/boot_splash/image"))), "the loading splash uses the artwork")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	for pair in [["main_192x192", 192], ["adaptive_foreground_432x432", 432], ["adaptive_background_432x432", 432]]:
		var path := ""
		for line in presets.split("\n"):
			if line.begins_with("launcher_icons/%s=" % pair[0]):
				path = line.get_slice("=", 1).strip_edges().trim_prefix("\"").trim_suffix("\"")
		var tex: Texture2D = load(path) if path != "" and ResourceLoader.exists(path) else null
		check(tex != null and tex.get_width() == pair[1] and tex.get_height() == pair[1], "Android icon %s is set" % pair[0])
	get_tree().change_scene_to_file("res://scenes/intro.tscn")
	await _wait(20)
	var intro := get_tree().current_scene as Intro
	check(intro != null and Sfx.theme_playing(), "the theme plays on the opening screen")
	var ls := get_tree().root.get_node_or_null("LoadingScreen") as LoadingScreen
	check(ls != null and ls._startup, "the opening screen is a loading screen with a progress bar")
	check(ls != null and ls._video != null and ls._video.is_playing(), "a gameplay video plays behind it")
	check(ResourceLoader.exists("res://audio/sfx/agent_lock.wav") and ResourceLoader.exists("res://audio/sfx/agent_pick.wav") \
		and "agent_lock" in Sfx.ALL, "agent select has its own pick and LOCK IN sounds")
	check(not "round_win" in FileAccess.get_file_as_string("res://scripts/ui/agent_select.gd"), "LOCK IN no longer plays the round-win jingle")
	var t0 := Time.get_ticks_msec()
	var in_menu := func() -> bool:
		var cs := get_tree().current_scene
		return cs != null and cs.has_method("open_agent_select")
	while not in_menu.call() and Time.get_ticks_msec() - t0 < 30000:
		await get_tree().process_frame
	check(in_menu.call(), "it opens the main menu by itself once loaded")
	check(LoadingScreen.warm.size() >= GameData.agent_order.size(), "agents and guns are loaded for the first match (%d files)" % LoadingScreen.warm.size())
	check(LoadingScreen.most_at_once <= 1, "files load one at a time, never all at once (that froze phones at 51%%): %d at once" % LoadingScreen.most_at_once)
	while get_tree().root.get_node_or_null("LoadingScreen") != null and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	check(get_tree().root.get_node_or_null("LoadingScreen") == null, "and lifts after the menu has drawn")
	# Changing your name in Settings shows on the menu at once.
	var menu := get_tree().current_scene
	var was := Settings.player_name
	var set_scr: SettingsScreen = menu.open_settings()
	await _wait(2)
	Settings.player_name = "Tester One"
	set_scr._close()
	await _wait(3)
	check((menu.find_child("PlayerName", true, false) as Label).text == "Tester One", "a new name shows on the menu as soon as Settings closes")
	Settings.player_name = was
	Settings.save_settings()
	menu._refresh_name()
	# "Get everything ready?": asked once per version, never on a computer by itself.
	var kept := Settings.prepared_version
	Settings.prepared_version = ""
	check(not PrepareGame.wanted(), "the prepare question stays off on a computer")
	PrepareGame.forced = true
	check(PrepareGame.wanted(), "a phone that wasn't prepared for this version is asked")
	var closed := [false]
	var ask := PrepareGame.ask(get_tree(), func(): closed[0] = true)
	await _wait(2)
	(ask.find_child("NotNow", true, false) as Button).pressed.emit()
	await _wait(2)
	check(closed[0] and not PrepareGame.wanted() and not is_instance_valid(ask), "NOT NOW closes it and it isn't asked again for this version")
	var setup_was := GameData.match_setup
	var run := PrepareGame.start(get_tree())
	var t1 := Time.get_ticks_msec()
	while is_instance_valid(run) and Time.get_ticks_msec() - t1 < 120000:
		await get_tree().process_frame
	check(not is_instance_valid(run) and in_menu.call() and not PrepareGame.running, "PREPARE goes through both maps and comes back to the menu (%d ms)" % PrepareGame.last_ms)
	check(GameData.match_setup == setup_was and not AudioServer.is_bus_mute(0), "and leaves your match settings and sound as they were")
	PrepareGame.forced = false
	Settings.prepared_version = kept
	Settings.save_settings()
	check(Sfx.theme_playing(), "the theme carries on in the menu")
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await _wait(60)
	check(not Sfx.theme_playing(), "and stops when you leave the menu")
	Sfx.fade_theme(0.05)


func _body_overlays(b: BotCombatant) -> Array:
	var out := []
	for mi in b._model.find_children("*", "MeshInstance3D", true, false):
		if mi.skin != null:
			out.append(mi.material_overlay)
	return out


func _outlined(b: BotCombatant) -> bool:
	var o := _body_overlays(b)
	return not o.is_empty() and o.all(func(m): return m != null)


func _outline_tests() -> void:
	section("Enemy outline")
	var was := Settings.enemy_outline
	Settings.enemy_outline = 1
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "blaze",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var m: MatchManager = get_tree().current_scene.manager
	var p: Player = m.human
	m.phase = MatchManager.Phase.COMBAT
	m.time_left = 9999.0
	m.map.set_barriers(false)
	var foe: BotCombatant = null
	var mate: BotCombatant = null
	var parked := 0
	for s in m.stats:
		var o: Node3D = m.bodies[s.id]
		o.set_physics_process(false)
		if o == p:
			continue
		if s.team != p.team and foe == null:
			foe = o
		elif s.team == p.team and mate == null:
			mate = o
		else:
			o.global_position = Vector3(36.0, 0.05, 30.0 + parked)
			parked += 1
	p.global_position = Vector3(-31.0, 0.05, 32.0)
	foe.global_position = Vector3(-31.0, 0.05, 12.0)
	mate.global_position = Vector3(-33.0, 0.05, 12.0)
	for b in [foe, mate]:
		b.controller = "puppet"
		b.set_physics_process(true)
	await _wait(10)
	check(_outlined(foe), "enemies get the outline")
	check(_body_overlays(mate).all(func(x): return x == null), "teammates don't")
	check(foe._gun != null and foe._gun.find_children("*", "MeshInstance3D", true, false).all(
		func(g): return g.material_overlay == null), "only the body is outlined, not the gun")
	var cam := get_viewport().get_camera_3d()
	var mid := (cam.global_position + foe.global_position + Vector3(0, 1.3, 0)) * 0.5
	var smoke: Node3D = m.world.spawn({"kind": "smoke", "pos": Vector3(mid.x, 0.0, mid.z), "radius": 2.5, "duration": 30.0})
	await _wait(10)
	check(not _outlined(foe), "no outline through a smoke between you")
	smoke.queue_free()
	await _wait(10)
	check(_outlined(foe), "it returns when the smoke is gone")
	smoke = m.world.spawn({"kind": "smoke", "pos": Vector3(foe.global_position.x, 0.0, foe.global_position.z), "radius": 2.5, "duration": 30.0})
	await _wait(10)
	check(not _outlined(foe), "no outline on an enemy standing inside a smoke")
	smoke.queue_free()
	await _wait(10)
	Settings.enemy_outline = 2
	await _wait(5)
	check(_outlined(foe) and (_body_overlays(foe)[0] as ShaderMaterial).get_shader_parameter("colour") == AgentVisuals.OUTLINE_COLORS[2],
		"changing the colour applies straight away")
	Settings.enemy_outline = 0
	await _wait(5)
	check(not _outlined(foe), "it can be turned off")
	Settings.enemy_outline = 3
	Settings.save_settings()
	Settings.enemy_outline = 0
	Settings.load_settings()
	check(Settings.enemy_outline == 3, "the choice is remembered")
	await _wait(5)
	foe.health.take_hit({"amount": 999, "zone": "body"})
	await _wait(10)
	check(not foe.health.alive and not _outlined(foe), "no outline on a dead body")
	Settings.enemy_outline = was
	Settings.save_settings()
	m.phase = MatchManager.Phase.BUY


func _comms_tests() -> void:
	section("Comms wheel: pings and quick chat")
	check(Comms.pick(Vector2(0, -1)) == 0 and Comms.WHEEL[0].id == "enemy", "slide up: ENEMY SPOTTED")
	check(Comms.pick(Vector2(1, 0)) == 2 and Comms.pick(Vector2(0, 1)) == 4 and Comms.pick(Vector2(-0.7, -0.7)) == 7,
		"each direction picks its slice (right WATCH, down ROTATE, up-left NICE ONE)")
	check(Comms.pick(Vector2(0.1, 0.05)) == -1, "letting go in the middle is a plain tap (smart ping)")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "blaze",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	m.phase = MatchManager.Phase.COMBAT
	m.time_left = 9999.0
	m.map.set_barriers(false)
	var foe: BotCombatant = null
	var parked := 0
	for s in m.stats:
		var o: Node3D = m.bodies[s.id]
		o.set_physics_process(false)
		if o == p:
			continue
		if s.team != p.team and foe == null:
			foe = o
		else:
			o.global_position = Vector3(36.0, 0.05, 30.0 + parked)
			parked += 1
	p.global_position = Vector3(-31.0, 0.05, 32.0)
	foe.global_position = Vector3(-31.0, 0.05, 12.0)
	await _wait(5)
	var cbtn = ms.touch.buttons.filter(func(b): return b.id == "comms")
	check(cbtn.size() == 1 and cbtn[0].shown, "a COMMS button sits by the scoreboard button")
	# Tap with an enemy under the crosshair: an ENEMY SPOTTED ping on them, and the team sees them.
	var heard := []
	m.comm_shown.connect(func(id, by): heard.append([id, by]))
	PlayerInput.comms_open = true
	await _wait(2)
	PlayerInput.comms_open = false
	PlayerInput.comms_send = true
	await _wait(3)
	var pg: Array = m.comm_pings.filter(func(x): return x.id == "enemy")
	check(pg.size() == 1 and (pg[0].pos as Vector3).distance_to(foe.global_position) < 1.0, "a tap on an enemy pings ENEMY SPOTTED on them")
	check(m.is_spotted(foe.stats), "the pinged enemy shows on the team's minimap")
	check(Sfx.played.has("comm_enemy"), "with the urgent ping sound")
	# Slide to GOING HERE: a ping where you aim (the floor ahead), not on the enemy.
	p.rotation_degrees.y = 25.0
	await _wait(2)
	PlayerInput.comms_dir = Comms.slice_dir(1)
	PlayerInput.comms_send = true
	await _wait(3)
	var going: Array = m.comm_pings.filter(func(x): return x.id == "going")
	check(going.size() == 1 and (going[0].pos as Vector3).distance_to(p.global_position) > 3.0, "GOING HERE pings the spot you aim at")
	# NEED BACKUP: the two closest bots come, and say so in the chat feed.
	PlayerInput.comms_dir = Comms.slice_dir(3)
	PlayerInput.comms_send = true
	await _wait(3)
	var acks: Array = m.comm_chat.filter(func(c): return c.id == "ok" and c.by != m.human_stats.display_name)
	check(acks.size() == 2, "NEED BACKUP: two bots answer GOT IT (%d)" % acks.size())
	check(m.comm_pings.any(func(x): return x.id == "help" and (x.pos as Vector3).distance_to(p.global_position) < 1.0), "and a ping marks where you are")
	# Quick chat: a line in the feed, no ping.
	var pings_before := m.comm_pings.size()
	PlayerInput.comms_dir = Comms.slice_dir(4)
	PlayerInput.comms_send = true
	await _wait(3)
	check(m.comm_chat.back().id == "rotate" and m.comm_pings.size() == pings_before, "ROTATE is a chat line, not a ping")
	# The wheel draws while held, and pings fade away on their own.
	PlayerInput.comms_open = true
	PlayerInput.comms_dir = Comms.slice_dir(2)
	await _wait(3)
	check(Comms.pick(PlayerInput.comms_dir) == 2, "the wheel follows the finger")
	PlayerInput.comms_open = false
	PlayerInput.comms_dir = Vector2.ZERO
	m.comm_time += Comms.CHAT_LIFE + 1.0     # time passes
	await _wait(3)
	check(m.comm_pings.is_empty() and m.comm_chat.is_empty(), "pings and chat lines expire")
	m.phase = MatchManager.Phase.BUY


func _training_tests() -> void:
	section("Training: infinite ammo, agent list")
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await _wait(20)
	var rs = get_tree().current_scene
	var p: Player = rs.player
	# Facility look: textured panels, gantry, skyline (Medium/High), flat grid on Low.
	var dress: Node = rs.map.find_child("RangeDressing", false, false)
	check(dress != null and int(rs.map.dressing_stats.get("dress_meshes", 0)) >= 4,
		"the range is dressed (%d merged meshes)" % int(rs.map.dressing_stats.get("dress_meshes", 0)))
	if Settings.quality >= 1:
		var fm: Material = RangeDressing.material("floor")
		check(fm is ShaderMaterial and (fm as ShaderMaterial).shader == RangeDressing.FACILITY, "range surfaces use the textured facility shader")
		check(dress.find_child("Skyline", false, false) != null, "a skyline stands beyond the walls")
	if Settings.quality >= 1:
		check(rs.map._crates.size() >= 10 and rs.map.find_child("detail__cover3*", true, false) != null, "range crates and ledges use the match maps' props (%d crates)" % rs.map._crates.size())
	# Bullet impacts know what they hit, and the pools never grow past their caps.
	var crate: Array = rs.map._crates[0]
	check(FoundryCover.surface_at(crate[0] + Vector3(0, 0, crate[1].z * 0.5)) == "wood", "a crate is wood")
	check(FoundryCover.surface_at(Vector3(RangeMap.LEDGES[0][0], 1.4, RangeMap.LEDGES[0][1] + 1.5)) == "metal", "a teleport ledge is metal")
	check(FoundryCover.surface_at(Vector3(0, 3, 24.5)) == "stone", "an outer wall is stone")
	for k in 60:
		for sf in ["stone", "wood", "metal"]:
			EffectsPool.of(rs).impact(Vector3(0, 1, 0), Vector3.UP, sf)
	var fxp := EffectsPool.of(rs)
	check(fxp._holes.size() <= EffectsPool.HOLES and fxp._sparks.size() <= EffectsPool.SPARKS and fxp._pops.size() <= EffectsPool.POPS
		and fxp._flashes.size() <= EffectsPool.POPS + 8, "180 impacts reuse the same nodes (%d holes, %d pops)" % [fxp._holes.size(), fxp._pops.size()])
	check(RangeDressing.material("") == null, "unknown surface ids keep the flat material")
	# Height barrier: chain Highglide as fast as you like, you never get above it.
	var start := p.global_position
	var highest := 0.0
	var glide := float(GameData.agent("aria").abilities.Q.params.velocity)
	for i in 150:
		if i % 12 == 0 and i < 96:
			p.apply_impulse("up", Vector3.UP * glide, 0.0)
		await get_tree().physics_frame
		highest = maxf(highest, p.global_position.y)
	check(highest > 3.6 and highest <= RangeMap.HEIGHT_LIMIT + 0.02,
		"chained Highglides stop at the height barrier (reached %.2f m)" % highest)
	check(RangeMap.HEIGHT_LIMIT + GameData.p("eye_height", 1.62) < 6.0, "your eyes stay below the 6 m outer walls")
	check(RangeMap.HEIGHT_LIMIT > 3.1 + 0.72, "and you can still jump on top of the 3.1 m platform")
	await _wait(60)
	check(p.global_position.y < 0.2, "you fall back down normally")
	p.global_position = start
	Settings.infinite_ammo = true
	check(p.weapons.infinite_ammo(), "infinite ammo works in training")
	p.weapons.refill_mags()
	var st: WeaponState = p.weapons.state()
	var before := st.ammo
	for i in 5:
		p.weapons._fire(st)
	check(st.ammo == before, "shooting doesn't use bullets (%d -> %d)" % [before, st.ammo])
	check(not st.can_reload(), "and there's nothing to reload")
	Settings.infinite_ammo = false
	p.weapons._fire(st)
	check(st.ammo == before - 1, "turning it off makes shots count again")
	var menu = rs.menu
	var tab: Control = menu._build_agents()
	var rows := tab.find_children("*", "Button", true, false)
	check(rows.size() == GameData.agent_order.size(), "agents are a simple list, one row each (%d)" % rows.size())
	tab.free()



func _aim_tests() -> void:
	section("Default layout, jump cancels aim, pistol iron sights, wall hologram")
	Settings.button_layout = {}
	var tc := TouchControls.new()
	add_child(tc)
	var by := {}
	for b in tc.buttons:
		by[b.id] = b
	check(by["fire"].default_anchor.is_equal_approx(Vector2(0.888, 0.79)), "big FIRE defaults to bottom right")
	check(by["ads"].default_anchor.is_equal_approx(Vector2(0.875, 0.475)) and by["jump"].default_anchor.is_equal_approx(Vector2(0.956, 0.658)), "AIM and JUMP default to the right edge")
	check(by["slot_0"].default_anchor.is_equal_approx(Vector2(0.40, 0.90)) and by["slot_1"].default_anchor.is_equal_approx(Vector2(0.50, 0.90)), "primary / secondary boxes default to the bottom centre")
	check(by["slot_2"].default_anchor.y < 0.25 and by["slot_2"].default_anchor.x > 0.85, "knife slot defaults to the top right")
	check(by["ab_C"].default_anchor.y > 0.7 and by["ab_X"].default_anchor.x < 0.7, "abilities sit in an arc along the bottom")
	check(by[KillBanner.ID].default_anchor.is_equal_approx(Vector2(0.507, 0.58)), "kill banner default is centre-left of middle")
	# Jump while aiming leaves the scope; jump while crouched stands you up.
	PlayerInput.ads_active = true
	PlayerInput.crouch_held = true
	tc._press(by["jump"])
	check(not PlayerInput.ads_active, "jumping scopes you out")
	check(not tc._is_toggled(by["crouch"]) and not PlayerInput.crouch_held, "jumping while crouched makes you stand")
	check(PlayerInput.jump_requested, "and the jump still happens")
	PlayerInput.jump_requested = false
	tc.queue_free()

	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await _wait(20)
	var rs = get_tree().current_scene
	var p: Player = rs.player
	p.weapons.equip(1, true)
	await _wait(5)
	PlayerInput.ads_active = true
	await _wait(40)
	check(p.weapons.is_iron_view(), "aiming a pistol looks over its iron sights")
	for slot in [1, 0]:
		p.weapons.equip(slot, true)
		PlayerInput.ads_active = true
		await _wait(60)
		var held: Node3D = p.weapons._models[p.weapons.state().def["id"]]
		check(held.visible and p.weapons.arms.visible, "%s stays in your hands while you aim" % p.weapons.state().def.name)
		var seen_at := p.camera.unproject_position((held.find_child("Sight", true, false) as Node3D).global_position)
		check(seen_at.distance_to(p.aim_screen_point()) < 8.0, "...and its sight sits on the aim point (%.1f px off)" % seen_at.distance_to(p.aim_screen_point()))
	p.weapons.equip(1, true)
	PlayerInput.ads_active = false
	await _wait(40)
	check(not p.weapons.is_iron_view(), "lowering the gun returns to the normal view")
	p.weapons.equip(0, true)
	PlayerInput.ads_active = true
	await _wait(40)
	check(not p.weapons.is_iron_view(), "rifles keep their reflex sight, not the iron view")
	PlayerInput.ads_active = false

	# (The wall hologram went away with Shifa's wall: her C is now the map-placed Blight Field.)
	check(str(GameData.agent("shifa").abilities.C.type) == "blight", "Shifa's C is the Blight Field now")


func _mobile_tests() -> void:
	section("Mobile helpers: quick buy, footstep markers, aim assist, killer info")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	var bm: BuyMenu = ms.buy_menu
	var st := m.human_stats
	# Quick buy presets: nothing is set until the player defines it in Settings.
	check(m.phase == MatchManager.Phase.BUY, "round starts in the buy phase")
	Settings.buy_presets = {}
	bm._refresh_quick()
	check(not BuyPresets.is_set("full") and bm._quick_buttons["full"].text.contains("SET FULL PRESET FIRST"), "unset preset buttons say to set a preset first")
	st.credits = 4500
	var none_bought := BuyPresets.run(m, "full")
	check(none_bought.is_empty() and st.credits == 4500, "an unset preset buys nothing")
	BuyPresets.set_field("full", "gun", "raptor")
	BuyPresets.set_field("full", "shield", "heavy")
	BuyPresets.set_field("full", "abil", 1, "C")
	check(BuyPresets.is_set("full") and BuyPresets.get_preset("full").gun == "raptor", "choosing options in settings saves the preset")
	bm._refresh_quick()
	check(bm._quick_buttons["full"].text == "QUICK: FULL", "the button becomes a quick-buy once it is set")
	var got := bm.quick_buy("full")
	check(st.primary == "raptor" and st.armor == 50, "FULL buys what you set: %s, shield %d" % [st.primary, st.armor])
	check(int(st.kit.charges.get("C", 0)) >= 1, "and the ability charge you asked for")
	check(st.credits < 4500 - 2900 - 1000 + 1, "and spends the credits (%d left, bought %s)" % [st.credits, str(got)])
	var gun_before := st.primary
	st.credits = 100
	BuyPresets.set_field("half", "gun", "wasp")
	bm.quick_buy("half")
	check(st.primary == gun_before and st.credits == 100, "with too little money it doesn't buy what it can't afford")
	check(BuyPresets.get_preset("eco").gun == "" and not BuyPresets.is_set("eco"), "other tiers stay unset")
	BuyPresets.set_field("eco", "side", "hush")
	m.human_sell("weapon", "primary")
	st.credits = 700
	bm.quick_buy("eco")
	check(st.sidearm == "hush", "SAVE buys the pistol you chose (%s)" % st.sidearm)
	BuyPresets.clear("eco")
	check(not BuyPresets.is_set("eco"), "CLEAR un-sets a preset")
	Settings.buy_presets = {}
	# Aim assist
	m.phase = MatchManager.Phase.COMBAT
	Settings.aim_assist = 1
	check(p._assist_factor() == 1.0, "no enemy under the crosshair: no slowdown")
	var foe: BotCombatant = null
	for b in m.bodies.values():
		if b is BotCombatant and b.team != p.team:
			foe = b
			break
	check(foe != null, "found an enemy bot")
	if foe:
		foe.set_physics_process(false)
		p.global_position = Vector3(0, 0.1, 20)
		p.rotation.y = 0.0
		p.head.rotation.x = 0.0
		foe.global_position = p.global_position + p.aim_direction() * 12.0
		foe.global_position.y = 0.1
		await _wait(3)
		var f1 := p._assist_factor()
		check(f1 < 1.0, "swipe slows when the crosshair is on an enemy (x%.2f)" % f1)
		Settings.aim_assist = 2
		check(p._assist_factor() < f1, "High slows it more")
		Settings.aim_assist = 0
		check(p._assist_factor() == 1.0, "Off does nothing")
		Settings.aim_assist = 1
		p.rotation.y = PI * 0.5
		check(p._assist_factor() == 1.0, "looking away from the enemy: no slowdown")
		p.rotation.y = 0.0
		# Footstep markers draw (no errors) and only for running enemies
		foe.velocity = Vector3(0, 0, 6.0)
		check(foe.horizontal_speed() > 4.8, "a running enemy counts as audible")
		# Killer info: an enemy kills you
		m.human_killer = {}
		p.health.take_hit({"amount": 500, "zone": "head", "attacker": foe.display_name, "attacker_node": foe, "weapon": "Raptor"})
		await _wait(3)
		check(m.human_killer.get("name", "") == foe.display_name and bool(m.human_killer.get("headshot", false)), "dying records who killed you (%s)" % str(m.human_killer.get("name", "")))
		check(int(m.human_killer.get("hp", -1)) == int(foe.health.health), "and their remaining health (%d)" % int(m.human_killer.get("hp", -1)))
	check(Settings.aim_assist == 1 and Settings.footstep_hints, "new settings have sensible defaults (assist Low, footstep markers on)")


func _select_tests() -> void:
	section("Agent select / inspect / lock in")
	var host := Control.new()
	add_child(host)
	var picked := []
	var sel := AgentSelect.open(host, {"current": "aria", "taken": func(id: String) -> String: return "Piyush" if id == "aria" else "",
		"on_lock": func(id: String): picked.append(id), "mates": func() -> Array: return ["Piyush  -  Aria"]})
	await _wait(3)
	check(sel._sel != "aria" and sel._sel != "", "a taken agent is never preselected (%s)" % sel._sel)
	check((sel._tiles["aria"] as Button).disabled, "taken agents are disabled in the grid")
	var crossed := false
	for c in (sel._tiles["aria"] as Button).get_children():
		if c is TakenCross:
			crossed = true
	check(crossed, "and crossed out")
	sel.select("aria")
	check(sel._sel != "aria", "tapping a taken agent does nothing")
	var free := ""
	for id in GameData.agent_order:
		if id != "aria":
			free = id
			break
	sel.select(free)
	check(sel._sel == free and sel._name_lbl.text == str(GameData.agent(free).name).to_upper(), "selecting previews the agent (%s)" % sel._name_lbl.text)
	check(picked.is_empty(), "previewing doesn't lock in")
	var ab: Dictionary = GameData.agent(free).abilities.Q
	sel._show_ability("Q")
	check(sel._ab_name.text.contains(str(ab.name).to_upper()) and sel._ab_desc.text == str(ab.description), "tapping an ability shows its name and description")
	check(sel._stage.solo and sel._stage._slots.get_child_count() == 1, "one big agent stands in the middle")
	var yaw0: float = sel._stage.inspect_yaw
	sel._stage.drag(40.0)
	check(sel._stage.inspect_yaw > yaw0, "dragging turns the agent")
	sel._set_filter("Assault")
	var vis := 0
	for id in sel._tiles:
		if (sel._tiles[id] as Button).visible:
			vis += 1
			check(GameData.agent(id).role == "Assault", "role filter shows only duelists")
	check(vis >= 1, "role filter keeps matching agents (%d)" % vis)
	check(sel._squad_lbl.text.contains("Piyush"), "teammates' picks are listed")
	sel.lock()
	check(picked == [free], "LOCK IN hands the chosen agent to the caller (%s)" % str(picked))
	check(sel.lock_stamp != null, "lock-in plays the LOCKED IN animation")
	var other := ""
	for id in GameData.agent_order:
		if id != "aria" and id != free:
			other = id
			break
	sel.select(other)
	sel.lock()
	check(sel._sel == free and picked == [free], "after LOCK IN, tapping another agent changes nothing (still %s)" % sel._sel)
	check(sel._lock_btn.disabled and sel.find_child("LockBlocker", false, false) != null, "the screen ignores taps while the voice line plays")
	await _wait(int((maxf(1.8, AgentVoice.length(free) + 0.55) + 0.4) * 60.0))   # the voice line plays out first
	check(not is_instance_valid(sel) or sel.is_queued_for_deletion(), "the screen closes after locking in")
	host.queue_free()


func _skin_tests() -> void:
	section("Gun skins (Armory)")
	var saved: Dictionary = Settings.gun_skins.duplicate()
	var q := Settings.quality
	Settings.quality = 2
	Settings.gun_skins = {}
	Crates.path = "user://crates_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Crates.path))
	Crates.load_file()
	var guns := GunSkins.guns()
	check("kestrel" in guns and "sidekick" in guns and not ("knife" in guns), "every gun and sidearm is skinnable, not the knife (%d)" % guns.size())
	check(GunSkins.ORDER.size() == GunSkins.FINISHES.size() and GunSkins.ORDER.size() >= 6, "%d finishes" % GunSkins.ORDER.size())
	Settings.gun_skins.erase("rhino")
	Settings.gun_skins.erase("kestrel")
	check(GunSkins.selected("rhino") == "graphite" and GunSkins.selected("kestrel") == "stock", "the Rhino starts graphite, others stock")
	# Two Kestrels: one stock, one ember. The ember one must not repaint the stock one (no shared material).
	var a := ModelFactory.weapon_for(GameData.weapon("kestrel"))
	var b := ModelFactory.weapon_for(GameData.weapon("kestrel"))
	ViewmodelLook.apply(a, "kestrel", "stock")
	ViewmodelLook.apply(b, "kestrel", "ember")
	var mix_of := func(n: Node) -> float:
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m: Material = (mi as MeshInstance3D).get_surface_override_material(0)
			if m is ShaderMaterial:
				var v = (m as ShaderMaterial).get_shader_parameter("skin_mix")
				return float(v) if v != null else 0.0
		return -1.0
	check(is_equal_approx(mix_of.call(b), 0.92), "the Ember finish repaints the gun (skin_mix %.2f)" % mix_of.call(b))
	check(mix_of.call(a) <= 0.0, "a stock gun stays stock next to it (%.2f)" % mix_of.call(a))
	a.free()
	b.free()
	# The Armory screen
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var mm: Node = get_tree().current_scene
	var btn: Node = mm.find_child("SkinsButton", true, false) if mm else null
	check(btn != null, "main menu has an ARMORY button")
	var panel := SkinsPanel.open(get_tree().root, "kestrel")
	await _wait(3)
	check(panel.find_child("Gun_rhino", true, false) != null and panel.find_child("Finish_marine", true, false) != null,
		"the Armory lists guns and finishes")
	check(panel.find_child("Gun", true, false) != null, "the gun turns on the preview stage")
	panel.pick_finish("marine")
	check(GunSkins.selected("kestrel") == "stock" and panel.find_child("ToShop", true, false).visible, "a locked finish is only shown, with the way to the shop")
	Crates.grant("kestrel", "marine")
	panel.pick_finish("marine")
	check(not Crates.owns("raptor", "marine"), "a skin belongs to one gun")
	check(GunSkins.selected("kestrel") == "marine" and Settings.gun_skins.get("kestrel") == "marine", "tapping a finish equips it")
	var cfg := ConfigFile.new()
	cfg.load(Settings.PATH)
	check(str((cfg.get_value("skins", "guns", {}) as Dictionary).get("kestrel", "")) == "marine", "and it is saved")
	panel.show_gun("rhino")
	await _wait(2)
	check(panel.gun_id == "rhino" and panel._viewing == "graphite", "switching gun shows its own equipped finish")
	panel.queue_free()
	await _wait(2)
	Settings.gun_skins = saved
	Settings.save_settings()
	Settings.quality = q
	Crates.path = Crates.PATH
	Crates.load_file()


func _crate_tests() -> void:
	section("Skin crates (SHOP)")
	var saved: Dictionary = Settings.gun_skins.duplicate()
	Settings.gun_skins = {"raptor": "marine", "rhino": "graphite"}
	Career.path = "user://career_test.json"
	Career.reset()
	Crates.path = "user://crates_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Crates.path))
	Crates.load_file()
	check(Crates.owns("raptor", "marine") and not Crates.owns("kestrel", "marine"), "a finish you already used stays yours")
	check(Crates.coins() == Crates.WELCOME_COINS, "you start with %d Core Bits" % Crates.WELCOME_COINS)
	Career.data().xp = 700
	check(Crates.coins() == 1700 and Crates.coins() == 1700, "XP pays out as Core Bits, once")
	Career.reset()
	check(Crates.coins() == 1700, "resetting your Career keeps the Core Bits")
	# What each crate can drop: its own rarity and the ones below
	var allowed := {"common": ["common"], "rare": ["common", "rare"], "epic": ["common", "rare", "epic"], "legendary": Crates.TIERS}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for id in Crates.TIERS:
		var total := 0
		for t in Crates.CRATES[id].odds:
			total += int(Crates.CRATES[id].odds[t])
		var seen := {}
		var ok := true
		for i in 300:
			Crates._d.owned = {}
			Crates._d.coins = 5000
			var g := Crates.open(id, rng)
			seen[g.tier] = int(seen.get(g.tier, 0)) + 1
			var n := 0
			for gun in Crates._d.owned:
				n += (Crates._d.owned[gun] as Array).size()
			ok = ok and n == 1 and GunSkins.rarity(g.finish) == g.tier and Crates._d.coins == 5000 - int(Crates.CRATES[id].price)
		var keys: Array = seen.keys()
		keys.sort()
		var want: Array = allowed[id].duplicate()
		want.sort()
		check(total == 100 and keys == want, "%s crate drops %s" % [id, seen])
		check(ok, "%s crate: one skin for one gun, paid once" % id)
	# No duplicates, and a finished collection can't be bought again
	Crates._d.owned = {}
	Crates._d.coins = 1000000
	var commons := Crates.missing("common").size()
	for i in commons:
		Crates.open("common", rng)
	check(commons == GunSkins.guns().size() * 2 and Crates.missing("common").is_empty(), "%d common crates give %d different skins" % [commons, commons])
	check(not Crates.can_open("common") and Crates.open("common").is_empty(), "nothing left: the crate can't be bought")
	check(is_equal_approx(float(Crates.odds("rare").get("rare", 0)), 100.0), "a finished rarity gives its share to the others")
	Crates._d.coins = 10
	check(Crates.open("epic").is_empty() and Crates._d.coins == 10, "too few Core Bits: nothing happens")
	# The screen
	Crates._d.coins = 3500
	Crates.save_file()
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var mm: Node = get_tree().current_scene
	check(mm.find_child("ShopIcon", true, false) != null, "the lobby header has a SHOP button with its icon")
	var shop: ShopPanel = mm.open_shop()
	await _wait(3)
	shop.show_crate("legendary")
	check(shop.find_child("Odds_legendary", true, false) != null and shop.find_child("Odds_common", true, false) != null, "the crate shows its chances")
	check(" CB" in (shop.find_child("OpenButton", true, false) as Button).text, "prices are in CB (Core Bits)")
	shop.open_crate()
	shop.open_crate()                                  # a second tap while it opens
	check(int(Crates._d.coins) == 0, "a double tap pays once")
	await _wait(220)
	check(not shop.drop.is_empty() and shop.find_child("DropGun", true, false) != null, "the gun comes out (%s)" % shop.drop)
	var got: Dictionary = shop.drop
	(shop.find_child("EquipButton", true, false) as Button).pressed.emit()
	check(GunSkins.selected(got.gun) == got.finish, "EQUIP puts it on")
	shop.queue_free()
	await _wait(3)
	Settings.gun_skins = saved
	Settings.save_settings()
	Career.path = Career.PATH
	Career.load_file()
	Crates.path = Crates.PATH
	Crates.load_file()


func _living_skin_tests() -> void:
	section("Epic and legendary skins")
	var saved: Dictionary = Settings.gun_skins.duplicate()
	var q := Settings.quality
	Settings.quality = 2
	Crates.path = "user://crates_test.json"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Crates.path))
	Crates.load_file()
	var fancy := []
	var banners := []
	var sounds := {}
	var styles := {}
	for f in GunSkins.ORDER:
		var d: Dictionary = GunSkins.FINISHES[f]
		if GunSkins.rarity(f) in ["epic", "legendary"]:
			fancy.append(f)
			sounds[d.get("kill_sound", "")] = ResourceLoader.exists("res://audio/sfx/%s.wav" % d.get("kill_sound", ""))
			styles[d.get("move", "")] = true
			if d.has("banner"):
				banners.append(d.banner)
	check(fancy.size() == 7 and sounds.size() == 7 and not (false in sounds.values()), "%d epic and legendary skins, each with its own kill sound" % fancy.size())
	var pics := true
	for b in banners:
		pics = pics and KillBanner.SKINS.has(b) and ResourceLoader.exists("res://assets/icons/kills/ring_%s.png" % b) and ResourceLoader.exists("res://assets/icons/kills/core_%s.png" % b)
	check(banners.size() == 7 and pics, "each has its own kill banner: %s" % [banners])
	check(GunSkins.rarity("ember") == "" and GunSkins.rarity("gilded") == "", "the older finishes are free again")
	var clean := styles.size() == 7
	for m in styles:
		for e in [SkinFx.equip_pose(m, 0.0), SkinFx.equip_pose(m, 1.0), SkinFx.reload_pose(m, 0.0), SkinFx.reload_pose(m, 1.0)]:
			if (e[0] as Vector3).length() > 0.002 or (e[1] as Vector3).length() > 0.2:
				clean = false
				print("  pose off zero: ", m, " ", e)
		clean = clean and (SkinFx.equip_pose(m, 0.35)[1] as Vector3).length() > 1.0
	check(clean, "7 ways to draw and reload a gun, all starting and ending at the normal pose")
	# Effects go on every gun, not on plain skins and not on Low
	var n := 0
	for g in GunSkins.guns():
		for f in fancy:
			var m := ModelFactory.weapon_for(GameData.weapon(g))
			ViewmodelLook.apply(m, g, f)
			if SkinFx.attach(m, g, f) != null:
				n += 1
			m.free()
	check(n == GunSkins.guns().size() * 7, "effects fit all guns (%d)" % n)
	var plain := ModelFactory.weapon_for(GameData.weapon("raptor"))
	check(SkinFx.attach(plain, "raptor", "marine") == null, "other skins have none")
	Settings.quality = 0
	check(SkinFx.attach(plain, "raptor", "galaxy") == null, "and none on Low graphics")
	Settings.quality = 2
	plain.free()
	# In Training: the kill sound, the banner and the surge follow the gun that made the kill
	for g in [["raptor", "nightmare_tangle"], ["sidekick", "neon_circuit"]]:
		Crates.grant(g[0], g[1])
	Settings.gun_skins = {"raptor": "nightmare_tangle", "sidekick": "neon_circuit"}
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await _wait(40)
	var rm: Node = get_tree().current_scene
	var w: WeaponController = rm.player.weapons
	var hud = rm.hud
	var bot: TrainingBot = null
	for b in get_tree().get_nodes_in_group("assist_targets"):
		if b is TrainingBot:
			bot = b
			break
	var kill := func(gun: String) -> void:
		w.equip(0 if gun == "raptor" else 1, true)
		var hb: Hitbox = bot.find_children("*", "Hitbox", true, false)[0]
		w._apply_hit(w.state(), {"hitbox": hb, "amount": 9999, "zone": "body", "penetrated": false, "pellets": 1,
			"res": {"distance": 5.0, "position": bot.global_position, "normal": Vector3.UP}})
	var before := int(Sfx.counts.get("kill_nightmare", 0))
	kill.call("raptor")
	await _wait(2)
	check(int(Sfx.counts.get("kill_nightmare", 0)) == before + 1 and hud._kb_skin == "nightmare", "a Nightmare Tangle kill: its sound and its banner (%s)" % hud._kb_skin)
	check(w._skin_fx["raptor"]._surge > 0.5, "and the gun's glow surges")
	await _wait(300)
	before = int(Sfx.counts.get("kill_neon", 0))
	kill.call("sidekick")
	await _wait(2)
	check(int(Sfx.counts.get("kill_neon", 0)) == before + 1 and hud._kb_t > 0.0 and hud._kb_skin == "neon", "a Neon Circuit kill: its own sound and banner")
	check(GunSkins.kill_look("falcon").banner == "" and GunSkins.kill_look("falcon").sound == "kill_confirm", "a plain gun keeps the normal badge and sound")
	w.equip(0, true)
	w.ads = true
	w._ads_blend = 1.0
	w._animate(0.001, w.state())
	check(not w._skin_fx["raptor"].visible, "no smoke in front of the sight while aiming")
	Settings.gun_skins = saved
	Settings.save_settings()
	Settings.quality = q
	Crates.path = Crates.PATH
	Crates.load_file()


func _lobby_flow_tests() -> void:
	section("Lobby: nobody on the stage; a mode opens agent select; LOCK IN starts the match")
	Settings.tutorial_done = true
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var mm = get_tree().current_scene
	check(mm._agent == "", "no agent picked when the lobby opens")
	var holo: Node = mm._stage.find_child("Hologram", true, false)
	var bodies: Array = mm._stage.find_children("Skeleton3D", "Skeleton3D", true, false)
	check(holo != null and bodies.is_empty(), "empty pads with a hologram, no agents standing")
	check(mm._stage.find_child("NeonSign", true, false) != null and mm._stage.find_child("Showcase", true, false) != null
		and mm._stage.find_child("Embers", true, false) != null, "the plaza has the neon sign, the gun showcase and embers")
	check(mm.find_child("ModeCards", true, false) != null and mm.find_child("Mode_blitz", true, false) != null, "mode cards (Swiftplay, Standard, Blitz, Deathmatch, Basics)")
	var tabs := []
	var y := {}
	for n in ["PlayTab", "FriendsButton", "TrainingButton", "SkinsButton", "AgentsButton", "CareerButton", "SettingsButton"]:
		var b := mm.find_child(n, true, false) as Button
		tabs.append(b != null and b.is_visible_in_tree())
		if b:
			y[roundi(b.global_position.y + b.size.y * 0.5)] = true
	check(not (false in tabs) and y.size() == 1, "the header has every button, in one line")
	check(not mm._picker.visible, "the mode picker is closed until you tap the mode")
	mm.find_child("ChangeMode", true, false).pressed.emit()
	check(mm._picker.visible, "tapping the mode on the play card opens it")
	mm.find_child("Mode_basics", true, false).pressed.emit()
	check(mm._mode == "basics" and mm.find_child("CardTitle", true, false).text == "BASICS", "BASICS (how to play) is one of the modes")
	mm.select_mode("standard")
	mm.find_child("PickerDone", true, false).pressed.emit()
	check(not mm._picker.visible and Settings.play_choice.mode == "standard", "SELECT closes it, and your choice is remembered")
	var browse: AgentSelect = mm.open_agent_select()
	await _wait(3)
	check(not browse._lock_btn.visible, "AGENTS button: look only, no LOCK IN")
	browse.lock()
	check(mm._agent == "", "and nothing gets picked from there")
	browse._close()
	await _wait(10)
	var sel: AgentSelect = mm.pick_mode("blitz")
	await _wait(3)
	check(mm._mode == "blitz" and sel.find_child("ModeTitle", true, false) != null, "tapping BLITZ opens agent select with the mode on top")
	sel.select("tremor")
	sel.lock()
	check(mm._agent == "tremor", "LOCK IN picks the agent")
	var t0 := Time.get_ticks_msec()
	while get_tree().current_scene == mm and Time.get_ticks_msec() - t0 < 12000:
		await get_tree().process_frame
	check(GameData.match_setup.get("mode") == "blitz" and GameData.match_setup.get("agent") == "tremor",
		"after the lock-in the match starts with that mode and agent")
	while not (get_tree().current_scene is Node and get_tree().current_scene.get("manager") != null) and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	await _wait(5)
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await _wait(30)
	var rm = get_tree().current_scene
	check(rm.player != null and str(rm.player.kit.agent.get("id", "")) == "aria" and rm.find_children("*", "AgentSelect", true, false).is_empty(),
		"Training starts as Aria, no agent select")


func _crosshair_tests() -> void:
	section("Crosshair styles and colour-blind enemy colour")
	var keep := [Settings.crosshair_style, Settings.crosshair_color, Settings.crosshair_size, Settings.crosshair_thickness,
		Settings.crosshair_gap, Settings.crosshair_outline, Settings.crosshair_dot, Settings.enemy_outline]
	var host := Control.new()
	add_child(host)
	var s := SettingsScreen.open(host, "Crosshair")
	await _wait(2)
	var tabs: TabContainer = s.find_children("*", "TabContainer", true, false)[0]
	check(tabs.get_tab_title(tabs.current_tab) == "Crosshair", "Settings opens on the Crosshair tab")
	check(s.find_child("CrosshairPreview", true, false) != null, "the Crosshair tab has a live preview")
	var dot: Button = s.find_child("Style_2", true, false)
	var yellow: Button = s.find_child("Colour_2", true, false)
	check(dot != null and yellow != null, "style and colour buttons are there")
	if dot and yellow:
		dot.emit_signal("pressed")
		yellow.emit_signal("pressed")
		check(Settings.crosshair_style == 2 and Settings.crosshair_color == 2, "tapping Dot and Yellow sets them")
	# Every style draws (the preview canvas) without errors, with and without outline and dot.
	for st in 4:
		for flags in 4:
			Settings.crosshair_style = st
			Settings.crosshair_outline = flags & 1 == 1
			Settings.crosshair_dot = flags & 2 == 2
			await _wait(1)
	check(Crosshair.color() == Crosshair.COLORS[Settings.crosshair_color], "crosshair colour comes from the setting")
	Settings.crosshair_style = 3
	Settings.crosshair_color = 4
	Settings.crosshair_gap = 9.0
	Settings.crosshair_outline = false
	Settings.save_settings()
	Settings.crosshair_style = 0
	Settings.crosshair_color = 0
	Settings.crosshair_gap = 4.0
	Settings.crosshair_outline = true
	Settings.load_settings()
	check(Settings.crosshair_style == 3 and Settings.crosshair_color == 4 and is_equal_approx(Settings.crosshair_gap, 9.0)
		and not Settings.crosshair_outline, "crosshair settings are saved and loaded")
	Settings.enemy_outline = 0
	check(AgentVisuals.enemy_ui_color() == AgentVisuals.ENEMY_UI_DEFAULT, "enemy map dots are red with the outline off")
	Settings.enemy_outline = 2
	var c := AgentVisuals.enemy_ui_color()
	check(c.r > 0.9 and c.g > 0.85 and c.b < 0.4, "with the yellow outline the enemy map dots turn yellow too")
	Settings.enemy_outline = 3
	check(AgentVisuals.enemy_ui_color().b > 0.9, "and purple with the purple outline")
	s._close()
	host.queue_free()
	Settings.crosshair_style = keep[0]
	Settings.crosshair_color = keep[1]
	Settings.crosshair_size = keep[2]
	Settings.crosshair_thickness = keep[3]
	Settings.crosshair_gap = keep[4]
	Settings.crosshair_outline = keep[5]
	Settings.crosshair_dot = keep[6]
	Settings.enemy_outline = keep[7]
	Settings.save_settings()
	await _wait(1)


func _career_tests() -> void:
	section("Career: stats, XP, levels, achievements")
	Career.path = "user://career_test.json"
	Career.reset()
	check(Career.level_info(0) == [1, 0, 500] and Career.level_info(500) == [2, 0, 600] and Career.level_info(1150)[0] == 3,
		"levels: 500 XP to level 2, then 100 more for each level")
	check(Career.title_for(1) == "Recruit" and Career.title_for(12) == "Veteran" and Career.title_for(60) == "Legend", "level titles")
	var m := {"mode": "swiftplay", "map": "monsoon", "agent": "blaze", "ffa": false, "result": "W", "rounds": 7,
		"rounds_won": 7, "kills": 18, "deaths": 4, "assists": 3, "damage": 2400, "score": 3300, "first_bloods": 2,
		"plants": 1, "defuses": 0, "mvp": true, "seconds": 600, "score_text": "5-0",
		"tracker": {"weapons": {"Boar": [6, 2], "Raptor": [12, 7]}, "hits": 50, "head_hits": 20, "triples": 2, "aces": 1, "knife_kills": 0}}
	var r := Career.record_match(m)
	var d := Career.data()
	check(r.xp == Career.xp_for(m) and r.xp > 600 and r.level_after == 2, "a big win earns its XP and a level (+%d XP)" % r.xp)
	check(int(d.matches) == 1 and int(d.wins) == 1 and int(d.kills) == 18 and int(d.hs_kills) == 9 and int(d.aces) == 1,
		"totals add up")
	check(int(d.agents.blaze.kills) == 18 and int(d.maps.monsoon.wins) == 1 and int(d.weapons.Raptor.hs) == 7, "per agent, map and gun")
	check(d.history.size() == 1 and d.history[0].result == "W" and int(d.history[0].acs) == 3300 / 7, "the match is in the history with its ACS")
	for a in ["first_win", "ace", "triple", "mvp", "flawless"]:
		check(d.achievements.has(a), "achievement: %s" % Career.achievement_name(a))
	check(not d.achievements.has("dm_win") and r.achievements.size() >= 5, "and only the earned ones")
	Career._loaded = false   # read it back from the file
	check(int(Career.data().kills) == 18 and int(Career.data().xp) == int(r.xp) and Career.level() == 2, "it is saved on the phone")
	m.result = "L"
	m.mvp = false
	Career.record_match(m)
	check(int(Career.data().losses) == 1 and Career.data().history[0].result == "L" and Career.data().history.size() == 2,
		"newest match first")
	for i in Career.HISTORY_MAX + 5:
		Career.record_match(m)
	check(Career.data().history.size() == Career.HISTORY_MAX, "the history keeps the last %d matches" % Career.HISTORY_MAX)

	section("Career: a real match is recorded")
	Career.reset()
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "major",
		"map": "foundry", "overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var mm: MatchManager = ms.manager
	var tr: CareerTracker = ms.match_hud.career
	check(tr != null, "the match has a career tracker")
	var me := mm.human_stats
	var foe: CombatantStats = null
	for st in mm.stats:
		if st.team != me.team:
			foe = st
			break
	for i in 3:
		Events.kill.emit({"attacker": me.display_name, "attacker_id": me.id, "victim": foe.display_name,
			"victim_team": foe.team, "weapon": "Raptor", "headshot": i == 0})
	Events.kill.emit({"attacker": foe.display_name, "attacker_id": foe.id, "victim": me.display_name,
		"victim_team": me.team, "weapon": "Raptor", "headshot": true})
	Events.player_hit_confirmed.emit({"zone": "head", "amount": 150})
	Events.player_hit_confirmed.emit({"zone": "body", "amount": 40})
	me.kills = 3
	me.damage_total = 380
	mm.winner_team = me.team
	mm.score = [5, 2] if me.team == 0 else [2, 5]
	mm.round_no = 7
	mm.match_ended.emit(mm._match_summary())
	await _wait(3)
	var cd := Career.data()
	check(not tr.result.is_empty() and int(cd.matches) == 1 and str(cd.history[0].result) == "W", "the win is recorded")
	check(int(cd.weapons.get("Raptor", {}).get("kills", 0)) == 3 and int(cd.weapons.Raptor.hs) == 1 and int(cd.triples) == 1,
		"your 3 Raptor kills (1 headshot) and the 3-kill round count; the enemy's kill doesn't")
	check(int(cd.hits) == 2 and int(cd.head_hits) == 1 and int(cd.damage) == 380, "hits, headshots and damage")
	check(str(cd.history[0].map) == "foundry" and str(cd.history[0].agent) == "major" and str(cd.history[0].score) == "5-2",
		"with the map, agent and score")
	check(Career.level() >= 1 and int(cd.xp) == int(tr.result.xp), "XP shows on the results screen (+%d)" % int(tr.result.xp))
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await _wait(20)
	var lvl := get_tree().current_scene.find_child("CareerLevel", true, false) as Label
	check(lvl != null and lvl.text.begins_with("LEVEL %d" % Career.level()), "the main menu shows your level")
	var cs := CareerScreen.open(get_tree().current_scene)
	await _wait(3)
	var parts := cs._page.get_children().filter(func(n): return str(n.name).begins_with("Part_"))
	check(parts.size() == 6 and cs.find_children("*", "TabContainer", true, false).is_empty(), "the Career screen is one page with its six parts, no tabs")
	check(cs.find_child("Ach_first_win", true, false) != null and cs.find_child("XpBar", true, false) != null,
		"with achievements and the XP bar")
	cs.queue_free()
	await _wait(2)
	Career.path = Career.PATH
	Career._loaded = false
