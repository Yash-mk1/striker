class_name CombatantStats
extends RefCounted
## Persistent per-match record for one player or bot: team, money, loadout, score.
## The authoritative match state; bodies (Player / BotCombatant) read from it.

var id: int = 0
var display_name: String = ""
var team: int = 0
var is_bot: bool = true
var peer: int = 0               # network peer id for humans (1 = host), 0 for bots
var left_name := ""             # a friend who dropped out: their name, so they can rejoin this slot (a bot plays it meanwhile)
var agent_id: String = ""
var kit: AbilityKit = null
var death_primary := ""          # loadout at death, restored by a revive
var death_sidearm := "sidekick"
var death_armor := 0                # the shield bought this round, given back by a revive
var credits: int = 800

# Loadout that carries between rounds if the combatant survives.
var primary: String = ""         # weapon id or ""
var sidearm: String = "sidekick"
var armor: int = 0               # remaining armor points

# Round state
var alive: bool = true
var has_spike: bool = false
var round_kills: int = 0
var damage_to: Dictionary = {}   # victim id -> damage dealt this round (for assists)
var rebought := ""              # last buy was a spare of the gun already carried ("primary"/"sidearm")
var buy_refunds: Array = []      # [{kind, id, price}] purchases refundable during buy phase

# Match totals
var kills: int = 0
var deaths: int = 0
var assists: int = 0
var damage_total: int = 0
var first_bloods: int = 0
var plants: int = 0
var defuses: int = 0
var score: int = 0               # combat score (simple: damage + 150/kill + 50/assist + 100/objective)


func reset_round() -> void:
	alive = true
	has_spike = false
	round_kills = 0
	damage_to.clear()
	buy_refunds.clear()


func reset_loadout() -> void:
	primary = ""
	sidearm = "sidekick"
	armor = 0


func kda() -> String:
	return "%d / %d / %d" % [kills, deaths, assists]
