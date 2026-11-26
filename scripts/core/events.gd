extends Node
## Global gameplay event bus. Autoloaded as `Events`.

signal kill(info: Dictionary)            # attacker, victim, weapon, headshot, penetrated
signal player_hit_confirmed(info: Dictionary)
signal player_damaged(info: Dictionary)
signal player_died(info: Dictionary)
signal player_respawned
signal toast(text: String)
