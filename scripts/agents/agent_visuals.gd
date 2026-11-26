class_name AgentVisuals
extends RefCounted
## Builds agent bodies from the shared role models and recolours them per agent
## with material overrides (cheap: no extra meshes or textures per agent).

const LOOPING := ["idle", "walk", "run", "crouch"]
static var _scenes: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func body(agent_def: Dictionary, team_color: Color) -> Node3D:
	var style: String = agent_def.get("style", "duelist")
	var path := "res://models/characters/agent_%s.glb" % style
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scenes[path]
	if scene == null:
		return Node3D.new()
	var inst := scene.instantiate() as Node3D
	recolor(inst, agent_def, team_color)
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for n in LOOPING:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return inst


static func recolor(root: Node, agent_def: Dictionary, team_color: Color) -> void:
	var pal: Dictionary = agent_def.get("palette", {})
	var colors := {
		"Primary": GameData.color_of(pal.get("primary"), Color(0.3, 0.32, 0.36)),
		"Secondary": GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42)),
		"Skin": GameData.color_of(pal.get("skin"), Color(0.62, 0.45, 0.35)),
		"Visor": GameData.color_of(pal.get("visor"), Color(1, 0.7, 0.25)),
		"AccentTeam": team_color,
		"Sleeve": GameData.color_of(pal.get("primary"), Color(0.3, 0.32, 0.36)),
		"Cuff": GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42)),
	}
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			if src == null or not colors.has(src.resource_name):
				continue
			var key := "%s|%s|%s" % [agent_def.get("id", ""), src.resource_name, team_color.to_html()]
			if not _mat_cache.has(key):
				var dup := src.duplicate() as StandardMaterial3D
				dup.albedo_color = colors[src.resource_name]
				if src.resource_name in ["Visor", "AccentTeam"]:
					dup.emission_enabled = true
					dup.emission = colors[src.resource_name]
					dup.emission_energy_multiplier = 1.6
				_mat_cache[key] = dup
			m.set_surface_override_material(i, _mat_cache[key])
