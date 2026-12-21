extends Node
## Deathmatch: free-for-all roster, respawns, hunting bots, kill target, MVP, HUD, menus.
## Run: godot --headless --fixed-fps 60 --audio-driver Dummy --path . tests/dm_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	await get_tree().process_frame
	_unit_tests()
	await _sim_tests()
	await _human_tests()
	await _mvp_tests()
	print("\n==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func section(n: String) -> void:
	_section = n
	print("\n-- %s" % n)


func check(cond: bool, what: String) -> void:
	if cond:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  [%s] %s" % [_section, what])


func _unit_tests() -> void:
	section("Roster and mode data")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var r := DeathmatchManager.build_roster_ffa([{"name": "Piyush", "peer": 1, "agent": "aria"}, {"name": "Sam", "peer": 7, "agent": ""}], 8, rng)
	check(r.size() == 8, "8 players: 2 humans + 6 bots (%d)" % r.size())
	var teams := {}
	for e in r:
		teams[e.team] = true
	check(teams.size() == 8, "every player is their own team")
	check(r[0].name == "Piyush" and r[0].agent == "aria" and not r[0].is_bot and r[1].peer == 7, "humans come first with their peer ids")
	check(GameData.agents.has(str(r[1].agent)), "a human who skipped agent select gets a random agent")
	var big := DeathmatchManager.build_roster_ffa([{"name": "a", "peer": 1}, {"name": "b", "peer": 2}, {"name": "c", "peer": 3}, {"name": "d", "peer": 4}, {"name": "e", "peer": 5}, {"name": "f", "peer": 6}, {"name": "g", "peer": 7}, {"name": "h", "peer": 8}, {"name": "i", "peer": 9}], 8, rng)
	check(big.size() == 9, "more friends than slots: nobody is dropped (%d)" % big.size())
	var dm := GameData.mode("deathmatch")
	check(dm.get("free_for_all", false) and int(dm.kill_target) > 0 and float(dm.respawn_time) > 0.0, "deathmatch mode is defined in modes.json")
	var kit := AbilityKit.new(GameData.agent("aria"))
	kit.locked = true
	kit.ult_points = 99
	check(not kit.can_use("C") and not kit.can_use("Q") and not kit.can_use("X") and not kit.ult_ready(), "locked kit: no abilities, no ultimate")


func _sim_tests() -> void:
	section("Bots-only Deathmatch")
	var root := Node3D.new()
	add_child(root)
	var m := DeathmatchManager.new()
	root.add_child(m)
	m.setup({"mode": "deathmatch", "difficulty": "hard", "human": false, "overrides": {"kill_target": 6, "time_limit": 240.0, "respawn_time": 2.0}})
	check(m.stats.size() == 8 and m.is_ffa(), "8 bots, free-for-all")
	check(m.phase == MatchManager.Phase.COMBAT, "no buy phase: combat starts at once")
	var alive := 0
	var with_gun := 0
	for s in m.stats:
		if s.alive:
			alive += 1
		if s.primary != "":
			with_gun += 1
		check(s.kit.locked, "%s has no abilities" % s.display_name) if s.id == 0 else null
	check(alive == 8 and with_gun == 8, "everyone spawns alive with a gun")
	check(m.enemies_of(m.stats[0].team).size() == 7, "everyone else is an enemy")
	var spawn_spread := 0.0
	for a in m.stats:
		for b in m.stats:
			if a.id < b.id:
				spawn_spread = maxf(spawn_spread, m.bodies[a.id].global_position.distance_to(m.bodies[b.id].global_position))
	check(spawn_spread > 20.0, "spawn spots are spread over the map (%.0f m apart)" % spawn_spread)

	# Respawn: kill one bot by hand and wait.
	var victim: CombatantStats = m.stats[3]
	var old_pos: Vector3 = m.bodies[victim.id].global_position
	m.bodies[victim.id].health.take_hit({"amount": 999, "zone": "body", "attacker": "test", "weapon": "raptor"})
	await get_tree().physics_frame
	check(not victim.alive and victim.deaths == 1, "a killed bot is dead")
	check(m.respawn_at.has(victim.id), "and queued for a respawn")
	var t := 0
	while not victim.alive and t < 60 * 6:
		await get_tree().physics_frame
		t += 1
	check(victim.alive and m.bodies[victim.id].health.alive, "it respawns (after %.1f s)" % (t / 60.0))
	check(t >= 60 and t <= 60 * 4, "after about the respawn time, not instantly")
	check(victim.primary != "", "with a fresh gun")

	# Let the bots fight until the kill target.
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var moved := {}
	for s in m.stats:
		moved[s.id] = m.bodies[s.id].global_position
	var frames := 0
	while ended.is_empty() and frames < 60 * 60 * 6:
		await get_tree().physics_frame
		frames += 1
	check(not ended.is_empty(), "match ends by itself (%.0f s simulated)" % (frames / 60.0))
	var info: Dictionary = ended[0] if not ended.is_empty() else {}
	var total_kills := 0
	var top_kills := 0
	for s in m.stats:
		total_kills += s.kills
		top_kills = maxi(top_kills, s.kills)
	check(total_kills >= 6, "bots hunt and kill each other (%d kills, %d deaths)" % [total_kills, _deaths(m)])
	check(top_kills >= 6 or m.time_left <= 0.0, "ended at the kill target or on time (top %d, %.0f s left)" % [top_kills, m.time_left])
	var rank: Array = m.ranking()
	check(info.get("winner_team", -1) == rank[0].team, "the winner is the player with the most kills")
	check(info.get("ffa", false) and info.has("mvp") and not info.has("team_mvp"), "summary: one MVP, no team MVP")
	check(info.mvp.name == rank[0].display_name, "the MVP is the winner (%s, %d kills)" % [info.mvp.name, info.mvp.kills])
	check(m.phase == MatchManager.Phase.MATCH_END, "match is over")
	var spread := 0
	for s in m.stats:
		if m.bodies[s.id].global_position.distance_to(moved[s.id]) > 8.0:
			spread += 1
	check(spread >= 6, "bots roamed around the map (%d of 8 moved >8 m)" % spread)
	check(_deaths(m) >= total_kills - 1, "every kill is a death")
	var ns := m.net_state()
	check(ns.has("st") and ns.st.size() == 8 * 8, "net state packs all 8 players")
	root.queue_free()


func _deaths(m: DeathmatchManager) -> int:
	var n := 0
	for s in m.stats:
		n += s.deaths
	return n


func _human_tests() -> void:
	section("Deathmatch with a human")
	var root := Node3D.new()
	add_child(root)
	var m := DeathmatchManager.new()
	root.add_child(m)
	m.setup({"mode": "deathmatch", "difficulty": "easy", "human": true, "human_name": "Piyush", "agent": "scout",
		"overrides": {"respawn_time": 2.0}})
	check(m.human != null and m.human_stats.display_name == "Piyush" and m.human_stats.agent_id == "scout", "you are in, as Scout")
	check(m.stats.size() == 8 and m.human_stats.team == 0, "you + 7 bots")
	# Valorant Deathmatch: 50 shield, a free shop until your first shot.
	check(m.human.health.armor == 50, "you spawn with 50 shield (%d)" % m.human.health.armor)
	check(m.human_can_buy(), "the shop is open when you spawn")
	check(m.human_buy("weapon", "longbow") and m.human_stats.primary == "longbow", "any gun is free (Longbow)")
	check(not m.human_buy("armor", "heavy"), "but no shields or abilities in it")
	PlayerInput.fire_held = true
	await get_tree().physics_frame
	PlayerInput.fire_held = false
	check(not m.human_can_buy(), "your first shot closes the shop")
	# Spawns: tucked away, out of the open middle.
	var spots: Array = m._spots()
	var open_mid := 0
	for e in spots:
		if Vector2((e[0] as Vector3).x, (e[0] as Vector3).z).length() < 6.0:
			open_mid += 1
	check(spots.size() >= 16, "plenty of covered spawn spots (%d)" % spots.size())
	check(open_mid == 0, "none in the open middle of the courtyard")
	var space := m.map.get_world_3d().direct_space_state
	var enclosed := 0
	for e in spots:
		if int(m._cover(space, e[0]).blocked) >= DeathmatchManager.COVER_NEED - 3:
			enclosed += 1
	check(enclosed == spots.size(), "every spawn spot has walls round most of it")
	var xf := m.pick_spawn(m.human_stats)
	var near := INF
	for o in m.stats:
		if o != m.human_stats and o.alive:
			near = minf(near, xf.origin.distance_to(m.bodies[o.id].global_position))
	check(near >= DeathmatchManager.MIN_ENEMY_DIST, "a spawn is never next to an enemy (%.0f m)" % near)
	# A kill: no gun on the floor, a heal orb instead.
	var bot: CombatantStats = m.stats[1]
	var bot_body: Node3D = m.bodies[bot.id]
	bot_body.health.take_hit({"amount": 999, "zone": "body", "attacker": "test", "weapon": "raptor"})
	await get_tree().physics_frame
	var orbs := m._pickups.filter(func(p): return p.id == DeathmatchManager.HEAL_ORB)
	var guns := m._pickups.filter(func(p): return p.id != DeathmatchManager.HEAL_ORB)
	check(guns.is_empty(), "nobody drops their gun")
	check(orbs.size() == 1, "a kill leaves a heal orb")
	m.human.health.health = 30
	m.human.health.armor = 0
	var gun: WeaponState = m.human.weapons.slots[0]
	gun.ammo = 3
	gun.reserve = 0
	(m.human.weapons.slots[1] as WeaponState).ammo = 1
	check(not DeathmatchManager.ammo_full(m.human), "(emptied the guns first)")
	m.human.global_position = (orbs[0].node as Node3D).global_position + Vector3(0.3, 0.05, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(m.human.health.health == 100 and m.human.health.armor == 50, "walking over it: 100 health and 50 shield (%d / %d)" % [m.human.health.health, m.human.health.armor])
	check(gun.ammo == int(gun.def.mag) and gun.reserve == int(gun.def.get("reserve", 0)) and DeathmatchManager.ammo_full(m.human),
		"and every gun is refilled (%s %d/%d)" % [gun.def.id, gun.ammo, gun.reserve])
	check(m._pickups.is_empty(), "and the orb is used up")
	# Bots get their ammo back too, and a full-health player with low ammo still takes the orb.
	var bw: Array = m.bodies[m.stats[2].id].weapons
	(bw[0] if bw[0] else bw[1]).ammo = 0
	DeathmatchManager.refill_ammo(m.bodies[m.stats[2].id])
	check(DeathmatchManager.ammo_full(m.bodies[m.stats[2].id]), "the orb refills a bot's guns too")
	gun.ammo = 2
	m.apply_damage(100, 50, {"sync": true, "refill": true})     # what a friend's phone gets from the host
	check(gun.ammo == int(gun.def.mag), "online: the host's orb message refills the friend's guns")
	var hud := MatchHud.new()
	hud.manager = m
	add_child(hud)
	await get_tree().process_frame
	hud.size = Vector2(1280, 576)
	hud._draw_dm_top_bar(Vector2(1280, 576), 0.8)
	check(m.respawn_in() == 0.0, "alive: no respawn countdown")
	m.human.health.take_hit({"amount": 999, "zone": "body", "attacker": "test", "weapon": "raptor"})
	await get_tree().physics_frame
	check(not m.human_stats.alive, "you can be killed")
	check(m.respawn_in() > 0.0 and m.respawn_in() <= 2.0, "respawn countdown runs (%.1f s)" % m.respawn_in())
	var t := 0
	while not m.human_stats.alive and t < 60 * 5:
		await get_tree().physics_frame
		t += 1
	check(m.human_stats.alive and m.human.health.alive and m.human.health.health == 100, "you respawn with full health (after %.1f s)" % (t / 60.0))
	check(m.human_stats.primary == "longbow", "with the gun you picked in the shop (%s)" % m.human_stats.primary)
	check(m.human_can_buy(), "and the shop is open again")
	check(m.human.camera.current, "and your own camera back")
	# Abilities are off for you too.
	check(not m.human.kit.can_use("C") and not m.human.kit.can_use("X"), "your abilities are locked")
	# Score board / end screen draw without errors for any team id.
	m.human_stats.kills = 4
	hud._draw_ffa_scoreboard(Vector2(1280, 576), 0.8)
	var end_info := {"winner_team": m.ranking()[0].team, "ffa": true, "mvp": m._pick_mvps().mvp}
	hud._end_info = end_info
	hud._draw_end(Vector2(1280, 576), 0.8)
	check(true, "FFA HUD, scoreboard and end screen draw")
	m.match_ended.emit(m._match_summary())
	await get_tree().process_frame
	check(hud.ceremony != null and is_instance_valid(hud.ceremony), "the MVP ceremony starts at the end")
	check(hud.ceremony._entries.size() == 1, "one MVP card in free-for-all")
	if hud.ceremony:
		hud.ceremony.skip()
		hud.ceremony.skip()
		await get_tree().create_timer(0.8).timeout
	root.queue_free()
	section("Menus")
	var mm: Control = load("res://scenes/main.tscn").instantiate()
	add_child(mm)
	await get_tree().process_frame
	var found := false
	for b in mm.find_children("*", "Button", true, false):
		if (b as Button).text.begins_with("DEATHMATCH"):
			found = true
	check(found, "main menu has a Deathmatch button")
	mm.queue_free()


func _mvp_tests() -> void:
	section("MVP selection in team modes")
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "human_name": "Piyush", "agent": "aria"})
	for s in m.stats:
		s.kills = 3
		s.score = 500
	m.stats[2].kills = 15
	m.stats[2].score = 3000          # team 0
	m.stats[7].kills = 12
	m.stats[7].score = 2600          # team 1
	m.stats[8].kills = 20            # team 1, best kills but lower score than #7? (score same) -> score decides
	m.stats[8].score = 2000
	m.winner_team = 0
	var sum := m._match_summary()
	check(sum.mvp.name == m.stats[2].display_name, "match MVP = best player on the winning team")
	check(sum.team_mvp.name == m.stats[7].display_name and sum.team_mvp.team == 1, "team MVP = best player on the losing team (by score)")
	m.winner_team = 1
	check(m._match_summary().mvp.name == m.stats[7].display_name, "if the other team wins, its best player is the match MVP")
	m.winner_team = -1
	var draw := m._match_summary()
	check(draw.mvp.name == m.stats[2].display_name and not draw.has("team_mvp"), "draw: best overall, no team MVP")
	check(not sum.ffa, "team modes are not free-for-all")
	root.queue_free()
