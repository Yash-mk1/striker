class_name BotAbilities
extends RefCounted
## Simple, readable rules for when bots use their agent's abilities.
## Called twice a second per bot during combat (authority only).


static func think(bot: BotCombatant, m: MatchManager) -> void:
	var kit := bot.kit
	if kit == null or not bot.health.alive or bot.interacting:
		return
	var side := m.side_of_team(bot.team)
	var ai: TeamAI = m.ai[bot.team]
	var fighting: bool = bot.target != null and is_instance_valid(bot.target) and bot.target.health.alive
	var tdist: float = bot.global_position.distance_to(bot.target.global_position) if fighting else INF
	match kit.agent_id():
		"jett": _jett(bot, m, kit, side, ai, fighting, tdist)
		"brimstone": _brimstone(bot, m, kit, side, ai, fighting, tdist)
		"sova": _sova(bot, m, kit, side, ai, fighting, tdist)
		"sage": _sage(bot, m, kit, side, ai, fighting, tdist)


static func _aim_at(bot: BotCombatant, point: Vector3, lob := true) -> Dictionary:
	var eye := bot.eye_position()
	var to := point - eye
	var dir := to.normalized()
	if lob:
		# Aim a little higher for thrown abilities, more for longer throws.
		dir = (dir + Vector3(0, clampf(to.length() / 60.0, 0.05, 0.45), 0)).normalized()
	return {"origin": eye, "dir": dir}


static func _use(bot: BotCombatant, m: MatchManager, slot: String, aim: Dictionary, tag := "") -> bool:
	if tag != "" and bot.used_this_round.get(tag, false):
		return false
	if not bot.kit.can_use(slot):
		return false
	var ok := m.world.activate(bot, slot, aim)
	if ok and tag != "":
		bot.used_this_round[tag] = true
	return ok


static func _site_point(m: MatchManager, ai: TeamAI) -> Vector3:
	return m.map.wp(FoundryMap.SITE_WAYPOINT[ai.target_site])


static func _jett(bot, m, kit, side, ai, fighting, tdist) -> void:
	if fighting and bot.health.health < 45 and kit.can_use("E"):
		bot._last_move = (bot.global_position - bot.target.global_position).normalized()
		_use(bot, m, "E", _aim_at(bot, bot.target.global_position, false))
		return
	if fighting and tdist < 22.0 and kit.can_use("X") and bot.weapons[2] == null:
		_use(bot, m, "X", {"origin": bot.eye_position(), "dir": bot.facing()})
		return
	if side == MatchRules.Side.ATTACK and ai._executing and kit.can_use("C"):
		_use(bot, m, "C", _aim_at(bot, _site_point(m, ai)), "jett_smoke")


static func _brimstone(bot, m, kit, side, ai, fighting, tdist) -> void:
	var spike: Spike = m.spike
	if kit.can_use("X") and spike.state == Spike.State.PLANTED:
		var defusing: bool = m.defuser_id >= 0
		if (side == MatchRules.Side.ATTACK and defusing) or (side == MatchRules.Side.DEFEND and m.alive_count(1 - bot.team) > 0 and randf() < 0.15):
			_use(bot, m, "X", {"targets": [spike.global_position]}, "brim_ult")
			return
	if side == MatchRules.Side.ATTACK and ai._executing:
		if kit.can_use("E") and not bot.used_this_round.get("brim_smokes", false):
			var targets := []
			for h in FoundryMap.DEFENSE_HOLDS[ai.target_site]:
				targets.append(m.map.wp(h[0]))
			_use(bot, m, "E", {"targets": targets}, "brim_smokes")
			return
		if kit.can_use("C"):
			_use(bot, m, "C", _aim_at(bot, bot.global_position + bot.facing() * 3.0), "brim_stim")
			return
	if fighting and tdist > 8.0 and tdist < 30.0 and kit.can_use("Q"):
		_use(bot, m, "Q", _aim_at(bot, bot.target.global_position), "brim_molly")


static func _sova(bot, m, kit, side, ai, fighting, tdist) -> void:
	if kit.can_use("X"):
		for e in m.enemies_of(bot.team):
			if e.health.alive and m.is_spotted(e.stats) and bot.global_position.distance_to(e.global_position) < 65.0:
				bot._face_point(e.global_position, 1.0)
				_use(bot, m, "X", {"origin": bot.eye_position(),
					"dir": ((e.global_position + Vector3(0, 1.0, 0)) - bot.eye_position()).normalized()}, "sova_ult")
				return
	if kit.can_use("E"):
		if side == MatchRules.Side.ATTACK and ai._executing:
			_use(bot, m, "E", _aim_at(bot, _site_point(m, ai)), "sova_recon")
			return
		if side == MatchRules.Side.DEFEND and m.elapsed > 10.0:
			var main: Vector3 = m.map.wp("a_main_mid" if randf() < 0.5 else "b_main_mid")
			_use(bot, m, "E", _aim_at(bot, main), "sova_recon")
			return
	if not fighting and bot._threat_t > 0.0 and bot._last_threat_pos != Vector3.INF and kit.can_use("Q"):
		if bot.global_position.distance_to(bot._last_threat_pos) < 28.0:
			_use(bot, m, "Q", _aim_at(bot, bot._last_threat_pos))


static func _sage(bot, m, kit, side, ai, fighting, tdist) -> void:
	# Resurrect a nearby fallen teammate when it is safe.
	if kit.can_use("X") and not fighting:
		for d in m.dead_allies_of(bot):
			if bot.global_position.distance_to(d.global_position) < 12.0:
				bot._face_point(d.global_position, 1.0)
				_use(bot, m, "X", {"origin": bot.eye_position(),
					"dir": ((d.global_position + Vector3(0, 0.3, 0)) - bot.eye_position()).normalized()})
				return
	# Heal the most hurt teammate in range, or yourself.
	if kit.can_use("E") and not fighting:
		var best: Node3D = null
		for a in m.team_bodies(bot.team):
			if a == bot or not a.health.alive or a.health.health >= 60:
				continue
			if bot.global_position.distance_to(a.global_position) < 14.0 and (best == null or a.health.health < best.health.health):
				best = a
		if best:
			bot._face_point(best.global_position, 1.0)
			_use(bot, m, "E", {"origin": bot.eye_position(),
				"dir": ((best.global_position + Vector3(0, 1.2, 0)) - bot.eye_position()).normalized()})
			return
		if bot.health.health < 55:
			_use(bot, m, "E", {"origin": bot.eye_position(), "dir": Vector3.DOWN})
			return
	if fighting and tdist > 7.0 and tdist < 26.0 and kit.can_use("Q"):
		_use(bot, m, "Q", _aim_at(bot, bot.target.global_position))
		return
	if side == MatchRules.Side.DEFEND and fighting and tdist > 10.0 and kit.can_use("C"):
		_use(bot, m, "C", {"origin": bot.eye_position(), "dir": (bot.target.global_position - bot.global_position).normalized()}, "sage_wall")
