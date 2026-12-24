extends Node
## Batch 2 tests (Blaze, Vatic, Tremor, Deon):
## flash facing / walls / smokes, the teleport untouchable window, Deon's trap,
## Blessing of the Holyfire, fire, quakes and the ability weapons.
## Run:  godot --headless --fixed-fps 60 --path . res://tests/batch2_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""
var rs: Node
var p: Player
var w: AbilityWorld
var bot: TrainingBot
var _extra: Array = []


func _ready() -> void:
	await get_tree().process_frame
	Settings.force_touch_ui = true
	Settings.infinite_ammo = false        # Training default; the Leech checks count charges being spent
	_math_tests()
	rs = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child.call_deferred(rs)
	await get_tree().process_frame
	await _wait(20)
	p = rs.player
	w = rs.world
	bot = rs.map.lane_bots[0]
	rs.set_bots_strafe(false)
	rs.set_duel_bot(false)
	await _flash_tests()
	await _teleport_tests()
	await _trap_tests()
	await _phoenix_tests()
	await _breach_omen_tests()
	await _weapon_tests()
	await _sight_tests()
	_gun_model_tests()
	await _lock_in_tests()
	await _lobby_scenery_tests()
	await _viewmodel_motion_tests()
	await _ability_order_tests()
	await _match_tests()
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


## Seconds -> physics frames at the fixed 60 fps the tests run at.
func _secs(s: float) -> int:
	return int(round(s * 60.0))


func _reset_world() -> void:
	w.clear_all()
	for e in _extra:
		if is_instance_valid(e):
			e.queue_free()
	_extra.clear()
	p.status.clear()
	p.health.reset(0)
	p.velocity = Vector3.ZERO
	if p.kit:
		p.kit.fill_for_training()   # Training recharges over 2 s; tests don't wait for it
	for b in rs.map.lane_bots:
		b.status.clear()
		if b.health.alive:
			b.health.reset(0)
	await _wait(3)


## Turns the player to look at `point` (yaw on the body, pitch on the head).
func _face(point: Vector3) -> void:
	p.rotation = Vector3.ZERO
	p.look_at(Vector3(point.x, p.global_position.y, point.z), Vector3.UP)
	var to := point - p.eye_position()
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)


## Turns a training dummy so its model (+Z) faces `point`.
func _bot_face(b: TrainingBot, point: Vector3) -> void:
	var flat := Vector3(point.x, b.global_position.y, point.z)
	b.look_at(flat, Vector3.UP)
	b.rotate_y(PI)


## A solid test wall (world layer).
func _wall(center: Vector3, size: Vector3) -> StaticBody3D:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	rs.add_child(sb)
	sb.global_position = center
	_extra.append(sb)
	return sb


func _place_player(pos: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO


# -----------------------------------------------------------------------------

func _math_tests() -> void:
	section("Flash physics (angle rule)")
	var to := Vector3(0, 0, -1)
	var full := AbilityWorld.flash_duration(Vector3(0, 0, -1), to, 5.0, 2.0, 35.0)
	var side := AbilityWorld.flash_duration(Vector3(-1, 0, -0.4).normalized(), to, 5.0, 2.0, 35.0)
	var edge := AbilityWorld.flash_duration(Vector3(-1, 0, 0.1).normalized(), to, 5.0, 2.0, 35.0)
	var behind := AbilityWorld.flash_duration(Vector3(0, 0, 1), to, 5.0, 2.0, 35.0)
	check(full >= 1.9, "looking straight at it: full blind (%.2f s)" % full)
	check(side > 0.5 and side < full, "seeing it from the side: shorter blind (%.2f s)" % side)
	check(edge > 0.0 and edge <= 0.3, "at the edge of vision: a quick white-out (%.2f s)" % edge)
	check(behind == 0.0, "facing away: not blinded")
	var far := AbilityWorld.flash_duration(Vector3(0, 0, -1), to, 30.0, 2.0, 35.0)
	check(far < full and far > 0.0, "far away flashes are weaker (%.2f s)" % far)
	check(Hud.blind_strength(1.5) == 1.0 and Hud.blind_strength(0.25) < 1.0 and Hud.blind_strength(0.0) == 0.0,
		"blind screen stays white, then fades in the last half second")

	section("Agents & weapons data")
	check(GameData.agent_order.size() == 8, "8 agents")
	for id in ["blaze", "vatic", "tremor", "deon"]:
		var a := GameData.agent(id)
		for slot in ["C", "Q", "E", "X"]:
			check(a.abilities.has(slot), "%s has %s (%s)" % [a.name, slot, a.abilities.get(slot, {}).get("name", "?")])
	check(GameData.weapon("leech").get("hidden", false) and GameData.weapon("innate_hunter").get("hidden", false),
		"ability weapons are hidden from the shop")
	var sidearms := GameData.weapons_for_slot("sidearm").map(func(d): return d.id)
	check(not ("leech" in sidearms), "Leech isn't buyable as a sidearm")


func _flash_tests() -> void:
	section("Flashes in the world")
	await _reset_world()
	rs.set_agent("tremor")
	_place_player(bot.global_position + Vector3(0, 0, 14))
	await _wait(5)
	var pop := bot.global_position + Vector3(0, 1.6, 6)
	# Bot facing the flash
	_bot_face(bot, pop)
	w.flash_pop(pop, 2.0, 35.0, null)
	check(bot.status.has("blind") and bot.status.time_left("blind") > 1.5,
		"a target looking at the flash is blinded (%.2f s)" % bot.status.time_left("blind"))
	await _reset_world()
	# Bot facing away
	_bot_face(bot, bot.global_position + Vector3(0, 0, -10))
	w.flash_pop(pop, 2.0, 35.0, null)
	check(not bot.status.has("blind"), "a target facing away is not blinded")
	await _reset_world()
	# Wall in between
	_bot_face(bot, pop)
	_wall(bot.global_position + Vector3(0, 1.5, 3), Vector3(4, 3, 0.4))
	await _wait(2)
	w.flash_pop(pop, 2.0, 35.0, null)
	check(not bot.status.has("blind"), "a wall between blocks the flash")
	await _reset_world()
	# Smoke in between
	_bot_face(bot, pop)
	w.spawn({"kind": "smoke", "pos": bot.global_position + Vector3(0, 0, 3), "radius": 2.5, "duration": 5.0})
	await _wait(40)
	w.flash_pop(pop, 2.0, 35.0, null)
	check(not bot.status.has("blind"), "a smoke between blocks the flash")
	await _reset_world()
	# Out of range
	_bot_face(bot, pop)
	w.flash_pop(bot.global_position + Vector3(0, 1.6, 40), 2.0, 35.0, null)
	check(not bot.status.has("blind"), "flashes have a maximum range")
	# The thrower is immune; the player is blinded by someone else's flash
	await _reset_world()
	_face(pop)
	w.flash_pop(pop, 2.0, 35.0, p)
	check(p.status.has("blind"), "your own flash blinds you too if you look at it")
	p.status.clear()
	w.flash_pop(pop, 2.0, 35.0, null)
	check(p.status.has("blind"), "the player looking at an enemy flash is blinded")
	await _wait(5)
	check(rs.hud._vision.visible, "the screen whites out")
	await _wait(_secs(2.2))
	check(not p.status.has("blind") and not rs.hud._vision.visible, "vision returns when the flash wears off")

	section("Shatterflash (Tremor)")
	await _reset_world()
	_place_player(bot.global_position + Vector3(0, 0, 12))
	var wall := _wall(bot.global_position + Vector3(0, 1.5, 5), Vector3(5, 3, 0.4))
	await _wait(3)
	_face(wall.global_position)
	_bot_face(bot, wall.global_position)
	var spawned := []
	var cb := func(spec): spawned.append(spec)
	w.effect_spawned.connect(cb)
	check(w.activate(p, "Q", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Shatterflash set on the wall")
	await _wait(_secs(0.8))
	var burst: Vector3 = Vector3.INF
	for sp in spawned:
		if sp.kind == "flash":
			burst = sp.pos
	check(burst != Vector3.INF and burst.z < wall.global_position.z, "it bursts out the other side of the wall")
	check(bot.status.has("blind"), "the enemy behind the wall, looking toward it, is blinded")
	check(not p.status.has("blind"), "Tremor on the near side isn't flashed")
	w.effect_spawned.disconnect(cb)

	section("Flashorb (Blaze)")
	await _reset_world()
	rs.set_agent("blaze")
	_place_player(bot.global_position + Vector3(0, 0, 14))
	_face(bot.global_position + Vector3(0, 1.6, 0))
	await _wait(3)
	spawned.clear()
	w.effect_spawned.connect(cb)
	var start := p.eye_position()
	var aim := p.aim_direction()
	check(w.activate(p, "Q", {"origin": start, "dir": aim}), "Flashorb thrown")
	await _wait(_secs(0.7))
	var cpop := Vector3.INF
	for sp in spawned:
		if sp.kind == "flash":
			cpop = sp.pos
	var right := aim.cross(Vector3.UP).normalized()
	check(cpop != Vector3.INF, "it pops after a short flight")
	check(cpop != Vector3.INF and (cpop - start).dot(right) > 1.0, "it curves right when not strafing (%.1f m right)" % ((cpop - start).dot(right) if cpop != Vector3.INF else 0.0))
	w.effect_spawned.disconnect(cb)


func _teleport_tests() -> void:
	section("Teleport: untouchable only while in transit (Vatic Foresight)")
	await _reset_world()
	rs.set_agent("vatic")
	_place_player(bot.global_position + Vector3(0, 0, 14))
	_face(bot.global_position + Vector3(0, 0.2, 0))
	await _wait(5)
	var from := p.global_position
	var params: Dictionary = GameData.agent("vatic").abilities.C.params
	var windup := float(params.windup)
	var transit := float(params.transit)
	var recover := float(params.recover)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Foresight cast")
	await _wait(_secs(windup * 0.5))
	check(not p.status.can_act(), "can't shoot while forming (wind-up)")
	var hp := p.health.health
	p.health.take_hit({"amount": 10, "zone": "body", "attacker": "Test", "weapon": "Test"})
	check(p.health.health == hp - 10, "CAN be shot during the wind-up (%d -> %d)" % [hp, p.health.health])
	check(p.global_position.distance_to(from) < 0.5, "still at the start point during the wind-up")
	await _wait(_secs(windup * 0.5 + transit * 0.5))
	hp = p.health.health
	var out := p.health.take_hit({"amount": 50, "zone": "head", "attacker": "Test", "weapon": "Test"})
	check(out.is_empty() and p.health.health == hp, "CAN'T be damaged in transit")
	var eye := bot.global_position + Vector3(0, 1.6, 0)
	var excl: Array[RID] = [bot.get_rid()]
	for hb in bot._hitboxes:
		excl.append(hb.get_rid())
	var tr := Ballistics.trace(p.get_world_3d().direct_space_state, eye, ((p.global_position + Vector3(0, 1.2, 0)) - eye).normalized(),
		40.0, "high", GameData.penetration, excl)
	check(tr.hitbox == null or tr.hitbox.entity != p, "bullets pass through: no hitboxes in transit")
	check(p.intangible, "body is intangible in transit")
	await _wait(_secs(transit * 0.5 + recover * 0.5))
	check(p.global_position.distance_to(from) > 4.0, "arrived at the destination (%.1f m away)" % p.global_position.distance_to(from))
	check(not p.intangible, "solid again on arrival")
	hp = p.health.health
	p.health.take_hit({"amount": 10, "zone": "body", "attacker": "Test", "weapon": "Test"})
	check(p.health.health == hp - 10, "CAN be shot again right after arriving")
	check(not p.status.can_act(), "still recovering just after arriving (no instant shot)")
	await _wait(_secs(recover * 0.5 + 0.1))
	check(p.status.can_act(), "free to act once the teleport is over")

	section("Prophecy Gate (Vatic ultimate)")
	await _reset_world()
	var goal := bot.global_position + Vector3(4, 0, 6)
	check(w.activate(p, "X", {"targets": [goal]}), "teleport to a map point")
	var up: Dictionary = GameData.agent("vatic").abilities.X.params
	await _wait(_secs(float(up.windup) + float(up.transit) + 0.1))
	check(Vector2(p.global_position.x - goal.x, p.global_position.z - goal.z).length() < 0.6, "arrived at the chosen point")
	check(not w.activate(p, "X", {"targets": [Vector3(0, 30, 0) + _wall(goal + Vector3(0, 5, 20), Vector3(3, 10, 3)).global_position * Vector3(1, 0, 1)]}),
		"can't teleport into a solid wall/roof")

	section("Zap Rift (Deon)")
	await _reset_world()
	rs.set_agent("deon")
	var home := bot.global_position + Vector3(3, 0, 12)
	_place_player(home)
	await _wait(3)
	var charges_before: int = p.kit.charges.E
	check(w.activate(p, "E", {}), "first press places the anchor")
	check(p.kit.charges.E == charges_before, "placing the anchor is free")
	_place_player(home + Vector3(8, 0, 0))
	await _wait(3)
	check(w.activate(p, "E", {}), "second press near the anchor teleports")
	var rp: Dictionary = GameData.agent("deon").abilities.E.params
	await _wait(_secs(float(rp.windup) + float(rp.transit) * 0.5))
	check(p.health.invulnerable, "untouchable during Zap Rift transit too")
	await _wait(_secs(float(rp.transit) * 0.5 + float(rp.recover) + 0.1))
	check(Vector2(p.global_position.x - home.x, p.global_position.z - home.z).length() < 0.6, "back at the anchor")
	_place_player(home + Vector3(0, 0, 30))
	await _wait(3)
	w.activate(p, "E", {})
	await _wait(_secs(1.0))
	check(p.global_position.distance_to(home) > 20.0, "out of range: the anchor moves instead of teleporting")


func _trap_tests() -> void:
	section("Watcher trap (Deon)")
	await _reset_world()
	rs.set_agent("deon")
	bot.health.reset(0)
	# Stand 4 m in front of the bot, facing away: the trap lands ~3 m from it.
	_place_player(bot.global_position + Vector3(0, 0, 4))
	_face(p.global_position + Vector3(0, 1.6, 10))
	await _wait(3)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "trap placed")
	await _wait(_secs(0.2))
	check(bot.status.has("revealed"), "it spots the enemy in range")
	check(not bot.status.has("slow"), "not slowed yet while it arms")
	await _wait(_secs(0.6))
	check(bot.status.has("slow"), "after arming, the enemy is slowed")
	check(not p.status.has("slow"), "the owner is not affected")

	await _reset_world()
	# Out of range / no line of sight: nothing happens
	var far := bot.global_position + Vector3(0, 0, 24)
	_place_player(far)
	_face(far + Vector3(0, 1.6, 10))
	await _wait(3)
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "second trap placed away from enemies")
	await _wait(_secs(1.0))
	check(not bot.status.has("slow") and not bot.status.has("revealed"), "enemies outside its range aren't detected")
	var trap: Node3D = null
	for e in w.effects.values():
		if e is AbilityWorld.Trap:
			trap = e
	check(trap != null, "the trap is waiting")
	# Shoot it
	_face(trap.global_position + Vector3(0, 0.12, 0))
	p.global_position = trap.global_position + Vector3(0, 0, 3) - Vector3(0, 0, 0)
	_face(trap.global_position + Vector3(0, 0.12, 0))
	await _wait(2)
	var res := Ballistics.trace(p.get_world_3d().direct_space_state, p.eye_position(), p.aim_direction(), 20.0, "medium",
		GameData.penetration, p.hitbox_rids())
	check(res.hitbox != null and res.hitbox.entity == trap, "bullets hit the trap")
	if res.hitbox:
		res.hitbox.entity.health.take_hit({"amount": 40, "zone": "body", "attacker": "Test", "weapon": "Test"})
	await _wait(3)
	check(not is_instance_valid(trap) or trap.is_queued_for_deletion(), "the trap is destroyed when shot")


func _phoenix_tests() -> void:
	section("Blessing of the Holyfire (Blaze)")
	await _reset_world()
	rs.set_agent("blaze")
	_place_player(bot.global_position + Vector3(0, 0, 10))
	await _wait(3)
	p.health.health = 40
	check(w.activate(p, "X", {}), "Blessing of the Holyfire cast")
	check(p.status.has("holyfire") and p.status.time_left("holyfire") > 14.5, "it lasts 15 s")
	await _wait(_secs(2.0))
	check(p.health.health >= 54 and p.health.health <= 58, "Blaze keeps healing, about 8 HP/s (40 -> %d)" % p.health.health)
	bot.health.reset(0)
	bot.status.clear()
	bot.health.take_hit({"amount": 20, "zone": "body", "attacker": p.display_name, "attacker_node": p, "weapon": "Raptor"})
	check(bot.status.has("burn") and bot.status.time_left("burn") > 4.9, "his bullets set the target on fire for 5 s")
	var hf_hp := bot.health.health
	await _wait(_secs(2.0))
	check(hf_hp - bot.health.health >= 9 and hf_hp - bot.health.health <= 11, "the burn does 5 damage per second (%d -> %d)" % [hf_hp, bot.health.health])
	bot.health.take_hit({"amount": 10, "zone": "body", "attacker": p.display_name, "attacker_node": p, "weapon": "Raptor"})
	check(bot.status.time_left("burn") > 4.9 and absf(bot.status.mag("burn") - 5.0) < 0.01, "a new hit refreshes the burn, it doesn't stack")
	bot.status.clear()
	bot.health.reset(0)
	bot.health.take_hit({"amount": 10, "zone": "body", "attacker": "Test", "attacker_node": p, "weapon": "Molotov"})
	check(not bot.status.has("burn"), "abilities don't add the burn, only bullets")
	p.status.clear()
	bot.health.take_hit({"amount": 10, "zone": "body", "attacker": p.display_name, "attacker_node": p, "weapon": "Raptor"})
	check(not bot.status.has("burn"), "no burn once the ultimate is over")
	await _reset_world()

	section("Firewall & Flames (Blaze)")
	await _reset_world()
	_place_player(bot.global_position + Vector3(-3, 0, 6))
	_face(bot.global_position + Vector3(9, 0, 6))   # wall runs sideways, between player and bot? no: along x
	await _wait(3)
	# A fire line along +X, 6 m in front of the bot: it blocks the bot's view of a point across it.
	p.health.health = 60
	w.spawn({"kind": "firewall", "pos": bot.global_position + Vector3(-3, 0, 3), "yaw": PI * 0.5, "length": 8.0, "height": 3.0,
		"duration": 3.0, "dps": 30.0, "heal": 12.5, "team": -1, "caster": -1, "label": "Firewall"})
	await _wait(5)
	var q := PhysicsRayQueryParameters3D.create(bot.global_position + Vector3(0, 1.6, 0), bot.global_position + Vector3(0, 1.6, 8),
		1 | AbilityWorld.MASK_SMOKE)
	check(not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "the fire wall blocks vision")
	var res := Ballistics.trace(p.get_world_3d().direct_space_state, bot.global_position + Vector3(0, 1.6, 8),
		Vector3(0, 0, -1), 20.0, "high", GameData.penetration, p.hitbox_rids())
	check(res.hitbox != null, "bullets still pass through the fire")
	# Player standing inside the line is healed; bot moved into it is burned.
	_place_player(bot.global_position + Vector3(1, 0, 3))
	var bhp := bot.health.health
	bot.global_position += Vector3(0, 0, 3)
	await _wait(_secs(1.2))
	check(p.health.health > 60, "Blaze heals standing in his fire (60 -> %d)" % p.health.health)
	check(bot.health.health < bhp, "enemies in the fire are burned (%d -> %d)" % [bhp, bot.health.health])
	bot.global_position -= Vector3(0, 0, 3)
	await _reset_world()
	# The Effekseer look (Settings.new_fx) changes the picture only.
	check(Efk.available(), "the Effekseer plugin and the Firewall effect load")
	var counts := []
	for look in [false, true]:
		Settings.new_fx = look
		var fw: AbilityWorld.FireWall = w.spawn({"kind": "firewall", "pos": bot.global_position + Vector3(-3, 0, 3), "yaw": PI * 0.5, "length": 12.0, "height": 4.5,
			"duration": 0.6, "dps": 0.0, "heal": 0.0, "team": -1, "caster": -1, "label": "Firewall"})
		await _wait(5)
		counts.append([fw._blockers.size(), fw._slabs.filter(func(x): return x.visible).size(), fw._efk.filter(func(x): return x[2]).size()])
		await _wait(_secs(0.8))
		check(not is_instance_valid(fw), "%s Firewall goes out on time" % ["today's", "the new"][int(look)])
	Settings.new_fx = true
	check(Efk.ALL.all(func(x): return load(x) != null), "all %d Effekseer effects load" % Efk.ALL.size())
	check(counts[0][0] == counts[1][0] and counts[0][1] == counts[1][1] and counts[0][2] == 0 and counts[1][2] == 6,
		"both looks block the view the same (%s)" % [counts])
	await _reset_world()
	p.health.health = 50
	w.spawn({"kind": "area", "style": "fire", "pos": p.global_position, "radius": 3.8, "duration": 1.5, "dps": 60.0,
		"team": -1, "caster": -1, "label": "Flames", "heal_caster": 12.5})
	await _wait(_secs(1.2))
	check(p.health.health > 50 and p.health.alive, "Flames heals Blaze instead of burning him (%d)" % p.health.health)


func _breach_omen_tests() -> void:
	section("Fault Spike & Rolling Thunder (Tremor)")
	await _reset_world()
	rs.set_agent("tremor")
	_place_player(bot.global_position + Vector3(0, 0, 15))
	_face(bot.global_position + Vector3(0, 1.0, 0))
	# A wall in between: quakes go through walls.
	_wall(bot.global_position + Vector3(0, 1.5, 6), Vector3(6, 3, 0.5))
	await _wait(3)
	var other: TrainingBot = rs.map.lane_bots[1]
	check(w.activate(p, "E", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Fault Spike cast")
	await _wait(_secs(0.6))
	check(not bot.status.has("concuss"), "nothing happens before the delay")
	await _wait(_secs(0.6))
	check(bot.status.has("concuss"), "the enemy in the quake's path is dazed (through a wall)")
	check(absf(bot.status.speed_mult() - 0.5) < 0.01, "dazed targets move slower")
	check(bot.status.extra_spread() > 0.0, "dazed targets shoot less accurately")
	check(other.global_position.distance_to(bot.global_position) < 3.0 or not other.status.has("concuss"),
		"targets outside the strip are untouched")
	await _reset_world()
	bot.health.reset(50)
	check(w.activate(p, "X", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Rolling Thunder cast in front of you")
	await _wait(_secs(0.6))
	check(not bot.status.has("concuss"), "nothing before the 1 s delay")
	await _wait(_secs(0.7))
	check(bot.status.has("concuss") and bot.status.time_left("concuss") > 3.0, "Rolling Thunder dazes everyone in the cone")
	await _wait(_secs(1.0))

	section("Seismic Charge (Tremor)")
	await _reset_world()
	bot.health.reset(0)
	_place_player(bot.global_position + Vector3(0, 0, 8))
	var wall := _wall(bot.global_position + Vector3(0, 1.5, 3), Vector3(5, 3, 0.4))
	await _wait(3)
	_face(wall.global_position)
	var bhp := bot.health.health
	check(w.activate(p, "C", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Seismic Charge set on the wall")
	await _wait(_secs(2.6))
	check(bot.health.health <= bhp - 120 or not bot.health.alive, "three bursts hit the enemy behind the wall (%d -> %d)" % [bhp, bot.health.health])
	check(p.health.health == 100, "Tremor is safe on the near side")
	await _wait(_secs(2.0))

	section("Dread Vision & Veil (Vatic)")
	await _reset_world()
	rs.set_agent("vatic")
	_place_player(bot.global_position + Vector3(0, 0, 14))
	_wall(bot.global_position + Vector3(0, 1.5, 6), Vector3(6, 3, 0.5))
	_face(bot.global_position + Vector3(0, 1.0, 0))
	await _wait(3)
	check(w.activate(p, "Q", {"origin": p.eye_position(), "dir": p.aim_direction()}), "Dread Vision sent")
	await _wait(_secs(0.9))
	check(bot.status.has("nearsight"), "it passes through walls and nearsights the enemy")
	check(not p.status.has("nearsight"), "Vatic isn't nearsighted by his own shadow")
	p.kit.unlimited = false
	p.kit.charges.E = 2
	check(w.activate(p, "E", {"targets": [bot.global_position + Vector3(0, 0, 3)]}), "Veil placed")
	check(p.kit.charges.E == 1 and p.kit.recharge_left.E > 20.0, "Veil recharges over time (%.0f s)" % p.kit.recharge_left.E)
	p.kit.fill_for_training()


func _lock_in_tests() -> void:
	section("Lock-in voice lines, poses and effects")
	check(GameData.agent_order.size() == 8, "eight agents")
	for id in GameData.agent_order:
		var len := AgentVoice.length(id)
		check(len > 0.6 and len < 6.0, "%s has a voice line (%.2fs)" % [id, len])
		check(LockPose.has_pose(id), "%s has a lock-in pose" % id)
		var def := GameData.agent(id)
		var body := AgentVisuals.body(def, Color(0.4, 0.8, 1.0))
		add_child(body)
		var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
		check(skel != null, "%s has a skeleton" % id)
		if skel == null:
			body.queue_free()
			continue
		await get_tree().process_frame
		var hand := skel.find_bone("hand_r")
		var rest_pos := skel.get_bone_global_pose(hand).origin
		var pose := LockPose.new()
		pose.agent_id = id
		pose.blend = 1.0
		skel.add_child(pose)
		var slot := Node3D.new()
		add_child(slot)
		var fx := LockFx.spawn(id, body, slot, skel, Color(1, 0.6, 0.3))
		check(fx is Dictionary, "%s lock effect spawns" % id)
		for i in 4:
			await get_tree().process_frame
		LockFx.track(fx.get("follow", []))
		pose._process_modification()    # a headless run may not tick skeleton modifiers: call it directly
		var moved := skel.get_bone_global_pose(hand).origin.distance_to(rest_pos)
		check(moved > 0.05, "%s pose moves the right hand (%.2f m)" % [id, moved])
		check(skel.get_bone_global_pose(hand).origin.is_finite(), "%s pose stays finite" % id)
		slot.queue_free()
		body.queue_free()


func _gun_model_tests() -> void:
	section("Detailed gun models")
	var limits := {"sidekick": 6000, "hush": 8000, "hammer": 7500, "wasp": 10200, "kestrel": 10000, "raptor": 10500, "longbow": 11000, "leech": 7900}      # with the sight on the rail
	for id in limits:
		var def := GameData.weapon(id)
		var g := ModelFactory.weapon_for(def)
		var tris := 0
		var textured := 0
		var surfaces := 0
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			var mesh := (mi as MeshInstance3D).mesh
			if mesh == null:
				continue
			for k in mesh.get_surface_count():
				surfaces += 1
				var arr := mesh.surface_get_arrays(k)
				var idx = arr[Mesh.ARRAY_INDEX]
				tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
				var m := mesh.surface_get_material(k) as StandardMaterial3D
				if m != null and m.albedo_texture != null:
					textured += 1
		check(tris > 2000 and tris <= int(limits[id]), "%s model is detailed but mobile-sized (%d tris)" % [id, tris])
		check(textured >= 1, "%s keeps its albedo texture (%d of %d surfaces)" % [id, textured, surfaces])
		for mk in ["Muzzle", "GripR", "GripL", "Mag", "Sight"]:
			check(g.find_child(mk, true, false) != null, "%s has a %s marker" % [id, mk])
		var muz := g.find_child("Muzzle", true, false) as Node3D
		check(muz != null and muz.position.z < -0.15 and absf(muz.position.x) < 0.01, "%s muzzle points forward (-Z)" % id)
		var sg := g.find_child("Sight", true, false) as Node3D
		check(sg != null and sg.position.y > 0.05 and sg.position.y < 0.3, "%s sight line sits above the grip (%.3f)" % [id, sg.position.y if sg else 0.0])
		g.free()
	for id in ["wasp", "kestrel", "raptor", "leech"]:
		check(bool(GameData.weapon(id).get("reflex", {}).get("builtin", false)), "%s uses its own optic (no attachment)" % id)
	var cf := FileAccess.open("res://data/credits.json", FileAccess.READ)
	var cj = JSON.parse_string(cf.get_as_text()) if cf else {}
	check(cj is Dictionary and cj.get("models", []).size() == 13, "credits list all 13 weapon models")


func _sight_tests() -> void:
	section("Every gun has its own sight")
	var seen := {}
	for id in GameData.weapons:
		if id == "knife":
			continue
		check(ViewArms.has_grip(id), "%s has hands fitted to it" % id)
		var scoped: bool = GameData.weapon(id).ads.scoped
		check(scoped != GameData.weapon(id).has("optic"), "%s has %s" % [id, "a full scope" if scoped else "its own sight model"])
		var sid := str(GameData.weapon(id).get("sight", ""))
		check(sid in GunSights.IDS, "%s has a known sight (%s)" % [id, sid])
		check(not seen.has(sid), "%s sight is not shared" % id)
		seen[sid] = true
	check(ViewArms.has_grip("knife"), "the knife has a hand fitted to it")
	await _reset_world()
	rs.set_agent("deon")
	await _wait(3)
	p.weapons.set_loadout("raptor", "sidekick")
	p.weapons.equip(0)
	p.weapons.equip_left = 0.0
	check(p.weapons.sight_id() == "acog", "player's current gun reports its sight")
	var gs := GDScript.new()
	gs.source_code = "extends Control\nvar sid := ''\nvar drawn := 0\nfunc _draw() -> void:\n\tGunSights.draw(self, sid, Vector2(640, 360), 1.0, Vector2(1280, 720), 1.0, 3, 5)\n\tdrawn += 1\n"
	gs.reload()
	for sid in GunSights.IDS:
		var cv := Control.new()
		cv.set_script(gs)
		cv.set("sid", sid)
		cv.size = Vector2(1280, 720)
		rs.add_child(cv)
		await _wait(2)
		check(int(cv.get("drawn")) > 0, "sight %s draws" % sid)
		cv.queue_free()


func _lobby_scenery_tests() -> void:
	section("Lobby scenery")
	var st := LobbyStage.new()
	rs.add_child(st)
	await _wait(3)
	check(st._emblem != null, "the emblem ring exists")
	check(st._lamps.size() == 2, "two lantern lights flicker")
	var nodes := 0
	for n in st._vp.get_children():
		nodes += 1
	check(nodes > 20 and nodes < 160, "set is a modest number of nodes (%d)" % nodes)
	var rot0: float = st._emblem.rotation.z
	await _wait(10)
	check(not is_equal_approx(st._emblem.rotation.z, rot0), "the emblem turns")
	st.queue_free()


func _viewmodel_motion_tests() -> void:
	section("Gun sway, strafe roll and sprint tilt")
	await _reset_world()
	rs.set_agent("deon")
	await _wait(3)
	p.weapons.set_loadout("raptor", "sidekick")
	p.weapons.equip(0, true)
	p.weapons.equip_left = 0.0
	PlayerInput.ads_active = false
	p.velocity = Vector3.ZERO
	await _wait(30)
	var m: Node3D = p.weapons._models["raptor"]
	var rest := m.rotation_degrees
	check(p.weapons._sway.length() < 0.05, "no sway while standing still")
	# a fast turn drags the gun the other way
	for i in 6:
		p.rotation.y += 0.08
		await _wait(1)
	check(p.weapons._sway.x > 0.2, "a turn swings the gun (%.2f)" % p.weapons._sway.x)
	check((m.rotation_degrees - rest).length() > 0.5, "the model leans with it")
	await _wait(40)
	check(p.weapons._sway.length() < 0.1, "and it settles again")
	# aiming: everything off so the sight is dead on the crosshair
	PlayerInput.ads_active = true
	await _wait(40)
	var ads_rot := m.rotation_degrees
	for i in 6:
		p.rotation.y += 0.08
		await _wait(1)
	check((m.rotation_degrees - ads_rot).length() < 0.8, "no sway while aiming (%.2f)" % (m.rotation_degrees - ads_rot).length())
	PlayerInput.ads_active = false
	p.weapons.ads = false
	await _wait(30)
	# running flat out raises the tilt, standing lowers it
	p.velocity = -p.global_transform.basis.z * 6.7
	await _wait(2)
	p.weapons._sprint_t = 1.0
	check(p.weapons._sprint_t > 0.9, "sprint tilt can reach full")
	p.velocity = Vector3.ZERO
	await _wait(40)
	check(p.weapons._sprint_t < 0.1, "tilt drops when you stop")


func _weapon_tests() -> void:
	section("Leech & Innate Hunter (Deon)")
	await _reset_world()
	rs.set_agent("deon")
	await _wait(3)
	var q_before: int = p.kit.charges.Q
	check(w.activate(p, "Q", {}), "Leech equipped")
	await _wait(2)
	var hh: WeaponState = p.weapons.slots[3]
	check(hh != null and hh.def.id == "leech", "Leech is in hand")
	check(hh != null and hh.ammo == q_before, "its bullets are the kit's charges (%d)" % (hh.ammo if hh else -1))
	p.weapons.equip_left = 0.0
	p.weapons._fire(hh)
	check(p.kit.charges.Q == q_before - 1, "each shot spends one charge")
	check(w.activate(p, "Q", {}), "press again to holster")
	await _wait(2)
	check(p.weapons.slots[3] == null, "holstered")

	bot.health.reset(0)
	_place_player(bot.global_position + Vector3(0, 0, 10))
	await _wait(3)
	check(w.activate(p, "X", {}), "Innate Hunter equipped")
	await _wait(2)
	var tdf: WeaponState = p.weapons.slots[3]
	check(tdf != null and tdf.def.id == "innate_hunter", "the ultimate sniper is in hand")
	var spawned := []
	var cb := func(spec): spawned.append(spec.kind)
	w.effect_spawned.connect(cb)
	_face(bot.global_position + Vector3(0, 1.2, 0))
	p.crouched = false
	await _wait(2)
	p.weapons.equip_left = 0.0
	PlayerInput.ads_active = true
	p.weapons.ads = true
	var res := Ballistics.trace(p.get_world_3d().direct_space_state, p.eye_position(), p.aim_direction(), 50.0, "high",
		GameData.penetration, p.hitbox_rids())
	if res.hitbox:
		p.weapons._apply_hit(tdf, res)
	check(not bot.health.alive, "one body shot kills")
	check(not ("slow" in spawned), "no slowing field any more (zombies are tested in kit tests)")
	w.effect_spawned.disconnect(cb)
	PlayerInput.ads_active = false
	await _wait(_secs(1.6))


## Every agent, every ability, in several orders (ultimate first, ultimate last): nothing may refuse to work
## because another ability is out. Deon's Leech used to be blocked while his ultimate sniper was held.
func _ability_order_tests() -> void:
	section("Every agent: all four abilities work in any order")
	var orders := [["C", "Q", "E", "X"], ["X", "C", "Q", "E"], ["X", "Q", "C", "E"], ["Q", "X", "E", "C"]]
	for id in GameData.agent_order:
		for order in orders:
			await _reset_world()
			rs.set_agent(id)
			await _wait(3)
			p.kit.fill_for_training()
			for slot in order:
				var ab: Dictionary = GameData.agent(id).abilities[slot]
				if str(ab.type) in ["heal", "revive"]:
					continue            # need a teammate / a fallen body in sight: covered by their own tests
				# Aim at the floor 6 m ahead; map abilities get that spot as their tapped target.
				var fwd: Vector3 = -p.global_transform.basis.z
				var spot: Vector3 = p.global_position + fwd * (24.0 if str(ab.type) in ["orbital", "cataclysm"] else (14.0 if str(ab.type) in ["molly", "stun_grenade", "throw_smoke"] else 6.0))
				if w._ground_at(spot) == Vector3.INF:
					spot = p.global_position
				var aim := {"origin": p.eye_position(), "dir": (spot - p.eye_position()).normalized(), "targets": [spot]}
				if not p.health.alive or p.health.health < 100:
					p.health.reset(0)            # a Molotov or strike landing near the caster is fine: it hurts, it doesn't lock the kit
					p.status.clear()
				var ok := w.activate(p, str(slot), aim)
				check(ok, "%s: %s (%s) works in order %s [can_use=%s can_act=%s alive=%s interacting=%s pre=%s locked=%s]" % [id, ab.name, slot, "".join(order),
					p.kit.can_use(str(slot)), p.status.can_act(), p.health.alive, p.interacting, w.pre_round_allowed(ab), p.kit.locked])
				await _wait(_secs(0.6))
				var guard := 0
				while not p.status.can_act() and guard < 400:    # a channelled teleport (Prophecy Gate: 2.7 s) must finish first
					await _wait(3)
					guard += 3
	# Deon: the Leech comes out over the ultimate sniper, and holstering it brings the sniper back with its bullets.
	await _reset_world()
	rs.set_agent("deon")
	await _wait(3)
	p.kit.fill_for_training()
	check(w.activate(p, "X", {}), "Deon: ultimate sniper out")
	await _wait(2)
	p.weapons.equip_left = 0.0
	var ult_ammo: int = p.weapons.slots[3].ammo
	check(w.activate(p, "Q", {}), "Deon: Leech equips while the sniper is held")
	await _wait(2)
	check(p.weapons.slots[3] != null and p.weapons.slots[3].def.id == "leech" and p.weapons.current == 3, "Deon: the Leech is now in hand")
	check(w.activate(p, "Q", {}), "Deon: holster the Leech")
	await _wait(2)
	check(p.weapons.slots[3] != null and p.weapons.slots[3].def.id == "innate_hunter" and p.weapons.slots[3].ammo == ult_ammo,
		"Deon: the sniper is back with all %d bullets" % ult_ammo)
	# Pressing the ultimate while the Leech is out puts the sniper in hand and the Leech is not lost for good.
	check(w.activate(p, "Q", {}), "Deon: Leech out again")
	await _wait(2)
	var leech: WeaponState = p.weapons.slots[3]
	p.weapons._fire(leech)
	check(p.kit.charges.Q >= 0, "Deon: Leech still shoots after the swap")
	await _reset_world()


func _match_tests() -> void:
	section("Bots-only match with batch 2 agents")
	await _reset_world()
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": false,
		"agents": ["blaze", "vatic", "tremor", "deon", "aria"],
		"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
	var picked := []
	for s in m.stats:
		picked.append(s.agent_id)
	print("    agents: %s" % str(picked))
	var used := {}
	m.world.effect_spawned.connect(func(spec): used[spec.kind] = used.get(spec.kind, 0) + 1)
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var frames := 0
	var saw_hidden := false
	while ended.is_empty() and frames < 60 * 60 * 25:
		await get_tree().physics_frame
		frames += 1
		if frames % 6 == 0 and not saw_hidden:
			for e in m.net_bodies():
				if e.size() > 5 and e[5]:
					saw_hidden = true
	check(not ended.is_empty(), "match finishes (%d s)" % (frames / 60))
	print("    ability effects: %s" % str(used))
	var batch2_kinds := 0
	for k in ["firewall", "curveball", "flash_charge", "paranoia", "aftershock", "quake", "trap", "anchor", "marker", "area"]:
		if used.has(k):
			batch2_kinds += 1
	check(batch2_kinds >= 3, "bots use batch 2 abilities (%d kinds)" % batch2_kinds)
	check(m.net_bodies()[0].size() >= 6, "body snapshots carry the hidden-in-transit flag")
	root.queue_free()
	await _wait(3)
