extends Node
## Ability rule tests: pre-round abilities, signatures and kill recharges, recharge timers,
## trap pickup, Curveball left/right, Phoenix heal on touch, bigger heads, tighter guns.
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
	_kit_tests()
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
	check(_ab("sage", "C").get("pre_round", false) and _ab("jett", "Q").get("pre_round", false) \
		and _ab("chamber", "C").get("pre_round", false), "Barrier Orb, Updraft and Trademark can be placed before the round")
	var others := 0
	for id in GameData.agent_order:
		for slot in ["C", "Q", "E", "X"]:
			if GameData.agent(id).abilities[slot].get("pre_round", false):
				others += 1
	check(others == 3, "nothing else can be used before the round (%d pre-round abilities)" % others)
	var cb := _ab("phoenix", "Q")
	check(cb.get("signature", false) and int(cb.start) == 1 and int(cb.max) == 2 and int(cb.price) > 0,
		"Curveball is Phoenix's signature: 1 free, a 2nd to buy")
	check(int(cb.params.kills_to_reset) == 2, "Curveball: two kills give one back")
	check(int(_ab("phoenix", "E").price) > 0 and int(_ab("phoenix", "E").get("start", 0)) == 0, "Hot Hands is now bought")
	check(_ab("jett", "E").get("signature", false) and int(_ab("jett", "E").params.kills_to_reset) == 2, "Tailwind: signature, two kills recharge it")
	check(float(_ab("brimstone", "E").params.recharge) == 30.0 and float(_ab("omen", "E").params.recharge) == 30.0,
		"controller smokes recharge every 30 s")
	check(float(_ab("breach", "E").params.recharge) == 35.0, "Fault Line recharges in 35 s")
	check(float(_ab("sage", "E").params.recharge) == 40.0, "Healing Orb recharges in 40 s")
	check(Hitbox.HEAD_RADIUS >= 0.19, "head hitboxes are bigger (%.2f m)" % Hitbox.HEAD_RADIUS)
	check(float(GameData.weapon("vandal").spread.base) <= 0.16 and float(GameData.weapon("phantom").spread.walk) <= 0.9,
		"guns are more accurate (Vandal first shot %.2f deg)" % float(GameData.weapon("vandal").spread.base))


func _kit_tests() -> void:
	section("Signatures & kill recharge")
	var k := AbilityKit.new(GameData.agent("phoenix"))
	k.round_reset()
	check(k.charges.Q == 1, "Phoenix starts the round with 1 free Curveball")
	check(k.can_buy("Q") and k.price("Q") > 0, "and can buy a second")
	k.consume("Q")
	k.on_kill()
	check(k.charges.Q == 0, "one kill: not yet")
	k.on_kill()
	check(k.charges.Q == 1, "two kills: one Curveball back")
	k.charges.Q = 2
	k.on_kill()
	k.on_kill()
	check(k.charges.Q == 2, "never above the max of 2")
	var j := AbilityKit.new(GameData.agent("jett"))
	j.round_reset()
	j.consume("E")
	j.on_kill()
	j.on_kill()
	check(j.charges.E == 1, "Jett: two kills recharge Tailwind")
	var b := AbilityKit.new(GameData.agent("brimstone"))
	b.round_reset()
	b.consume("E")
	check(absf(float(b.recharge_left.E) - 30.0) < 0.01, "Sky Smoke starts a 30 s recharge when used")
	for i in 301:
		b.tick(0.1)
	check(b.charges.E >= 1, "and comes back after 30 s")
	var s := AbilityKit.new(GameData.agent("sage"))
	s.round_reset()
	s.consume("E")
	check(absf(float(s.recharge_left.E) - 40.0) < 0.01, "Healing Orb: 40 s")
	var br := AbilityKit.new(GameData.agent("breach"))
	br.round_reset()
	br.consume("E")
	check(absf(float(br.recharge_left.E) - 35.0) < 0.01, "Fault Line: 35 s")


func _range_tests() -> void:
	var rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child(rs)
	await _wait(20)
	var p: Player = rs.player
	var w: AbilityWorld = rs.world
	var bot: TrainingBot = rs.map.lane_bots[0]
	rs.set_bots_strafe(false)
	rs.set_duel_bot(false)

	section("Trademark pickup")
	rs.set_agent("chamber")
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

	section("Curveball left / right")
	rs.set_agent("phoenix")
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
	PlayerInput.curve_side = 1.0
	var tc: TouchControls = rs.touch
	tc._process(0.0)
	var curve_btn: TouchControls.TButton = null
	for bt in tc.buttons:
		if bt.id == "curve":
			curve_btn = bt
	check(curve_btn != null and curve_btn.shown, "Phoenix gets the left/right curve button")
	if curve_btn:
		tc._press(curve_btn)
		check(PlayerInput.curve_side == -1.0, "tapping it switches to left")
		tc._press(curve_btn)
		check(PlayerInput.curve_side == 1.0, "and back to right")
	rs.set_agent("jett")
	tc._process(0.0)
	check(curve_btn != null and not curve_btn.shown, "other agents don't see it")
	rs.set_agent("phoenix")

	section("Phoenix heals by touching his flames")
	w.clear_all()
	p.status.clear()
	p.health.reset(0)
	p.health.health = 40
	var at := p.global_position
	# A fire line just beside him: he touches its edge but isn't standing in it.
	w.spawn({"kind": "firewall", "pos": at + Vector3(0.9, 0, -3), "yaw": 0.0, "length": 8.0, "height": 3.0,
		"duration": 0.6, "dps": 30.0, "heal": 12.5, "team": -1, "caster": -1, "label": "Blaze"})
	await _wait(20)
	check(p.status.has("heal"), "touching the edge of Blaze starts healing")
	await _wait(60 * 2)
	check(p.health.health > 55, "and the heal keeps going after the fire is gone (40 -> %d)" % p.health.health)
	p.health.health = 40
	p.status.clear()
	w.spawn({"kind": "area", "style": "fire", "pos": at + Vector3(3.9, 0, 0), "radius": 3.8, "duration": 0.6, "dps": 60.0,
		"team": -1, "caster": -1, "label": "Hot Hands", "heal_caster": 12.5})
	await _wait(20)
	check(p.status.has("heal") and p.health.alive, "touching the edge of Hot Hands starts healing too")
	await _wait(60)
	rs.queue_free()
	await _wait(5)


func _buy_phase_tests() -> void:
	section("Before the round starts")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await _wait(30)
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	var p: Player = m.human
	check(m.phase == MatchManager.Phase.BUY and m.abilities_locked(), "buy phase: abilities are locked")
	p.kit.charges.C = 2
	p.kit.charges.Q = 2
	check(not m.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Cloudburst can't be thrown before the round")
	check(p.kit.charges.C == 2, "and no charge is lost")
	check(not m.world.activate(p, "E", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Tailwind can't be used before the round")
	check(m.world.activate(p, "Q", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Updraft works before the round")
	p.kit.ult_points = p.kit.ult_needed()
	check(not m.world.activate(p, "X", {}), "ultimates are locked before the round")
	await _wait(30)
	m.phase = MatchManager.Phase.COMBAT
	check(not m.abilities_locked(), "round started: abilities unlocked")
	check(m.world.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Cloudburst works once the round starts")
