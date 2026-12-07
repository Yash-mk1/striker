class_name MapMarker
extends RefCounted
## The pin you drop on the big map (tap the map to place it, tap the pin again to remove it).
## One pin at a time. It shows on the big map, on the minimap and as a beacon in the world,
## and clears itself when the next round starts.

const COLOR := Color(0.4, 1.0, 0.65)

static var active := false
static var pos := Vector3.ZERO
static var round_no := -1
static var by := ""   # teammate who dropped it ("" = you)


static func place(p: Vector3, round: int, who := "") -> void:
	by = who
	active = true
	pos = Vector3(p.x, 0.0, p.z)
	round_no = round


static func clear() -> void:
	active = false


## Where the pin is, as a name players can call out ("A Main").
static func place_name() -> String:
	return FoundryMap.place_name(pos) if active else ""
