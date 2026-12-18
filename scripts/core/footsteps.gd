class_name Footsteps
extends RefCounted
## Footstep sounds by surface: stone, tile or wood, worked out from where the feet are on Foundry
## (each area has its floor; cover tops are wood or stone). Off Foundry (Training) the plain step is used.
## Your own steps play flat; everyone else's play where they are, so you can hear where enemies run.

const STRIDE := 2.3          # metres of running per step sound
const HEAR_RANGE := 38.0     # m: other people's running is heard this far away
const SELF_DB := -9.0
const OTHER_DB := -2.0

static var on_foundry := false     # set by FoundryMap while it is the map in play


## "stone", "tile" or "wood" for feet at `pos`; "" when not on Foundry.
static func surface_at(pos: Vector3) -> String:
	if not on_foundry:
		return ""
	if pos.y > 0.35:
		# On top of cover: crates and planks are wood, the rest stone.
		var tex := FoundryDressing.cover_texture([pos.x, pos.z, 0.0, 1.0])
		return "wood" if tex.contains("wood") else "stone"
	var area := FoundryDressing.area_of(pos.x, pos.z)
	var floor_tex: String = FoundryDressing.FLOOR.get(area, "")
	if floor_tex.contains("wood"):
		return "wood"
	if floor_tex.contains("tiles"):
		return "tile"
	return "stone"


static func sound_for(pos: Vector3) -> String:
	var s := surface_at(pos)
	return "step" if s == "" else "step_" + s


## Your own footstep.
static func play_self(pos: Vector3) -> void:
	Sfx.play(sound_for(pos), SELF_DB)


## Someone else's footstep, heard from where they are (skipped when too far away to matter).
static func play_other(pos: Vector3, listener: Vector3) -> void:
	if pos.distance_to(listener) > HEAR_RANGE:
		return
	Sfx.play_at(sound_for(pos), pos, OTHER_DB)
