class_name Efk
extends RefCounted
## Effekseer effects (addons/effekseer), on trial for Blaze's Firewall: Settings > Graphics > NEW FIREWALL.
## Everything goes through ClassDB, so the game still runs (with its own particles) where the plugin is missing.

const FIREWALL := "res://assets/effects/firewall/firewall.efkefc"
const FIREWALL_END := "res://assets/effects/firewall/firewall_end.efkefc"
const FIREWALL_PIECE := 3.0           # metres of wall one effect covers (tools/effects/make_firewall.py)


static func available() -> bool:
	return ClassDB.class_exists("EffekseerEmitter3D") and ResourceLoader.exists(FIREWALL)


static func on() -> bool:
	return Settings.new_firewall and available()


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
