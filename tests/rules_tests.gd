extends Node
## Ability rule tests: pre-round abilities, signatures and kill recharges, recharge timers,
## trap pickup, Flashorb left/right, Blaze heal on touch, bigger heads, tighter guns.
## Run:  godot --headless --fixed-fps 60 --path . res://tests/rules_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.2).timeout
	Settings.force_touch_ui = true
	_data_tests()
	_gun_data_tests()
	_kit_tests()
	_map_tests()
	await _range_tests()
	await _buy_phase_tests()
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


func _ab(agent: String, slot: String) -> Dictionary:
	return GameData.agent(agent).abilities[slot]


func _data_tests() -> void:
	section("Ability data")
	check(_ab("aria", "Q").get("pre_round", false) and _ab("deon", "C").get("pre_round", false) \
		and not _ab("shifa", "C").get("pre_round", false), "Highglide and Watcher can be used before the round, Blight Field can't")
	var others := 0
	for id in GameData.agent_order:
		for slot in ["C", "Q", "E", "X"]:
			if GameData.agent(id).abilities[slot].get("pre_round", false):
				others += 1
	check(others == 3 and _ab("deon", "E").get("pre_round", false),
		"only Highglide, Watcher and Zap Rift can be used before the round (%d)" % others)
	check(float(_ab("deon", "E").params.recharge) == 30.0 and float(_ab("deon", "E").params.pre_round_cooldown) == 3.0,
		"Zap Rift: every 30 s, or 3 s before the round starts")
	var cb := _ab("blaze", "Q")
	check(cb.get("signature", false) and int(cb.start) == 1 and int(cb.max) == 2 and int(cb.price) > 0,
		"Flashorb is Blaze's signature: 1 free, a 2nd to buy")
	check(int(cb.params.kills_to_reset) == 2, "Flashorb: two kills give one back")
	check(int(_ab("blaze", "E").price) > 0 and int(_ab("blaze", "E").get("start", 0)) == 0, "Flames is now bought")
	check(_ab("aria", "E").get("signature", false) and int(_ab("aria", "E").params.kills_to_reset) == 2, "Excel: signature, two kills recharge it")
	check(float(_ab("major", "E").params.recharge) == 30.0 and float(_ab("vatic", "E").params.recharge) == 30.0,
		"controller smokes recharge every 30 s")
	check(float(_ab("tremor", "E").params.recharge) == 35.0, "Fault Spike recharges in 35 s")
	check(float(_ab("shifa", "E").params.recharge) == 40.0, "Healing Orb recharges in 40 s")
	check(Hitbox.HEAD_RADIUS >= 0.19, "head hitboxes are bigger (%.2f m)" % Hitbox.HEAD_RADIUS)
	for wid in ["raptor", "kestrel", "wasp", "sidekick", "hush", "hammer", "longbow"]:
		var gm := ModelFactory.weapon_for(GameData.weapon(wid))
		var has_rx := gm.find_child("ReflexSight", true, false) != null
		var scoped_view: bool = wid in ["raptor", "kestrel", "wasp"]
		# The detailed models carry their own optic, so no attachment is added; the HUD still shows the sight view.
		check(not has_rx, "%s model has no bolted-on reflex sight" % wid)
		check(GameData.weapon(wid).has("reflex") == scoped_view, "%s %s the sight view" % [wid, "has" if scoped_view else "doesn't have"])
		gm.free()
	check(Settings.crosshair_height >= 0.0 and Settings.crosshair_height <= Player.AIM_RAISE_MAX,
		"crosshair height is a setting (now %.1f deg, 0-%.0f)" % [Settings.crosshair_height, Player.AIM_RAISE_MAX])
	check(ResourceLoader.exists("res://models/characters/agents/fp_arms_male.glb")
		and ResourceLoader.exists("res://models/characters/agents/fp_arms_female.glb"), "first-person arms exist for both base bodies")
	var women := []
	var missing := []
	for id in GameData.agent_order:
		var def: Dictionary = GameData.agent(id)
		if AgentVisuals.body_type(def) == "female":
			women.append(id)
		if not ResourceLoader.exists(AgentVisuals.model_path(def)):
			missing.append(id)
	check(missing.is_empty(), "every agent has its own model %s" % [missing])
	women.sort()
	check(women == ["aria", "shifa"], "female models for the female agents, male for the male agents %s" % [women])
	var body := AgentVisuals.body(GameData.agent("vatic"), Color(0.25, 0.65, 1.0))
	var mesh_node := body.find_child("AgentBody", true, false) as MeshInstance3D
	var slots := []
	if mesh_node:
		for i in mesh_node.mesh.get_surface_count():
			var mat := mesh_node.get_surface_override_material(i)
			slots.append(String(mat.resource_name) if mat else "?")
	# Custom-art agents (textured by the painted artwork) have two surfaces: the painted body (keeps its own
	# texture, so no override) and the team-coloured band. The older palette bodies have four.
	var custom_art: bool = slots.size() == 2 and str(slots[1]) == "TeamBand"
	check(slots == ["Kit", "Skin", "Eyes", "Hair"] or custom_art, "one skinned mesh with few dressed surfaces (draw calls) %s" % [slots])
	var tris := 0
	if mesh_node:
		for i in mesh_node.mesh.get_surface_count():
			tris += (mesh_node.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	check(tris > 4000 and tris <= 15000, "phone-friendly: custom-art bodies are about 14.4k triangles (%d)" % tris)
	var ap := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var anims_ok := ap != null
	for an in ["idle", "walk", "run", "crouch", "death"]:
		anims_ok = anims_ok and ap.has_animation(an)
	check(anims_ok, "agents have idle, walk, run, crouch and death animations")
	body.free()
	for wid in ["sidekick", "hush", "hammer", "wasp", "raptor", "kestrel", "longbow", "knife", "leech", "innate_hunter"]:
		var model := ModelFactory.weapon_model(str(GameData.weapon(wid).model))
		var ok: bool = model.find_child("Muzzle", true, false) != null and model.find_child("GripR", true, false) != null
		if wid != "knife":
			ok = ok and model.find_child("GripL", true, false) != null and model.find_child("Sight", true, false) != null
		check(ok and str(GameData.weapon(wid).model).begins_with("gun_"), "%s uses its new 3D model with hand/muzzle/sight markers" % wid)
		model.free()
	check(float(GameData.weapon("raptor").spread.base) <= 0.16 and float(GameData.weapon("kestrel").spread.walk) <= 0.9,
		"guns are more accurate (Raptor first shot %.2f deg)" % float(GameData.weapon("raptor").spread.base))


const NEW_GUNS := ["hornet", "boar", "heron", "falcon", "rhino"]


func _gun_data_tests() -> void:
	section("New guns: data, models, shop")
	var credits: String = FileAccess.get_file_as_string("res://data/credits.json")
	var shop: String = FileAccess.get_file_as_string("res://scripts/ui/buy_menu.gd")
	for id in NEW_GUNS:
		var d := GameData.weapon(id)
		check(not d.is_empty() and d.get("slot") == "primary", "%s is a primary weapon" % id)
		check(ResourceLoader.exists("res://models/weapons/%s.glb" % d.get("model", "")), "%s has its model" % id)
		var m := ModelFactory.weapon_model(str(d.get("model", "")), false)
		var marks := 0
		for mk in ["Muzzle", "GripR", "GripL", "Mag", "Sight"]:
			if m.find_child(mk, true, false) != null:
				marks += 1
		check(marks == 5, "%s model has all five hand / muzzle / sight markers" % id)
		var mats := {}
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			for i in (mi as MeshInstance3D).mesh.get_surface_count():
				mats[(mi as MeshInstance3D).mesh.surface_get_material(i)] = true
		check(mats.size() == 1, "%s model is one material (one draw call), has %d" % [id, mats.size()])
		m.free()
		check(ResourceLoader.exists("res://assets/icons/guns/%s.png" % id), "%s has its own shop / kill-feed icon" % id)
		check(("shot_" + str(d.get("sound", ""))) in Sfx.ALL, "%s's shot sound is loaded at start-up" % id)
		check(shop.contains('"%s"' % id), "%s is in the shop" % id)
		check(credits.contains(str(d.get("name", ""))), "%s's model is credited" % id)
	check(int(GameData.weapon("hornet").price) < int(GameData.weapon("wasp").price), "Hornet is the cheap SMG")
	check(int(GameData.weapon("boar").price) < 1000 and int(GameData.weapon("heron").price) < 1300, "the shotgun and marksman fill the eco gap")
	check(int(GameData.weapon("falcon").price) < int(GameData.weapon("kestrel").price), "Falcon is the cheaper rifle")

	section("Burst fire (Falcon)")
	var fw := WeaponState.new(GameData.weapon("falcon"))
	fw.consume_shot()
	check(fw.burst_pending() and fw.burst_queue == 2, "the first shot starts a three-round burst")
	check(is_equal_approx(fw.cooldown, fw.fire_interval()), "the next round follows quickly")
	fw.cooldown = 0.0
	fw.consume_shot()
	fw.cooldown = 0.0
	fw.consume_shot()
	check(not fw.burst_pending(), "after three rounds the burst is over")
	check(fw.cooldown >= 0.3 and fw.ammo == int(GameData.weapon("falcon").mag) - 3, "then a pause before the next burst (%.2f s)" % fw.cooldown)
	fw.consume_shot()
	check(fw.start_reload() and not fw.burst_pending(), "reloading cancels the rest of a burst")

	section("Shotgun pellets (Boar)")
	var bd := GameData.weapon("boar")
	var dirs := Ballistics.pellet_dirs(bd, Vector3.FORWARD)
	check(dirs.size() == int(bd.pellets), "one shot is %d pellets" % dirs.size())
	var widest := 0.0
	for d2 in dirs:
		widest = maxf(widest, rad_to_deg(d2.angle_to(Vector3.FORWARD)))
	check(widest <= float(bd.pellet_spread) + 0.01 and widest > float(bd.pellet_spread) * 0.8, "pellets fill a %.1f-degree cone" % widest)
	var again := Ballistics.pellet_dirs(bd, Vector3.FORWARD)
	check(again == dirs, "the pattern is the same every time (the host traces the same pellets)")
	check(Ballistics.pellet_dirs(GameData.weapon("raptor"), Vector3.FORWARD).size() == 1, "other guns fire one bullet")


func _aim_at_chest(p: Player, bot: TrainingBot, dist: float) -> void:
	p.global_position = bot.global_position + Vector3(0, 0, dist)
	await _wait(3)
	var chest := bot.global_position + Vector3(0, 1.25, 0)
	p.rotation = Vector3.ZERO
	p.look_at(Vector3(chest.x, p.global_position.y, chest.z), Vector3.UP)
	var to := chest - p.eye_position()
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)
	await _wait(2)


func _fire_once(p: Player, id: String) -> void:
	p.weapons.set_loadout(id, "sidekick")
	p.weapons.equip(0, true)
	p.weapons.equip_left = 0.0
	var s: WeaponState = p.weapons.state()
	s.cooldown = 0.0
	p.weapons._last_spread = 0.0
	p.weapons._fire(s)


func _new_gun_range_tests(rs, p: Player, bot: TrainingBot) -> void:
	section("New guns in the range")
	rs.set_agent("deon")
	rs.set_bot_armor("none")
	var hits := []
	var cb := func(info: Dictionary): hits.append(info)
	bot.health.damaged.connect(cb)
	bot.health.reset(0)
	await _aim_at_chest(p, bot, 4.0)
	hits.clear()
	_fire_once(p, "boar")
	await _wait(2)
	var close := 0
	for h in hits:
		close += int(h.get("amount", 0))
	check(hits.size() == 1, "a point-blank Boar blast is one hit, not twelve (%d)" % hits.size())
	check(close >= 150, "and it does most of a life's damage (%d)" % close)
	if not bot.health.alive:
		bot._respawn()   # stand the dummy back up
	bot.health.reset(0)
	await _aim_at_chest(p, bot, 22.0)
	hits.clear()
	_fire_once(p, "boar")
	await _wait(2)
	var far := 0
	for h in hits:
		far += int(h.get("amount", 0))
	check(bot.health.alive and far < 60, "at 22 m the spread and fall-off leave little (%d)" % far)
	bot.health.reset(0)
	await _aim_at_chest(p, bot, 10.0)
	hits.clear()
	_fire_once(p, "heron")
	await _wait(2)
	var one := int(hits[0].get("amount", 0)) if hits.size() > 0 else 0
	check(hits.size() == 1 and one >= 85, "Heron: one marksman round lands hard (%d)" % one)
	# Falcon through the real trigger: a tap fires a whole burst, then it waits.
	p.weapons.set_loadout("falcon", "sidekick")
	p.weapons.equip(0, true)
	p.weapons.equip_left = 0.0
	var fs: WeaponState = p.weapons.state()
	var inf: bool = Settings.infinite_ammo
	Settings.infinite_ammo = false   # (Training's default would keep the magazine full)
	var mag := fs.ammo
	PlayerInput.fire_held = true
	await _wait(1)
	PlayerInput.fire_held = false
	await _wait(30)
	Settings.infinite_ammo = inf
	check(mag - fs.ammo == 3, "a tap on FIRE fires the whole Falcon burst (%d rounds)" % (mag - fs.ammo))
	if not bot.health.alive:
		bot._respawn()
	bot.health.reset(0)
	p.weapons.set_loadout("rhino", "sidekick")
	p.weapons.equip(0, true)
	check(is_equal_approx(p.weapons.move_multiplier(), float(GameData.weapon("rhino").carry_mult)), "holding the Rhino slows you a little")
	p.weapons.set_loadout("falcon", "sidekick")
	p.weapons.equip(0, true)
	check(is_equal_approx(p.weapons.move_multiplier(), 1.0), "a rifle doesn't")
	bot.health.damaged.disconnect(cb)
	if not bot.health.alive:
		bot._respawn()
	bot.health.reset(0)


## Width of the opening where two walkable areas touch.
func _opening(a: String, b: String) -> float:
	var r1: Array = FoundryMap.AREAS[a]
	var r2: Array = FoundryMap.AREAS[b]
	var ox := minf(r1[1], r2[1]) - maxf(r1[0], r2[0])
	var oz := minf(r1[3], r2[3]) - maxf(r1[2], r2[2])
	if is_equal_approx(ox, 0.0):
		return oz   # touching along x = const: opening runs along z
	if is_equal_approx(oz, 0.0):
		return ox
	return minf(ox, oz)


func _map_tests() -> void:
	section("Site entries & spawns")
	var smoke := float(_ab("major", "E").params.radius) * 2.0
	for pair in [["a_choke", "site_a"], ["a_link", "site_a"], ["def_w", "site_a"],
			["b_choke", "site_b"], ["b_link", "site_b"], ["def_e", "site_b"]]:
		var wdt := _opening(pair[0], pair[1])
		check(absf(wdt - smoke) <= 0.3, "%s -> %s entry is %.0f m, one smoke wide (%.1f m)" % [pair[0], pair[1], wdt, smoke])
	var fm := FoundryMap.new()
	var in_spawn := 0
	for side in ["attack", "defend"]:
		var room: Array = FoundryMap.AREAS["atk_spawn" if side == "attack" else "def_spawn"]
		for i in 5:
			var o := fm.spawn_transform(side, i).origin
			if o.x > room[0] and o.x < room[1] and o.z > room[2] and o.z < room[3] and FoundryMap.plant_site_at(o) == "":
				in_spawn += 1
	check(in_spawn == 10, "both teams start in their own spawn room, nobody on a site (%d/10)" % in_spawn)
	# Defender barriers sit across the attackers' entrances (mains, links, mid top), never at spawn.
	var entry_areas := ["a_choke", "b_choke", "mid_n", "a_link2", "b_link2"]
	var sealed := {}
	for spec in FoundryMap.BARRIERS["defend"]:
		var hit := ""
		for a in entry_areas:
			var r: Array = FoundryMap.AREAS[a]
			if float(spec[0]) >= r[0] and float(spec[0]) <= r[1] and float(spec[1]) >= r[2] and float(spec[1]) <= r[3]:
				hit = a
		check(hit != "", "defender barrier (%.1f, %.1f) sits across an attacker entrance (%s)" % [float(spec[0]), float(spec[1]), hit])
		sealed[hit] = true
	check(sealed.size() == 5, "defender barriers cover all five entrances (%d/5)" % sealed.size())
	# Smokes and Shifa's wall lock flush onto the entrances.
	var sn := FoundryMap.snap_to_entrance(Vector3(-28.5, 0, -4.0))
	check(sn.snapped and absf(sn.pos.x + 30.0) < 0.01 and absf(sn.pos.z + 6.0) < 0.01, "a smoke landing near A main's site entrance centres on it")
	check(not FoundryMap.snap_to_entrance(Vector3(0, 0, 25)).snapped, "a smoke far from any entrance stays where it landed")
	check(not FoundryMap.snap_to_entrance(Vector3(-30, 0, -4.0), Vector3(1, 0, 0), true).snapped, "a wall facing along the opening does not snap")
	var wsn := FoundryMap.snap_to_entrance(Vector3(-30, 0, -4.0), Vector3(0, 0, -1), true)
	check(wsn.snapped and absf(wsn.width - 8.0) < 0.01, "a wall facing the opening snaps across the 8 m entrance")
	fm.free()


func _kit_tests() -> void:
	section("Signatures & kill recharge")
	var k := AbilityKit.new(GameData.agent("blaze"))
	k.round_reset()
	check(k.charges.Q == 1, "Blaze starts the round with 1 free Flashorb")
	check(k.can_buy("Q") and k.price("Q") > 0, "and can buy a second")
	k.consume("Q")
	k.on_kill()
	check(k.charges.Q == 0, "one kill: not yet")
	k.on_kill()
	check(k.charges.Q == 1, "two kills: one Flashorb back")
	k.charges.Q = 2
	k.on_kill()
	k.on_kill()
	check(k.charges.Q == 2, "never above the max of 2")
	var j := AbilityKit.new(GameData.agent("aria"))
	j.round_reset()
	j.consume("E")
	j.on_kill()
	j.on_kill()
	check(j.charges.E == 1, "Aria: two kills recharge Excel")
	var b := AbilityKit.new(GameData.agent("major"))
	b.round_reset()
	b.consume("E")
	check(absf(float(b.recharge_left.E) - 30.0) < 0.01, "Smokes starts a 30 s recharge when used")
	for i in 301:
		b.tick(0.1)
	check(b.charges.E >= 1, "and comes back after 30 s")
	var s := AbilityKit.new(GameData.agent("shifa"))
	s.round_reset()
	s.consume("E")
	check(absf(float(s.recharge_left.E) - 40.0) < 0.01, "Healing Orb: 40 s")
	var br := AbilityKit.new(GameData.agent("tremor"))
	br.round_reset()
	br.consume("E")
	check(absf(float(br.recharge_left.E) - 35.0) < 0.01, "Fault Spike: 35 s")


func _range_tests() -> void:
	var rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child(rs)
	await _wait(20)
	var p: Player = rs.player
	var w: AbilityWorld = rs.world
	var bot: TrainingBot = rs.map.lane_bots[0]
	rs.set_bots_strafe(false)
	rs.set_duel_bot(false)

	await _new_gun_range_tests(rs, p, bot)

	section("Watcher pickup")
	rs.set_agent("deon")
	p.kit.unlimited = false
	p.kit.charges.C = 1
	p.global_position = bot.global_position + Vector3(0, 0, 25)
	p.rotation = Vector3.ZERO
	p.rotate_y(PI)      # face away from the bots
	await _wait(3)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "trap placed")
	check(p.kit.charges.C == 0, "charge used")
	check(w.activate(p, "C", {}), "pressing again next to it picks it up")
	await _wait(2)
	check(p.kit.charges.C == 1, "the charge is back")
	var traps := w.effects.values().filter(func(e): return e is AbilityWorld.Trap)
	check(traps.is_empty(), "the trap is gone from the floor")
	w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()})
	await _wait(2)
	var trap: AbilityWorld.Trap = w.effects.values().filter(func(e): return e is AbilityWorld.Trap)[0]
	p.global_position += Vector3(8, 0, 0)
	await _wait(2)
	check(not w.activate(p, "C", {}) and p.kit.charges.C == 0, "too far away: can't pick it up")
	p.global_position -= Vector3(8, 0, 0)
	trap.health.take_hit({"amount": 50, "zone": "body", "attacker": "Test", "weapon": "Test"})
	await _wait(3)
	check(p.kit.charges.C == 0, "a destroyed trap is not refunded")
	check(not w.activate(p, "C", {}), "and there's nothing to pick up")
	p.kit.fill_for_training()

	section("Zap Rift anchor (20 m)")
	rs.set_agent("deon")
	w.clear_all()
	var home := bot.global_position + Vector3(3, 0, 20)
	p.global_position = home
	await _wait(3)
	check(w.activate(p, "E", {}), "anchor placed")
	check(w.anchor_of(p) != null, "it's an object on the floor")
	p.global_position = home + Vector3(0, 0, 19)
	await _wait(3)
	check(w.activate(p, "E", {}), "19 m away: teleport works")
	await _wait(60)
	check(Vector2(p.global_position.x - home.x, p.global_position.z - home.z).length() < 0.6, "arrived at the anchor")
	check(w.anchor_of(p) != null, "the anchor stays for next time")
	p.kit.fill_for_training()
	p.global_position = home + Vector3(0, 0, 22)
	await _wait(3)
	check(not w.activate(p, "E", {}), "22 m away: out of range, no teleport")
	check(w.anchor_of(p) != null and w.anchor_of(p).global_position.distance_to(home) < 0.6, "and the anchor doesn't move")
	p.global_position = home + Vector3(0.5, 0, 0)
	await _wait(3)
	check(w.activate(p, "E", {}) and w.anchor_of(p) == null, "standing on it and pressing picks it up")
	await _wait(3)

	section("Shatterflash goes through the wall")
	rs.set_agent("tremor")
	w.clear_all()
	p.global_position = bot.global_position + Vector3(0, 0, 14)
	p.rotation = Vector3.ZERO
	await _wait(3)
	check(not w.activate(p, "Q", {"origin": p.eye_position(), "dir": Vector3(0, 1, 0)}), "no wall in front: Shatterflash can't be used")
	var wall := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(6, 3, 0.6)
	cs.shape = bs
	wall.add_child(cs)
	rs.add_child(wall)
	wall.global_position = bot.global_position + Vector3(0, 1.5, 6)
	await _wait(3)
	var bursts := []
	var charges := []
	var on_spawn := func(spec):
		if spec.kind == "flash":
			bursts.append(spec.pos)
		elif spec.kind == "flash_charge":
			charges.append(spec)
	w.effect_spawned.connect(on_spawn)
	var aim_pt := wall.global_position
	var dir := (aim_pt - p.eye_position()).normalized()
	check(w.activate(p, "Q", {"origin": p.eye_position(), "dir": dir}), "Shatterflash stuck to the wall")
	await _wait(5)
	check(charges.size() == 1 and absf(float((charges[0].far as Vector3).z) - (wall.global_position.z - 0.3)) < 0.1,
		"it finds the far side of the wall")
	var fc: Node = null
	for e in w.effects.values():
		if e is AbilityWorld.FlashCharge:
			fc = e
	check(fc != null and fc._far_glow.visible, "the far side glows while it charges (enemies can see it coming)")
	await _wait(45)
	check(bursts.size() == 1 and (bursts[0] as Vector3).z < wall.global_position.z - 0.3, "it bursts out the far side")
	w.effect_spawned.disconnect(on_spawn)
	wall.queue_free()
	p.kit.fill_for_training()

	section("Flashed faces turn yellow")
	w.clear_all()
	bot.status.clear()
	var pop := bot.global_position + Vector3(0, 1.6, 0) + bot.look_direction() * 5.0
	w.flash_pop(pop, 1.0, 35.0, null)
	await _wait(2)
	check(bot.status.has("blind") and bot._blind_mask.visible, "a blinded target's face shows yellow")
	var left := bot.status.time_left("blind")
	await _wait(int(left * 60.0) + 6)
	check(not bot.status.has("blind") and not bot._blind_mask.visible, "the yellow lasts exactly as long as the blind (%.1f s)" % left)
	w.flash_pop(bot.global_position + Vector3(0, 1.6, 0) - bot.look_direction() * 5.0, 1.0, 35.0, null)
	await _wait(2)
	check(not bot._blind_mask.visible, "no yellow when the flash didn't blind them")

	section("Flashorb left / right")
	rs.set_agent("blaze")
	p.global_position = bot.global_position + Vector3(0, 0, 14)
	p.rotation = Vector3.ZERO
	await _wait(3)
	var pops := []
	var cb := func(spec): if spec.kind == "flash": pops.append(spec.pos)
	w.effect_spawned.connect(cb)
	var start := p.eye_position()
	var aim := p.aim_direction()
	var right := aim.cross(Vector3.UP).normalized()
	w.activate(p, "Q", {"origin": start, "dir": aim, "side": 1.0})
	await _wait(45)
	w.activate(p, "Q", {"origin": start, "dir": aim, "side": -1.0})
	await _wait(45)
	w.effect_spawned.disconnect(cb)
	check(pops.size() == 2, "two flares popped")
	if pops.size() == 2:
		check((pops[0] - start).dot(right) > 1.0, "right setting curves right")
		check((pops[1] - start).dot(right) < -1.0, "left setting curves left")
	check(_ab("blaze", "Q").params.curve_deg >= 85.0 and float(_ab("blaze", "Q").params.speed) * float(_ab("blaze", "Q").params.pop_time) > 10.0,
		"the flare travels more than 10 m along its curve")
	if pops.size() == 2:
		var side_m := absf((pops[0] - start).dot(right))
		check(side_m > 5.0, "and ends more than 5 m to the side (%.1f m)" % side_m)

	section("Blaze holds the flash and swipes to throw")
	w.clear_all()
	var tc: TouchControls = rs.touch
	var ai: AbilityInput = rs.ability_input
	p.global_position = bot.global_position + Vector3(0, 0, 14)
	p.rotation = Vector3.ZERO
	p.kit.fill_for_training()
	PlayerInput.reset()
	tc.reset_touches()
	await _wait(3)
	check(not tc.buttons.any(func(bt): return bt.id == "curve"), "there is no curve button any more")
	var qb: TouchControls.TButton = null
	for bt in tc.buttons:
		if bt.id == "ab_Q":
			qb = bt
	var sz := tc.get_viewport_rect().size
	var at_btn := Vector2(qb.anchor.x * sz.x, qb.anchor.y * sz.y)
	var thrown := []
	var cb2 := func(spec): if spec.kind == "curveball": thrown.append(spec)
	w.effect_spawned.connect(cb2)
	_touch(tc, 0, at_btn, true)
	await _frames(3)
	_touch(tc, 0, at_btn, false)
	await _frames(3)
	check(ai.holding == "Q" and PlayerInput.held_kind == "flash", "one tap takes the flare into his hand")
	check(p.weapons.held_item != null and p.weapons.held_item.visible, "the flare shows in first person")
	check(thrown.is_empty(), "and nothing is thrown yet")
	var yaw := p.rotation.y
	var spot := Vector2(sz.x * 0.72, sz.y * 0.42)
	_touch(tc, 1, spot, true)
	for i in 6:
		_slide(tc, 1, spot + Vector2(sz.y * 0.025 * (i + 1), 0), Vector2(sz.y * 0.025, 0))
		await _frames(1)
	_touch(tc, 1, spot + Vector2(sz.y * 0.15, 0), false)
	await _frames(4)
	check(thrown.size() == 1 and float(thrown[0].side) == 1.0, "swipe right: a right flash")
	check(is_equal_approx(p.rotation.y, yaw) and PlayerInput.look_delta == Vector2.ZERO, "the swipe doesn't turn the view")
	check(ai.holding == "" and p.weapons.held_item == null, "the gun comes back after the throw")
	await _wait(50)
	p.kit.fill_for_training()
	# Press the button and slide left in one go.
	_touch(tc, 0, at_btn, true)
	await _frames(1)
	for i in 5:
		_slide(tc, 0, at_btn - Vector2(sz.y * 0.025 * (i + 1), 0), Vector2(-sz.y * 0.025, 0))
		await _frames(1)
	_touch(tc, 0, at_btn - Vector2(sz.y * 0.125, 0), false)
	await _frames(4)
	check(thrown.size() == 2 and float(thrown[1].side) == -1.0, "press the button and slide left: a left flash")
	await _wait(50)
	p.kit.fill_for_training()
	# Second tap puts it away.
	for i in 2:
		_touch(tc, 0, at_btn, true)
		await _frames(3)
		_touch(tc, 0, at_btn, false)
		await _frames(3)
	check(ai.holding == "" and thrown.size() == 2, "tapping the button again puts the flare away, nothing thrown")
	# FIRE puts it away too.
	_touch(tc, 0, at_btn, true)
	await _frames(3)
	_touch(tc, 0, at_btn, false)
	await _frames(3)
	PlayerInput.fire_held = true
	await _frames(3)
	PlayerInput.fire_held = false
	check(ai.holding == "", "FIRE puts the flare away")
	# A reset (new round, full-screen map) drops it.
	_touch(tc, 0, at_btn, true)
	await _frames(3)
	_touch(tc, 0, at_btn, false)
	await _frames(3)
	PlayerInput.reset()
	await _frames(3)
	check(ai.holding == "" and p.weapons.held_item == null, "a new round takes it out of his hand")
	w.effect_spawned.disconnect(cb2)

	section("Zap Rift: hold it, then place it")
	rs.set_agent("deon")
	w.clear_all()
	PlayerInput.reset()
	var base := bot.global_position + Vector3(3, 0, 20)
	p.global_position = base
	await _wait(3)
	p._pitch = -55.0                       # looking down at the floor in front of him
	p.head.rotation_degrees.x = -55.0
	await _tap_slot("E")
	check(ai.holding == "E" and PlayerInput.rift_note == "PLACE" and w.anchor_of(p) == null, "first tap: the rift is in his hand")
	await _tap_slot("E")
	check(ai.holding == "" and w.anchor_of(p) != null, "second tap: placed where he is aiming")
	var rift_at: Vector3 = w.anchor_of(p).global_position if w.anchor_of(p) != null else base
	p.head.rotation_degrees.x = 0.0
	p._pitch = 0.0
	check(PlayerInput.rift_note == "PICK UP", "standing by it the button says PICK UP")
	p.global_position = rift_at + Vector3(0, 0, 12)
	await _wait(3)
	await _frames(2)
	check(PlayerInput.rift_note == "TELEPORT", "12 m away it says TELEPORT")
	await _tap_slot("E")
	await _wait(60)
	check(Vector2(p.global_position.x - rift_at.x, p.global_position.z - rift_at.z).length() < 0.6, "tap teleports him to it")
	check(float(p.kit.recharge_left.get("E", 0.0)) > 0.0 or int(p.kit.charges.E) > 0, "the charge is spent and recharging")
	await _tap_slot("E")
	check(w.anchor_of(p) == null, "tap while standing by it picks it up, even while recharging")
	await _tap_slot("E")
	await _tap_slot("E")
	check(w.anchor_of(p) != null, "and he can place it again")
	p.global_position = rift_at + Vector3(0, 0, 24)
	await _wait(3)
	await _frames(2)
	check(PlayerInput.rift_note == "TOO FAR", "24 m away it says TOO FAR")
	w.clear_all()
	p.kit.fill_for_training()
	rs.set_agent("blaze")
	p.global_position = base          # back onto the floor for the next checks
	p.velocity = Vector3.ZERO
	p.health.reset(0)
	await _wait(10)

	section("Blaze heals by touching his flames")
	w.clear_all()
	p.status.clear()
	p.health.reset(0)
	p.health.health = 40
	var at := p.global_position
	# A fire line just beside him: he touches its edge but isn't standing in it.
	w.spawn({"kind": "firewall", "pos": at + Vector3(0.9, 0, -3), "yaw": 0.0, "length": 8.0, "height": 3.0,
		"duration": 0.6, "dps": 30.0, "heal": 12.5, "team": -1, "caster": -1, "label": "Firewall"})
	await _wait(20)
	check(p.status.has("heal"), "touching the edge of Firewall starts healing")
	await _wait(60 * 2)
	check(p.health.health > 55, "and the heal keeps going after the fire is gone (40 -> %d)" % p.health.health)
	p.health.health = 40
	p.status.clear()
	w.spawn({"kind": "area", "style": "fire", "pos": at + Vector3(3.9, 0, 0), "radius": 3.8, "duration": 0.6, "dps": 60.0,
		"team": -1, "caster": -1, "label": "Flames", "heal_caster": 12.5})
	await _wait(20)
	check(p.status.has("heal") and p.health.alive, "touching the edge of Flames starts healing too")
	await _wait(60)
	rs.queue_free()
	await _wait(5)


func _touch(tc: TouchControls, index: int, pos: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	tc._input(e)


func _slide(tc: TouchControls, index: int, pos: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	e.relative = rel
	tc._input(e)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _tap_slot(slot: String) -> void:
	PlayerInput.ability_slot = slot
	await _frames(3)


func _buy_phase_tests() -> void:
	section("Before the round starts")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "aria",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	check(m.phase == MatchManager.Phase.BUY and m.abilities_locked(), "buy phase: abilities are locked")
	p.kit.charges.C = 2
	p.kit.charges.Q = 2
	check(not m.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Smokescreen can't be thrown before the round")
	check(p.kit.charges.C == 2, "and no charge is lost")
	check(not m.world.activate(p, "E", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Excel can't be used before the round")
	check(m.world.activate(p, "Q", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Highglide works before the round")
	p.kit.ult_points = p.kit.ult_needed()
	check(not m.world.activate(p, "X", {}), "ultimates are locked before the round")
	await _wait(30)
	var mate: BotCombatant = null
	var foe: BotCombatant = null
	for b in m.team_bodies(p.team):
		if b is BotCombatant:
			mate = b
			break
	for b in m.enemies_of(p.team):
		if b is BotCombatant:
			foe = b
			break
	if mate:
		var look: Vector3 = mate.look_direction()
		m.world.flash_pop(mate.eye_position() + look * 5.0, 2.0, 35.0, p)
		check(mate.status.has("blind"), "your flash blinds a teammate who's looking at it")
		mate.status.clear()
	if foe:
		foe.status.apply("blind", 1.5)
		var snap := m.net_bodies()
		var row: Array = []
		for e in snap:
			if int(e[0]) == foe.stats.id:
				row = e
		check(row.size() == 7 and int(row[6]) >= 14, "body snapshots tell clients who is blinded (%s)" % str(row.slice(5)))
		foe.status.clear()
		await _wait(5)
		check(foe._blind_mask != null and not foe._blind_mask.visible, "match bots have the yellow face mask ready")
	m.phase = MatchManager.Phase.COMBAT
	if foe:
		var dstats: CombatantStats = foe.stats
		m.spike.state = Spike.State.DROPPED
		m.spike.global_position = foe.global_position
		m._tick_spike_pickup()
		check(not dstats.has_spike and m.spike.state == Spike.State.DROPPED, "defenders can't pick up (or plant) the spike")
	check(not m.abilities_locked(), "round started: abilities unlocked")
	check(m.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Smokescreen works once the round starts")
