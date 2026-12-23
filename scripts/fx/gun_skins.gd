class_name GunSkins
extends RefCounted
## Selectable first-person gun finishes (Valorant-style skins). A finish repaints the gun's neutral
## paint into a two-tone scheme (shaders/viewmodel_gun.gdshader), turns its coloured trim into a
## glowing accent and can add an etched line pattern. The choice is saved per gun in
## user://settings.cfg [skins] and only changes how YOUR gun looks (first person + lobby showcase).
## A finish with a "rarity" comes out of a crate (Crates) for one gun at a time; without one it is free.
## Epic and legendary ones also have "fx" (SkinFx: smoke, lava...), "move" (how the gun is drawn and reloaded), a
## "kill_sound" and, for the ones that have one, a kill "banner" (KillBanner.draw_skin).
## "art" is a picture projected on both sides of the gun, "emblem" a badge placed per gun (EMBLEM_AT).

const ART := "res://assets/textures/skins/"

## Where the emblem sits on each gun: along the gun (0 muzzle, 1 butt), up it (0 bottom, 1 top), and its height as a
## share of the gun body's height (and, for the wide IRONX plate, how much of that height it may use).
const EMBLEM_AT := {
	"sidekick": [0.54, 0.84, 0.2], "hush": [0.53, 0.83, 0.23], "hammer": [0.905, 0.27, 0.3, 0.4], "wasp": [0.61, 0.85, 0.17],
	"kestrel": [0.6, 0.7, 0.3], "raptor": [0.6, 0.7, 0.3], "longbow": [0.735, 0.54, 0.24], "hornet": [0.6, 0.7, 0.3],
	"boar": [0.6, 0.7, 0.3], "heron": [0.53, 0.47, 0.34], "falcon": [0.6, 0.7, 0.3], "rhino": [0.6, 0.7, 0.3],
}

## Guns painted almost black take their two tones from a brightened copy, or Gilded would show hardly any gold on them.
const TONE_LIFT := {"hornet": 14.0, "kestrel": 5.0, "raptor": 4.0, "wasp": 5.0, "boar": 2.5, "falcon": 1.8}

## id -> name, swatch (dark, light, accent), shader parameters.
const FINISHES := {
	"stock": {"name": "Stock", "swatch": [Color(0.2, 0.21, 0.23), Color(0.6, 0.6, 0.62), Color(0.7, 0.7, 0.7)], "params": {}},
	"graphite": {"name": "Graphite", "swatch": [Color(0.05, 0.055, 0.065), Color(0.46, 0.48, 0.52), Color(1.0, 0.42, 0.12)],
		"params": {"rim_color": Color(1.0, 0.55, 0.3), "rim_strength": 0.45, "skin_mix": 0.85, "skin_dark": Color(0.05, 0.055, 0.065), "skin_light": Color(0.46, 0.48, 0.52),
			"skin_metal": 0.5, "skin_rough": 0.32, "accent": Color(1.0, 0.42, 0.12), "accent_glow": 1.6,
			"accent_recolor": 0.8, "accent_recolor_glow": 0.8}},
	"ember": {"name": "Ember", "swatch": [Color(0.06, 0.035, 0.03), Color(0.24, 0.09, 0.06), Color(1.0, 0.36, 0.08)],
		"params": {"rim_color": Color(1.0, 0.42, 0.18), "rim_strength": 0.55, "skin_mix": 0.92, "skin_dark": Color(0.05, 0.03, 0.025), "skin_light": Color(0.22, 0.08, 0.05),
			"skin_metal": 0.25, "skin_rough": 0.38, "accent": Color(1.0, 0.36, 0.08), "accent_glow": 2.4,
			"accent_recolor": 1.0, "accent_recolor_glow": 2.2, "pattern_glow": 1.4, "pattern_scale": 16.0}},
	"glacier": {"name": "Glacier", "swatch": [Color(0.55, 0.66, 0.78), Color(0.93, 0.96, 1.0), Color(0.3, 0.85, 1.0)],
		"params": {"rim_color": Color(0.55, 0.9, 1.0), "rim_strength": 0.5, "skin_mix": 0.9, "skin_dark": Color(0.42, 0.52, 0.64), "skin_light": Color(0.92, 0.95, 1.0),
			"skin_metal": 0.1, "skin_rough": 0.18, "accent": Color(0.3, 0.85, 1.0), "accent_glow": 2.0,
			"accent_recolor": 1.0, "accent_recolor_glow": 1.8}},
	"gilded": {"name": "Gilded", "lift": true, "swatch": [Color(0.04, 0.035, 0.03), Color(1.0, 0.76, 0.34), Color(1.0, 0.85, 0.5)],
		"params": {"rim_color": Color(1.0, 0.82, 0.45), "rim_strength": 0.45, "skin_mix": 0.95, "skin_dark": Color(0.035, 0.03, 0.028), "skin_light": Color(1.0, 0.74, 0.32),
			"skin_metal": 1.0, "skin_rough": 0.22, "accent": Color(1.0, 0.85, 0.5), "accent_glow": 1.2,
			"accent_recolor": 0.9, "accent_recolor_glow": 0.6, "pattern": 0.3, "pattern_scale": 70.0}},
	"voidline": {"name": "Voidline", "swatch": [Color(0.05, 0.03, 0.09), Color(0.16, 0.09, 0.26), Color(0.95, 0.25, 1.0)],
		"params": {"rim_color": Color(0.85, 0.35, 1.0), "rim_strength": 0.55, "skin_mix": 0.92, "skin_dark": Color(0.04, 0.025, 0.08), "skin_light": Color(0.13, 0.08, 0.2),
			"skin_metal": 0.35, "skin_rough": 0.26, "accent": Color(0.95, 0.25, 1.0), "accent_glow": 2.6,
			"accent_recolor": 1.0, "accent_recolor_glow": 2.4, "pattern_glow": 1.6, "pattern_scale": 20.0}},
	"verdant": {"name": "Verdant", "swatch": [Color(0.03, 0.08, 0.06), Color(0.11, 0.25, 0.18), Color(0.45, 1.0, 0.6)],
		"params": {"rim_color": Color(0.5, 1.0, 0.65), "rim_strength": 0.5, "skin_mix": 0.9, "skin_dark": Color(0.03, 0.07, 0.05), "skin_light": Color(0.1, 0.22, 0.16),
			"skin_metal": 0.3, "skin_rough": 0.3, "accent": Color(0.45, 1.0, 0.6), "accent_glow": 1.8,
			"accent_recolor": 1.0, "accent_recolor_glow": 1.6, "pattern_glow": 1.1, "pattern_scale": 24.0}},
	"jet_black": {"rarity": "common", "name": "Jet Black", "swatch": [Color(0.02, 0.02, 0.022), Color(0.05, 0.05, 0.055), Color(1, 1, 1)],
		"emblem": ART + "emblem_ironx.png", "emblem_aspect": 1.0,
		"params": {"rim_color": Color(0.75, 0.8, 0.9), "rim_strength": 0.16, "skin_mix": 1.0, "skin_dark": Color(0.03, 0.03, 0.033), "skin_light": Color(0.1, 0.1, 0.108),
			"skin_metal": 0.0, "skin_rough": 0.82, "accent": Color(0.07, 0.07, 0.075), "accent_recolor": 1.0}},
	"tsunami_blue": {"rarity": "common", "name": "Tsunami Blue", "swatch": [Color(0.02, 0.13, 0.42), Color(0.08, 0.45, 0.92), Color(1, 1, 1)],
		"art": ART + "skin_tsunami.png", "emblem": ART + "emblem_wave.png", "emblem_aspect": 1.0, "outline": Color(1, 1, 1),
		"params": {"rim_color": Color(0.8, 0.92, 1.0), "rim_strength": 0.4, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.42,
			"accent": Color(1, 1, 1), "accent_recolor": 1.0, "art_mix": 1.0}},
	"artist_craft": {"rarity": "rare", "name": "Artist Craft", "swatch": [Color(0.2, 0.095, 0.04), Color(0.34, 0.17, 0.08), Color(0.98, 0.72, 0.26)],
		"art": ART + "skin_craft.png", "emblem": ART + "emblem_gold.png", "emblem_aspect": 3.2,
		"params": {"rim_color": Color(1.0, 0.8, 0.45), "rim_strength": 0.4, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.45,
			"accent": Color(0.98, 0.7, 0.24), "accent_recolor": 1.0, "accent_metal": 0.4, "art_mix": 1.0, "art_metal": 0.35, "emblem_metal": 0.1}},
	"marine": {"rarity": "rare", "name": "Marine", "swatch": [Color(0.24, 0.3, 0.19), Color(0.62, 0.56, 0.41), Color(0.36, 0.26, 0.16)],
		"art": ART + "skin_marine.png",
		"params": {"rim_color": Color(0.85, 0.9, 0.75), "rim_strength": 0.2, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.72,
			"accent": Color(0.2, 0.22, 0.14), "accent_recolor": 1.0, "art_mix": 1.0, "art_scale": 1.0}},
	# ---- epic
	"devils_fang": {"rarity": "epic", "name": "Devil's Fang", "swatch": [Color(0.04, 0.04, 0.04), Color(0.3, 0.02, 0.02), Color(1.0, 0.1, 0.1)],
		"art": ART + "skin_devil.png", "emblem": ART + "emblem_devil.png", "emblem_aspect": 1.4545, "emblem_size": 1.75,
		"fx": "devil", "fx_color": Color(1.0, 0.1, 0.08), "move": "bite", "kill_sound": "kill_devil", "kill_db": -5.0, "banner": "devil",
		"params": {"rim_color": Color(1.0, 0.25, 0.22), "rim_strength": 0.3, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.4, "own_light": 0.0,
			"accent": Color(0.9, 0.05, 0.05), "accent_glow": 1.4, "accent_recolor": 1.0, "accent_recolor_glow": 0.5, "art_mix": 1.0, "art_glow": 1.5, "art_flow": 0.8, "emblem_glow": 0.55}},
	"neon_circuit": {"rarity": "epic", "name": "Neon Circuit", "swatch": [Color(0.05, 0.02, 0.1), Color(0.3, 0.08, 0.5), Color(0.2, 0.95, 1.0)],
		"art": ART + "skin_neon.png", "fx": "neon", "fx_color": Color(0.2, 0.95, 1.0), "move": "glitch", "kill_sound": "kill_neon", "kill_db": 1.0, "banner": "neon",
		"params": {"rim_color": Color(0.4, 0.8, 1.0), "rim_strength": 0.45, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.32, "own_light": 0.0,
			"accent": Color(0.2, 0.9, 1.0), "accent_glow": 1.6, "accent_recolor": 1.0, "accent_recolor_glow": 0.9, "art_mix": 1.0, "art_glow": 1.5, "art_flow": 1.6}},
	"dragon_scale": {"rarity": "epic", "name": "Dragon Scale", "swatch": [Color(0.1, 0.01, 0.01), Color(0.55, 0.06, 0.04), Color(1.0, 0.5, 0.1)],
		"art": ART + "skin_dragon.png", "emblem": ART + "emblem_dragon.png", "emblem_aspect": 1.0, "emblem_size": 1.35,
		"fx": "dragon", "fx_color": Color(1.0, 0.42, 0.08), "move": "roar", "kill_sound": "kill_dragon", "kill_db": 0.5, "banner": "dragon",
		"params": {"rim_color": Color(1.0, 0.5, 0.3), "rim_strength": 0.45, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.3, "own_light": 0.0,
			"accent": Color(1.0, 0.4, 0.06), "accent_glow": 1.5, "accent_recolor": 1.0, "accent_recolor_glow": 0.6, "art_mix": 1.0, "art_glow": 1.9, "art_flow": 0.7, "emblem_glow": 0.5}},
	# ---- legendary
	"magma_blast": {"rarity": "legendary", "name": "Magma Blast", "swatch": [Color(0.16, 0.02, 0.03), Color(0.5, 0.08, 0.05), Color(1.0, 0.6, 0.08)],
		"art": ART + "skin_magma.png", "emblem": ART + "emblem_magma.png", "emblem_aspect": 1.0, "emblem_size": 1.7, "aura": Color(1.0, 0.3, 0.05), "aura_width": 0.007, "aura_strength": 0.35,
		"fx": "magma", "fx_color": Color(1.0, 0.5, 0.1), "move": "slam", "kill_sound": "kill_magma", "kill_db": -4.0, "banner": "magma",
		"params": {"rim_color": Color(1.0, 0.4, 0.15), "rim_strength": 0.45, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.6, "own_light": 0.0,
			"accent": Color(1.0, 0.42, 0.06), "accent_glow": 1.8, "art_gain": 1.45, "accent_recolor": 1.0, "accent_recolor_glow": 0.8, "art_mix": 1.0, "art_glow": 1.7, "art_flow": 1.0, "emblem_glow": 0.8}},
	"nightmare_tangle": {"rarity": "legendary", "name": "Nightmare Tangle", "swatch": [Color(0.03, 0.01, 0.05), Color(0.3, 0.05, 0.5), Color(0.8, 0.35, 1.0)],
		"art": ART + "skin_nightmare.png", "emblem": ART + "emblem_nightmare.png", "emblem_aspect": 1.0, "emblem_size": 2.0, "aura": Color(0.5, 0.12, 1.0), "aura_width": 0.012, "aura_strength": 0.6,
		"fx": "nightmare", "fx_color": Color(0.7, 0.25, 1.0), "move": "drift", "kill_sound": "kill_nightmare", "kill_db": 0.0, "banner": "nightmare",
		"params": {"rim_color": Color(0.7, 0.35, 1.0), "rim_strength": 0.5, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.45, "own_light": 0.0,
			"accent": Color(0.7, 0.2, 1.0), "accent_glow": 1.8, "art_gain": 1.7, "accent_recolor": 1.0, "accent_recolor_glow": 0.8, "art_mix": 1.0, "art_glow": 1.5, "art_flow": 0.7, "emblem_glow": 0.8}},
	"galaxy": {"rarity": "legendary", "name": "Galaxy", "swatch": [Color(0.02, 0.02, 0.08), Color(0.4, 0.12, 0.7), Color(1.0, 0.78, 0.3)],
		"art": ART + "skin_galaxy.png", "outline": Color(1.0, 0.72, 0.25), "fx": "galaxy", "fx_color": Color(0.75, 0.7, 1.0), "move": "orbit", "kill_sound": "kill_galaxy", "kill_db": 4.0, "banner": "galaxy",
		"params": {"rim_color": Color(1.0, 0.8, 0.45), "rim_strength": 0.4, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.22, "own_light": 0.0,
			"accent": Color(1.0, 0.72, 0.25), "accent_glow": 1.4, "accent_recolor": 1.0, "accent_recolor_glow": 0.3, "accent_metal": 0.4, "art_mix": 1.0, "art_glow": 1.6, "art_flow": 0.5, "art_scroll": 0.022}},
	"royal_tiger": {"rarity": "legendary", "name": "Royal Tiger", "swatch": [Color(0.02, 0.018, 0.016), Color(0.86, 0.56, 0.14), Color(1.0, 0.88, 0.5)],
		"art": ART + "skin_tiger.png", "emblem": ART + "emblem_tiger.png", "emblem_aspect": 1.0, "emblem_size": 1.5,
		"fx": "tiger", "fx_color": Color(1.0, 0.75, 0.25), "move": "pounce", "kill_sound": "kill_tiger", "kill_db": 3.0, "banner": "tiger",
		"params": {"rim_color": Color(1.0, 0.85, 0.5), "rim_strength": 0.5, "skin_mix": 1.0, "skin_metal": 0.0, "skin_rough": 0.24, "own_light": 0.0,
			"accent": Color(1.0, 0.74, 0.26), "accent_glow": 1.4, "accent_recolor": 1.0, "accent_metal": 0.4, "art_mix": 1.0, "art_metal": 0.55, "art_glow": 0.9, "art_flow": 0.9, "emblem_glow": 0.3}},
}
const ORDER := ["stock", "graphite", "ember", "glacier", "verdant", "voidline", "gilded", "jet_black", "tsunami_blue", "artist_craft", "marine",
	"devils_fang", "neon_circuit", "dragon_scale", "magma_blast", "nightmare_tangle", "galaxy", "royal_tiger"]
## Guns whose own paint is flat grey start on a finish instead of "stock".
const DEFAULTS := {"rhino": "graphite"}


## Guns you can skin, in shop order (no knife or ability guns).
static func guns() -> Array[String]:
	var out: Array[String] = []
	for id in GameData.weapons:
		var slot := str(GameData.weapons[id].get("slot", ""))
		if slot == "primary" or slot == "sidearm":
			out.append(id)
	return out


## "" for the free finishes.
static func rarity(finish: String) -> String:
	return str(FINISHES.get(finish, {}).get("rarity", ""))


## What a kill with this gun sounds and looks like: {sound, db, banner ("" = the game's own badge)}.
static func kill_look(gun_id: String) -> Dictionary:
	var f: Dictionary = FINISHES[selected(gun_id)] if gun_id != "" else {}
	return {"sound": f.get("kill_sound", "kill_confirm"), "db": f.get("kill_db", -3.0), "banner": f.get("banner", "")}


static func selected(gun_id: String) -> String:
	var id := str(Settings.gun_skins.get(gun_id, DEFAULTS.get(gun_id, "stock")))
	return id if FINISHES.has(id) and Crates.owns(gun_id, id) else "stock"


static func select(gun_id: String, finish: String) -> void:
	if not FINISHES.has(finish) or not Crates.owns(gun_id, finish):
		return
	Settings.gun_skins[gun_id] = finish
	Settings.save_settings()


## Shader parameters for this gun's chosen finish (empty = the gun's own paint).
static func params(gun_id: String, finish := "") -> Dictionary:
	if finish == "":
		finish = selected(gun_id)
	return FINISHES.get(finish, FINISHES.stock).params
