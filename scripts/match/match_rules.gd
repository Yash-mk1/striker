class_name MatchRules
extends RefCounted
## Pure match logic: sides per round, economy, round outcomes, match end.
## No scene dependencies, so it runs identically on a dedicated server and in tests.

enum Side { ATTACK, DEFEND }

const WIN_ELIMINATION := "elimination"
const WIN_TIME := "time"
const WIN_DETONATION := "detonation"
const WIN_DEFUSE := "defuse"


## Side played by `team` (0 or 1) in 1-based round `round_no`.
## team0_start: the side team 0 starts on.
static func side_for(mode: Dictionary, team: int, round_no: int, team0_start: int) -> int:
	var swap := int(mode.get("swap_after", 12))
	var team0 := team0_start
	if round_no > swap * 2:
		# Overtime: sides alternate every round, starting with team 0 on its original side.
		if (round_no - swap * 2) % 2 == 0:
			team0 = 1 - team0_start
	elif round_no > swap:
		team0 = 1 - team0_start
	return team0 if team == 0 else 1 - team0


## True when the round is a pistol round (credits reset to the starting amount).
static func is_half_start(mode: Dictionary, round_no: int) -> bool:
	var swap := int(mode.get("swap_after", 12))
	return round_no == 1 or round_no == swap + 1


## The last round played before the teams change sides.
static func is_last_before_switch(mode: Dictionary, round_no: int) -> bool:
	return round_no == int(mode.get("swap_after", 12))


## The first round on the new sides: money, guns, shields, abilities and ultimates all start over.
static func is_switch_round(mode: Dictionary, round_no: int) -> bool:
	return round_no == int(mode.get("swap_after", 12)) + 1


static func is_overtime(mode: Dictionary, round_no: int) -> bool:
	return round_no > int(mode.get("swap_after", 12)) * 2


## Credits a player earns at the end of a round.
## won: their team won. loss_streak: consecutive losses INCLUDING this one (1-based).
## kills: kills this round. planted: their team planted the Core this round.
static func round_income(mode: Dictionary, won: bool, loss_streak: int, kills: int, planted_by_team: bool) -> int:
	var eco: Dictionary = mode.get("economy", {})
	var income := 0
	if won:
		income += int(eco.get("win", 3000))
	else:
		var losses: Array = eco.get("loss", [1900, 2400, 2900])
		var idx := clampi(loss_streak - 1, 0, losses.size() - 1)
		income += int(losses[idx])
	income += kills * int(eco.get("kill", 200))
	if planted_by_team:
		income += int(eco.get("plant", 300))
	return income


static func cap_credits(mode: Dictionary, credits: int) -> int:
	return clampi(credits, 0, int(mode.get("economy", {}).get("cap", 9000)))


## Decides whether the round is over. Returns {} while it continues, otherwise
## {"winner_side": Side, "reason": String}.
## state: attackers_alive, defenders_alive, time_left, planted (bool),
##        spike_time_left, defused (bool)
static func evaluate_round(state: Dictionary) -> Dictionary:
	var planted: bool = state.get("planted", false)
	if state.get("defused", false):
		return {"winner_side": Side.DEFEND, "reason": WIN_DEFUSE}
	if planted:
		if float(state.get("spike_time_left", 1.0)) <= 0.0:
			return {"winner_side": Side.ATTACK, "reason": WIN_DETONATION}
		if int(state.get("defenders_alive", 1)) <= 0:
			return {"winner_side": Side.ATTACK, "reason": WIN_ELIMINATION}
		# Attackers all dead after plant: defenders must still defuse.
		return {}
	if int(state.get("attackers_alive", 1)) <= 0:
		return {"winner_side": Side.DEFEND, "reason": WIN_ELIMINATION}
	if int(state.get("defenders_alive", 1)) <= 0:
		return {"winner_side": Side.ATTACK, "reason": WIN_ELIMINATION}
	if float(state.get("time_left", 1.0)) <= 0.0:
		return {"winner_side": Side.DEFEND, "reason": WIN_TIME}
	return {}


## Returns the winning team (0/1), -2 for a draw, or -1 if the match continues.
static func match_winner(mode: Dictionary, score: Array, rounds_played: int) -> int:
	var to_win := int(mode.get("rounds_to_win", 13))
	var swap := int(mode.get("swap_after", 12))
	var a := int(score[0])
	var b := int(score[1])
	var regulation := swap * 2
	if rounds_played < regulation:
		if a >= to_win:
			return 0
		if b >= to_win:
			return 1
		return -1
	# At or past the end of regulation.
	if a != b and rounds_played == regulation and maxi(a, b) >= to_win:
		return 0 if a > b else 1
	match str(mode.get("overtime", "win_by_two")):
		"sudden_death":
			if a != b:
				return 0 if a > b else 1
		_:
			if absi(a - b) >= 2:
				return 0 if a > b else 1
	if rounds_played >= int(mode.get("max_rounds", 40)):
		return -2
	return -1
