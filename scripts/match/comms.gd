class_name Comms
extends RefCounted
## Team comms: the ping / quick-chat wheel (Valorant's comms wheel, for a phone).
## Hold the COMMS button (desktop: hold T) and slide toward a choice, or just tap it for a smart ping
## where you aim. Pings float in the world and on the minimap for your team; every comm also shows
## as a line in the team chat feed, with a sound.

## The eight choices round the wheel, clockwise from the top. "at": where the ping goes
## ("aim" = what your crosshair points at, "self" = where you stand, "" = chat only).
const WHEEL := [
	{"id": "enemy", "text": "ENEMY SPOTTED", "at": "aim", "color": Color(1.0, 0.32, 0.3)},
	{"id": "going", "text": "GOING HERE", "at": "aim", "color": Color(0.35, 0.85, 1.0)},
	{"id": "watch", "text": "WATCH HERE", "at": "aim", "color": Color(1.0, 0.85, 0.3)},
	{"id": "help", "text": "NEED BACKUP", "at": "self", "color": Color(1.0, 0.6, 0.25)},
	{"id": "rotate", "text": "ROTATE", "at": "", "color": Color(0.8, 0.8, 1.0)},
	{"id": "push", "text": "LET'S GO", "at": "", "color": Color(0.55, 1.0, 0.6)},
	{"id": "ok", "text": "GOT IT", "at": "", "color": Color(0.85, 0.95, 1.0)},
	{"id": "nice", "text": "NICE ONE!", "at": "", "color": Color(1.0, 0.9, 0.55)},
]
## Tapping without choosing: ping what you aim at ("enemy" if it's an enemy, else "look").
const LOOK := {"id": "look", "text": "LOOK HERE", "at": "aim", "color": Color(0.95, 0.95, 0.95)}

const PING_LIFE := 5.0         # s a ping stays up
const CHAT_LIFE := 6.0         # s a chat line stays up
const CENTER := 0.35           # inside this fraction of the wheel radius = no choice (a tap)
const MAX_PINGS := 4           # per team, the oldest goes first
const RANGE := 120.0           # m: how far an aimed ping can reach


static func info(id: String) -> Dictionary:
	if id == LOOK.id:
		return LOOK
	for e in WHEEL:
		if e.id == id:
			return e
	return {}


static func color(id: String) -> Color:
	var i := info(id)
	return i.get("color", Color.WHITE)


static func text(id: String) -> String:
	return str(info(id).get("text", id.to_upper()))


static func is_ping(id: String) -> bool:
	return str(info(id).get("at", "")) != ""


## Which wheel choice a drag points at: `dir` is the finger/mouse offset in wheel radii
## (screen axes, y down). -1 = the centre (no choice: a tap).
static func pick(dir: Vector2) -> int:
	if dir.length() < CENTER:
		return -1
	# Clockwise from the top, each slice 45 degrees wide, centred on its direction.
	var ang := fposmod(atan2(dir.x, -dir.y), TAU)
	return int(floor((ang + PI / 8.0) / (TAU / 8.0))) % 8


## Screen direction (y down) of a wheel slice's centre.
static func slice_dir(i: int) -> Vector2:
	var ang := i * TAU / 8.0
	return Vector2(sin(ang), -cos(ang))
