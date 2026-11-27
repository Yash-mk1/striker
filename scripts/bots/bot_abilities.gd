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
		"phoenix": _phoenix(bot, m, kit, side, ai, fighting, tdist)
		"omen": _omen(bot, m, kit, side, ai, fighting, tdist)
		"breach": _breach(bot, m, kit, side, ai, fighting, tdist)
		"chamber": _chamber(bot, m, kit, side, ai, fighting, tdist)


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
	# After a failed try (no line of sight, bad spot...) wait a few seconds before
	# trying that ability again, instead of re-trying (and re-turning) every half second.
	var now := Time.get_ticks_msec() / 1000.0
	if float(bot.used_this_round.get("_fail_" + slot, -99.0)) > now:
		return false
	var ok := m.world.activate(bot, slot, aim)
	if ok and tag != "":
		bot.used_this_round[tag] = true
	if not ok:
		bot.used_this_round["_fail_" + slot] = now + 4.0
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



## Where an enemy probably is: a recent hit, or the nearest enemy the team has spotted
## that this bot can't see right now (so utility goes in before the peek). INF if none.
static func _threat(bot: BotCombatant, m: MatchManager = null, reach := 25.0) -> Vector3:
	if bot._threat_t > 0.0 and bot._last_threat_pos != Vector3.INF:
		return bot._last_threat_pos
	if m == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_d := reach
	for e in m.enemies_of(bot.team):
		if not e.health.alive or not m.is_spotted(e.stats):
			continue
		var d: float = bot.global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e.global_position
	return best


## True if teammates are standing roughly where a flash at `p` would blind them.
static func _flash_risky(bot: BotCombatant, m: MatchManager, p: Vector3) -> bool:
	for a in m.team_bodies(bot.team):
		if a == bot or not a.health.alive:
			continue
		var eye: Vector3 = a.eye_position()
		if eye.distance_to(p) < 20.0 and a.look_direction().dot((p - eye).normalized()) > 0.5:
			return true
	return false


static func _phoenix(bot, m, kit, side, ai, fighting, tdist) -> void:
	# Run It Back before taking a fight on attack.
	if kit.can_use("X") and bot.health.health > 70 and ((side == MatchRules.Side.ATTACK and ai._executing) or (fighting and tdist < 20.0)):
		_use(bot, m, "X", {}, "phx_ult")
		return
	if fighting and tdist > 6.0 and tdist < 24.0 and kit.can_use("E"):
		_use(bot, m, "E", _aim_at(bot, bot.target.global_position), "phx_molly")
		return
	if fighting and bot.health.health < 50 and kit.can_use("C"):
		# Wall off and heal in the fire.
		var away: Vector3 = bot.global_position - bot.target.global_position
		away.y = 0.0
		var side_dir := away.normalized().cross(Vector3.UP)
		_use(bot, m, "C", {"origin": bot.eye_position(), "dir": side_dir}, "phx_wall")
		return
	if side == MatchRules.Side.ATTACK and ai._executing and kit.can_use("C") and not fighting:
		_use(bot, m, "C", {"origin": bot.eye_position(), "dir": bot.facing()}, "phx_wall")
		return
	var th := _threat(bot, m, 20.0)
	if not fighting and th != Vector3.INF and kit.can_use("Q") and bot.global_position.distance_to(th) < 20.0:
		# Pick a side to curve, and throw the other way so it bends back toward them.
		var to: Vector3 = th - bot.eye_position()
		to.y = 0.0
		var curve := 1.0 if bot.rng.randf() < 0.5 else -1.0
		var dir := to.normalized().rotated(Vector3.UP, deg_to_rad(30.0) * curve)
		var pop: Vector3 = bot.eye_position() + dir * 7.0
		if not _flash_risky(bot, m, pop):
			bot._face_point(th, 1.0)
			if _use(bot, m, "Q", {"origin": bot.eye_position(), "dir": dir, "side": curve}, "phx_flash_%d" % kit.charges.Q):
				bot.look_away(0.9, dir)   # flashes blind the thrower too


static func _omen(bot, m, kit, side, ai, fighting, tdist) -> void:
	var spike: Spike = m.spike
	if kit.can_use("X") and not fighting and spike.state == Spike.State.PLANTED and side == MatchRules.Side.DEFEND \
			and bot.global_position.distance_to(spike.global_position) > 25.0 and m.elapsed > 20.0:
		var off := Vector3(randf_range(-5, 5), 0, randf_range(-5, 5))
		_use(bot, m, "X", {"targets": [spike.global_position + off]}, "omen_ult")
		return
	if fighting and bot.health.health < 40 and kit.can_use("C"):
		var away: Vector3 = bot.global_position - bot.target.global_position
		away.y = 0.0
		_use(bot, m, "C", {"origin": bot.eye_position(), "dir": (away.normalized() + Vector3(0, -0.05, 0)).normalized()},
			"omen_step_%d" % kit.charges.C)
		return
	if side == MatchRules.Side.ATTACK and ai._executing and kit.can_use("E"):
		var targets := []
		for h in FoundryMap.DEFENSE_HOLDS[ai.target_site]:
			targets.append(m.map.wp(h[0]))
		_use(bot, m, "E", {"targets": targets.slice(0, kit.charges.E)}, "omen_smokes")
		return
	var th := _threat(bot, m, 26.0)
	if not fighting and th != Vector3.INF and kit.can_use("Q") and bot.global_position.distance_to(th) < 26.0:
		bot._face_point(th, 1.0)
		_use(bot, m, "Q", _aim_at(bot, th + Vector3(0, 1.0, 0), false), "omen_paranoia")
		return
	# Step forward onto site during an execute.
	if side == MatchRules.Side.ATTACK and ai._executing and not fighting and kit.can_use("C"):
		var site := _site_point(m, ai)
		if bot.global_position.distance_to(site) > 8.0 and bot.global_position.distance_to(site) < 20.0:
			_use(bot, m, "C", _aim_at(bot, site, false), "omen_step_exec")


static func _breach(bot, m, kit, side, ai, fighting, tdist) -> void:
	if kit.can_use("X"):
		var fwd: Vector3 = bot.facing()
		var caught := 0
		for e in m.enemies_of(bot.team):
			if not e.health.alive:
				continue
			var rel: Vector3 = e.global_position - bot.global_position
			rel.y = 0.0
			if rel.length() < 28.0 and rad_to_deg(fwd.angle_to(rel.normalized())) < 20.0:
				caught += 1
		if caught >= 2 or (caught >= 1 and fighting and bot.health.health < 60):
			_use(bot, m, "X", {"origin": bot.eye_position(), "dir": fwd}, "breach_ult")
			return
	if side == MatchRules.Side.ATTACK and ai._executing:
		var site := _site_point(m, ai)
		if kit.can_use("E") and bot.global_position.distance_to(site) < 38.0:
			bot._face_point(site, 1.0)
			_use(bot, m, "E", _aim_at(bot, site, false), "breach_fault")
			return
		if kit.can_use("Q") and not _flash_risky(bot, m, site):
			_use(bot, m, "Q", _aim_at(bot, site, false), "breach_flash")
			return
	var th := _threat(bot, m, 20.0)
	if not fighting and th != Vector3.INF and bot.global_position.distance_to(th) < 20.0:
		if kit.can_use("Q") and not _flash_risky(bot, m, th):
			bot._face_point(th, 1.0)
			_use(bot, m, "Q", _aim_at(bot, th + Vector3(0, 1.2, 0), false), "breach_flash2")
			return
		if kit.can_use("C"):
			_use(bot, m, "C", _aim_at(bot, th + Vector3(0, 1.0, 0), false), "breach_aftershock")


static func _chamber(bot, m, kit, side, ai, fighting, tdist) -> void:
	# Tour De Force for long fights.
	if kit.can_use("X") and fighting and tdist > 15.0 and bot.weapons[2] == null:
		_use(bot, m, "X", {}, "chamber_ult")
		return
	# Headhunter instead of a weak sidearm on eco rounds.
	if kit.can_use("Q") and bot.weapons[0] == null and bot.weapons[2] == null and fighting:
		_use(bot, m, "Q", {})
		return
	var settled: bool = bot.horizontal_speed() < 0.6 and m.elapsed > 3.0
	if not fighting and settled and (side == MatchRules.Side.DEFEND or m.spike.state == Spike.State.PLANTED):
		if kit.can_use("C"):
			_use(bot, m, "C", {"origin": bot.eye_position(), "dir": bot.facing()}, "chamber_trap")
			return
		if kit.can_use("E") and m.world.anchor_of(bot) == null:
			_use(bot, m, "E", {}, "chamber_anchor")
			return
	# Escape back to the anchor when losing a fight.
	var anchor: Node3D = m.world.anchor_of(bot)
	if fighting and bot.health.health < 45 and kit.can_use("E") and anchor != null:
		var reach := float(kit.param("E", "range", 20.0))
		if anchor.global_position.distance_to(bot.global_position) < reach \
				and anchor.global_position.distance_to(bot.global_position) > 4.0:
			_use(bot, m, "E", {})
