extends Node
## Milestone 2 tests: rules, economy, buying, and a full bots-only match simulation.
## Run:  godot --headless --fixed-fps 60 --path . res://tests/match_tests.tscn

var _passed := 0
var _failed := 0
var _section := ""


func _ready() -> void:
	await get_tree().process_frame
	_rules_tests()
	_economy_tests()
	_buy_tests()
	await _simulation()
	await _simulation_monsoon()
	await _simulation_blitz()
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


func _rules_tests() -> void:
	var std := GameData.mode("standard")
	var swift := GameData.mode("swiftplay")
	var A := MatchRules.Side.ATTACK
	var D := MatchRules.Side.DEFEND
	section("Sides & halves")
	check(MatchRules.side_for(std, 0, 1, A) == A and MatchRules.side_for(std, 1, 1, A) == D, "round 1: team0 attacks")
	check(MatchRules.side_for(std, 0, 12, A) == A, "round 12: still first half")
	check(MatchRules.side_for(std, 0, 13, A) == D, "round 13: sides swapped")
	check(MatchRules.side_for(std, 0, 25, A) == A and MatchRules.side_for(std, 0, 26, A) == D, "overtime alternates sides")
	check(MatchRules.is_half_start(std, 1) and MatchRules.is_half_start(std, 13) and not MatchRules.is_half_start(std, 2), "pistol rounds 1 and 13")
	check(MatchRules.side_for(swift, 0, 5, A) == D, "swiftplay swaps after 4")

	section("Round outcomes")
	check(MatchRules.evaluate_round({"attackers_alive": 0, "defenders_alive": 3, "time_left": 50}).winner_side == D, "attackers eliminated -> defenders win")
	check(MatchRules.evaluate_round({"attackers_alive": 2, "defenders_alive": 0, "time_left": 50}).winner_side == A, "defenders eliminated -> attackers win")
	check(MatchRules.evaluate_round({"attackers_alive": 2, "defenders_alive": 2, "time_left": 0}).winner_side == D, "timeout without plant -> defenders")
	check(MatchRules.evaluate_round({"attackers_alive": 0, "defenders_alive": 2, "planted": true, "spike_time_left": 10}).is_empty(), "attackers dead after plant: round continues")
	check(MatchRules.evaluate_round({"attackers_alive": 0, "defenders_alive": 2, "planted": true, "spike_time_left": 0}).reason == "detonation", "detonation -> attackers")
	check(MatchRules.evaluate_round({"attackers_alive": 3, "defenders_alive": 1, "planted": true, "spike_time_left": 5, "defused": true}).reason == "defuse", "defuse -> defenders")
	check(MatchRules.evaluate_round({"attackers_alive": 1, "defenders_alive": 0, "planted": true, "spike_time_left": 20}).winner_side == A, "defenders dead after plant -> attackers")

	section("Match end")
	check(MatchRules.match_winner(std, [13, 7], 20) == 0, "13 rounds wins regulation")
	check(MatchRules.match_winner(std, [12, 12], 24) == -1, "12-12 goes to overtime")
	check(MatchRules.match_winner(std, [13, 12], 25) == -1, "OT needs a 2-round lead")
	check(MatchRules.match_winner(std, [14, 12], 26) == 0, "OT: win by two")
	check(MatchRules.match_winner(swift, [5, 2], 7) == 0, "swiftplay: 5 wins")
	check(MatchRules.match_winner(swift, [4, 4], 8) == -1, "swiftplay 4-4: sudden death")
	check(MatchRules.match_winner(swift, [4, 5], 9) == 1, "swiftplay sudden death decides")


func _economy_tests() -> void:
	var std := GameData.mode("standard")
	section("Economy")
	check(MatchRules.round_income(std, true, 0, 0, false) == 3000, "win = 3000")
	check(MatchRules.round_income(std, false, 1, 0, false) == 1900, "1st loss = 1900")
	check(MatchRules.round_income(std, false, 2, 0, false) == 2400, "2nd loss = 2400")
	check(MatchRules.round_income(std, false, 5, 0, false) == 2900, "loss bonus caps at 2900")
	check(MatchRules.round_income(std, true, 0, 3, false) == 3600, "kills add 200 each")
	check(MatchRules.round_income(std, false, 1, 0, true) == 2200, "plant bonus 300 even on a loss")
	check(MatchRules.cap_credits(std, 12000) == 9000, "credits capped at 9000")


func _buy_tests() -> void:
	section("Buying & selling")
	var s := CombatantStats.new()
	s.credits = 800
	check(not BuyLogic.buy(s, "weapon", "raptor"), "cannot afford a Raptor with 800")
	check(BuyLogic.buy(s, "weapon", "hush") and s.credits == 300 and s.sidearm == "hush", "buy Hush: 800 -> 300")
	check(BuyLogic.sell(s, "weapon", "sidearm") and s.credits == 800 and s.sidearm == "sidekick", "sell back: full refund, Sidekick restored")
	check(BuyLogic.buy(s, "armor", "light") and s.armor == 25 and s.credits == 400, "light shield 400")
	s.credits = 4000
	check(BuyLogic.buy(s, "weapon", "wasp") and s.primary == "wasp", "buy Wasp")
	check(BuyLogic.buy(s, "weapon", "raptor") and s.primary == "raptor" and s.credits == 4000 - 2900, "upgrading refunds the Wasp bought this round")
	s.buy_refunds.clear()
	check(not BuyLogic.sell(s, "weapon", "primary"), "cannot sell items from previous rounds")
	# Swapping guns in the buy phase: 5000 -> Raptor 2100 -> Longbow 300 -> Raptor 2100.
	var w := CombatantStats.new()
	w.credits = 5000
	check(BuyLogic.buy(w, "weapon", "raptor") and w.credits == 2100, "5000: buy Raptor -> 2100")
	check(BuyLogic.can_afford(w, "weapon", "longbow"), "Longbow (4700) is NOT greyed out with 2100 left: the Raptor's 2900 comes back")
	check(BuyLogic.buy(w, "weapon", "longbow") and w.primary == "longbow" and w.credits == 300, "tap Longbow: swaps, 300 left")
	check(BuyLogic.buy(w, "weapon", "raptor") and w.primary == "raptor" and w.credits == 2100, "tap Raptor again: back to Raptor, 2100")
	check(BuyLogic.sell(w, "weapon", "primary") and w.credits == 5000 and w.primary == "",
		"selling it gives back everything and the starting gun (%s, %d)" % [w.primary, w.credits])
	var x := CombatantStats.new()
	x.credits = 3000
	BuyLogic.buy(x, "weapon", "raptor")
	check(not BuyLogic.can_afford(x, "weapon", "longbow") and not BuyLogic.buy(x, "weapon", "longbow"), "a swap you still can't afford is refused")
	check(x.primary == "raptor" and x.credits == 100 and BuyLogic.refund_available(x, "primary") == 2900, "and changes nothing (Raptor kept, still refundable)")
	var y := CombatantStats.new()
	y.credits = 1100
	check(BuyLogic.buy(y, "armor", "light") and y.credits == 700 and BuyLogic.can_afford(y, "armor", "heavy"),
		"shields count the refund too: 700 left, Heavy (1000) still buyable")
	check(BuyLogic.buy(y, "armor", "heavy") and y.armor == 50 and y.credits == 100, "light -> heavy swap leaves 100")
	var b := CombatantStats.new()
	b.credits = 4500
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	BuyLogic.bot_buy(b, 4200, false, rng)
	check(b.primary in ["raptor", "kestrel", "longbow", "falcon", "rhino"] and b.armor > 0, "bot full-buys with rich team (%s, armor %d)" % [b.primary, b.armor])
	var e := CombatantStats.new()
	e.credits = 1600
	BuyLogic.bot_buy(e, 1500, false, rng)
	check(e.primary == "" and e.credits >= 800, "bot saves on an eco round")


func _simulation() -> void:
	section("Full bots-only Swiftplay match")
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": false,
		"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
	check(m.stats.size() == 10, "10 combatants (5v5)")
	check(m.alive_count(0) == 5 and m.alive_count(1) == 5, "everyone alive at start")
	var carrier_count := 0
	for s in m.stats:
		if s.has_spike:
			carrier_count += 1
	check(carrier_count == 1, "exactly one Spike carrier")
	# Footsteps by surface (Foundry floors: courtyard wood, sites tiles; cover tops wood or stone).
	var mid_of := func(k: String) -> Vector3:
		var r: Array = FoundryMap.AREAS[k]
		return Vector3((r[0] + r[1]) * 0.5, 0.0, (r[2] + r[3]) * 0.5)
	check(Footsteps.on_foundry, "the match knows it is on Foundry (for footstep surfaces)")
	check(Footsteps.sound_for(mid_of.call("courtyard")) == "step_wood", "the courtyard's wooden floor sounds like wood")
	check(Footsteps.sound_for(mid_of.call("site_a")) == "step_tile", "site A's tiles sound like tiles")
	check(Footsteps.sound_for(mid_of.call("site_a") + Vector3(0, 1.0, 0)) == "step_stone", "on top of A's stone cover: stone")
	var steps_before := 0
	for k in ["step_stone", "step_tile", "step_wood"]:
		steps_before += int(Sfx.counts.get(k, 0))

	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var counts := {"plants": 0, "defuses": 0}   # dictionary: lambdas capture it by reference
	m.announce.connect(func(t, _c):
		if t.begins_with("CORE PLANTED"):
			counts.plants += 1
		elif t.begins_with("CORE DEFUSED"):
			counts.defuses += 1)
	var frames := 0
	var max_frames := 60 * 60 * 25   # 25 simulated minutes
	var round_frames := 0
	var longest_round := 0
	var last_round := m.round_no
	var credit_violation := false
	while ended.is_empty() and frames < max_frames:
		await get_tree().physics_frame
		frames += 1
		round_frames += 1
		if m.round_no != last_round:
			longest_round = maxi(longest_round, round_frames)
			round_frames = 0
			last_round = m.round_no
		for s in m.stats:
			if s.credits < 0 or s.credits > 9000:
				credit_violation = true
	var steps_heard := -steps_before
	for k in ["step_stone", "step_tile", "step_wood"]:
		steps_heard += int(Sfx.counts.get(k, 0))
	check(steps_heard > 20, "bots' running footsteps are heard, by surface (%d steps)" % steps_heard)
	check(not ended.is_empty(), "match finished (%d simulated seconds)" % (frames / 60))
	if ended.is_empty():
		root.queue_free()
		return
	var info: Dictionary = ended[0]
	var sc: Array = info.score
	print("    final score %d-%d in %d rounds; plants %d, defuses %d" % [sc[0], sc[1], info.rounds, counts.plants, counts.defuses])
	var reasons := {}
	for r in m.round_history:
		reasons[r.reason] = reasons.get(r.reason, 0) + 1
	print("    round endings: %s" % str(reasons))
	check(info.winner_team in [0, 1], "there is a winner")
	check(maxi(sc[0], sc[1]) == 5, "winner reached 5 rounds")
	check(info.rounds >= 5 and info.rounds <= 9, "between 5 and 9 rounds played")
	check(sc[0] + sc[1] == info.rounds, "score adds up to rounds played")
	check(m.round_history.size() == info.rounds, "every round recorded")
	check(longest_round < 60 * (2 + 100 + 45 + 5), "no round got stuck (longest %.0f s)" % (longest_round / 60.0))
	check(not credit_violation, "credits always within 0..9000")
	var total_kills := 0
	var total_deaths := 0
	for s in m.stats:
		total_kills += s.kills
		total_deaths += s.deaths
	check(total_kills > info.rounds * 2, "bots fight (%d kills)" % total_kills)
	check(total_deaths >= total_kills, "deaths >= kills (spike deaths count as deaths only)")
	# A one-sided sweep can end every round before anyone plants, so only a close match must show plants.
	check(counts.plants >= 2 or mini(sc[0], sc[1]) <= 1, "attackers plant regularly (%d plants)" % counts.plants)
	check(reasons.get("time", 0) <= info.rounds / 2, "most rounds are decided by fights/objective, not the timer (%d timeouts)" % reasons.get("time", 0))
	root.queue_free()
	await get_tree().process_frame



func _simulation_blitz() -> void:
	section("Blitz: no shop, same random gun for everyone, full abilities, first to 4")
	var mode := GameData.mode("blitz")
	check(int(mode.get("rounds_to_win", 0)) == 4 and int(mode.get("swap_after", 0)) == 3 and bool(mode.get("fixed_loadout", false)),
		"Blitz is in modes.json (first to 4, swap after 3, fixed loadout)")
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "blitz", "side": "attack", "difficulty": "normal", "human": false, "map": "foundry",
		"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
	check(m.is_blitz(), "the manager knows it is Blitz")
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var rounds := {"same_gun": 0, "no_credits": 0, "full_kit": 0, "n": 0}
	var guns := {}
	m.round_started.connect(func(_r):
		rounds.n += 1
		var g := str(m.stats[0].primary)
		guns[g] = true
		var same := true
		var broke := true
		var full := true
		for s in m.stats:
			same = same and str(s.primary) == g and s.armor == 25
			broke = broke and s.credits == 0
			for slot in ["C", "Q", "E"]:
				full = full and int(s.kit.charges[slot]) == s.kit.max_charges(slot)
		if same and g in MatchManager.BLITZ_GUNS:
			rounds.same_gun += 1
		if broke:
			rounds.no_credits += 1
		if full:
			rounds.full_kit += 1)
	var frames := 0
	var bought := false
	while ended.is_empty() and frames < 60 * 60 * 20:
		await get_tree().physics_frame
		frames += 1
		if m.phase == MatchManager.Phase.BUY and not bought:
			bought = true
			check(not m.can_shop(), "nobody can buy during a Blitz buy phase")
	check(not ended.is_empty(), "the Blitz match finishes (%d simulated seconds)" % (frames / 60))
	if not ended.is_empty():
		var info: Dictionary = ended[0]
		print("    Blitz: %d-%d in %d rounds, guns used: %s" % [info.score[0], info.score[1], info.rounds, ", ".join(guns.keys())])
		check(maxi(info.score[0], info.score[1]) == 4 and int(info.rounds) <= 7, "first to 4, at most 7 rounds")
	check(rounds.n > 0 and rounds.same_gun == rounds.n, "every round everyone gets the same gun and light shields (%d/%d)" % [rounds.same_gun, rounds.n])
	check(rounds.no_credits == rounds.n, "nobody has credits in Blitz")
	check(rounds.full_kit == rounds.n, "every ability charge is full at round start")
	root.queue_free()
	await get_tree().process_frame


func _simulation_monsoon() -> void:
	section("Full bots-only Swiftplay match on Monsoon")
	var root := Node3D.new()
	add_child(root)
	var m := MatchManager.new()
	root.add_child(m)
	m.setup({"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": false, "map": "monsoon",
		"overrides": {"buy_time": 2.0, "round_end_time": 1.0, "match_end_time": 1.0}})
	check(m.map_id == "monsoon" and m.stats.size() == 10, "10 bots on Monsoon")
	var ended := []
	m.match_ended.connect(func(info): ended.append(info))
	var counts := {"plants": 0, "kills": 0}
	m.announce.connect(func(t, _c):
		if t.begins_with("CORE PLANTED"):
			counts.plants += 1)
	var frames := 0
	var round_frames := 0
	var longest_round := 0
	var last_round := m.round_no
	var sites := {}
	while ended.is_empty() and frames < 60 * 60 * 25:
		await get_tree().physics_frame
		frames += 1
		round_frames += 1
		if m.round_no != last_round:
			longest_round = maxi(longest_round, round_frames)
			round_frames = 0
			last_round = m.round_no
		if frames % 30 == 0:
			for b in m.bodies.values():
				var a := FoundryMap.area_at((b as Node3D).global_position)
				if a in ["site_a", "site_b"]:
					sites[a] = true
	check(not ended.is_empty(), "the match finishes (%d simulated seconds)" % (frames / 60))
	if not ended.is_empty():
		var info: Dictionary = ended[0]
		print("    Monsoon: %d-%d in %d rounds, %d plants" % [info.score[0], info.score[1], info.rounds, counts.plants])
		var kills := 0
		for s in m.stats:
			kills += s.kills
		check(kills > int(info.rounds) * 2, "bots find each other and fight (%d kills)" % kills)
		check(counts.plants >= 1 or mini(info.score[0], info.score[1]) <= 1, "attackers get the Core planted (%d plants)" % counts.plants)
	check(sites.size() == 2, "bots go onto both sites")
	check(longest_round < 60 * (2 + 100 + 45 + 5), "no round got stuck (longest %.0f s)" % (longest_round / 60.0))
	root.queue_free()
	await get_tree().process_frame
	FoundryMap.use("foundry")