class_name Efk
extends RefCounted
## Effekseer effects (addons/effekseer): Settings > Graphics > New ability effects.
## Everything goes through ClassDB, so the game still runs (with its own particles) where the plugin is missing.

const FIREWALL := "res://assets/effects/firewall/firewall.efkefc"
const FIREWALL_END := "res://assets/effects/firewall/firewall_end.efkefc"
const FIREWALL_PIECE := 3.0           # metres of wall one effect covers (tools/effects/make_firewall.py)
const GROUND_FIRE := "res://assets/effects/abilities/ground_fire.efkefc"
const BLAST := "res://assets/effects/abilities/blast.efkefc"
const BLIGHT := "res://assets/effects/abilities/blight.efkefc"
const HOLYFIRE := "res://assets/effects/abilities/holyfire.efkefc"
const ALL := [FIREWALL, FIREWALL_END, GROUND_FIRE, BLAST, BLIGHT, HOLYFIRE]
const FIRE_RADIUS := 4.0              # what the ground effects were drawn for (tools/effects/make_abilities.py)
const BLAST_RADIUS := 4.0
const BLIGHT_RADIUS := 6.0
const BURN_OUT := 0.45                # seconds before the end that new flames stop, so the last ones die by themselves


static func available() -> bool:
	return ClassDB.class_exists("EffekseerEmitter3D") and ResourceLoader.exists(FIREWALL)


static func on() -> bool:
	return Settings.new_fx and available()


static var _kept := {}                 # loaded once, so a cast never waits for the files

## An emitter under `parent`, not playing yet. Call play() on it, stop_root() to let it burn out.
static func emitter(parent: Node3D, path: String, pos: Vector3) -> Node3D:
	var e := ClassDB.instantiate("EffekseerEmitter3D") as Node3D
	if not _kept.has(path):
		_kept[path] = load(path)
	e.set("effect", _kept[path])
	e.set("autoplay", false)
	e.position = pos
	parent.add_child(e)
	return e


## Plays an effect at once. `life` > 0: it stops making new flames just before that many seconds are over.
static func play(parent: Node3D, path: String, size: Vector3, life := 0.0) -> Node3D:
	var e := emitter(parent, path, Vector3.ZERO)
	e.scale = size
	e.call("play")
	if life > BURN_OUT:
		var tw := e.create_tween()
		tw.tween_interval(life - BURN_OUT)
		tw.tween_callback(e.call.bind("stop_root"))
	return e
