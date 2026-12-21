class_name GunSkins
extends RefCounted
## Selectable first-person gun finishes (Valorant-style skins). A finish repaints the gun's neutral
## paint into a two-tone scheme (shaders/viewmodel_gun.gdshader), turns its coloured trim into a
## glowing accent and can add an etched line pattern. The choice is saved per gun in
## user://settings.cfg [skins] and only changes how YOUR gun looks (first person + lobby showcase).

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
	"gilded": {"name": "Gilded", "swatch": [Color(0.04, 0.035, 0.03), Color(1.0, 0.76, 0.34), Color(1.0, 0.85, 0.5)],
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
}
const ORDER := ["stock", "graphite", "ember", "glacier", "gilded", "voidline", "verdant"]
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


static func selected(gun_id: String) -> String:
	var id := str(Settings.gun_skins.get(gun_id, DEFAULTS.get(gun_id, "stock")))
	return id if FINISHES.has(id) else "stock"


static func select(gun_id: String, finish: String) -> void:
	if not FINISHES.has(finish):
		return
	Settings.gun_skins[gun_id] = finish
	Settings.save_settings()


## Shader parameters for this gun's chosen finish (empty = the gun's own paint).
static func params(gun_id: String, finish := "") -> Dictionary:
	if finish == "":
		finish = selected(gun_id)
	return FINISHES.get(finish, FINISHES.stock).params
