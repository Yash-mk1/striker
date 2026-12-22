class_name MapLook
extends RefCounted
## Baked lighting for the maps (graphics loop). Swaps the dressing's opaque materials for
## shaders/map_surface.gdshader, which keeps the same textures and adds the map's baked light volume
## (assets/textures/light/<map>_light.png, made by tools/art/bake_bounce.py): ambient light falls off
## in alleys, corners and covered rooms and stays full in open squares. Medium and High only.

const SHADER := preload("res://shaders/map_surface.gdshader")
const SHADER_2SIDED := preload("res://shaders/map_surface_2sided.gdshader")
const SHADER_BLEND := preload("res://shaders/map_surface_blend.gdshader")
const WINDOW := preload("res://shaders/window_glass.gdshader")
const VOLUME := "res://assets/textures/light/%s_light.png"
const DECALS := "res://assets/textures/decals/"
const BOUNCE_STRENGTH := 1.5
static var _cache := {}


static func volume_for(map_id: String) -> Texture3D:
	var path := VOLUME % map_id
	return load(path) as Texture3D if ResourceLoader.exists(path) else null


## Returns how many mesh instances now use the baked-light material.
## Warm lamp bounce added in rooms that see no sky (shaders/map_surface.gdshaderinc).
const INTERIOR_FILL := 0.32


static func apply(root: Node, map_id: String, bounds: Rect2) -> int:
	AgentVisuals.set_light_volume()
	if Settings.quality < 1:
		return 0
	var vol := volume_for(map_id)
	if vol == null:
		return 0
	AgentVisuals.set_light_volume(vol, bounds, float(FoundryMap.LAYOUT.light.get("bounce", BOUNCE_STRENGTH)))
	root.tree_exiting.connect(func(): AgentVisuals.set_light_volume())
	_cache.clear()
	var n := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		var src: Material = mi.material_override
		if src is BaseMaterial3D:
			var m := _convert(src as BaseMaterial3D, vol, bounds)
			if m != src:
				mi.material_override = m
				n += 1
			continue
		if src != null or mi.mesh == null:
			continue
		var changed := false
		for i in mi.mesh.get_surface_count():
			var s := mi.get_surface_override_material(i)
			if s == null:
				s = mi.mesh.surface_get_material(i)
			if s is BaseMaterial3D:
				var m := _convert(s as BaseMaterial3D, vol, bounds)
				if m != s:
					mi.set_surface_override_material(i, m)
					changed = true
		if changed:
			n += 1
	return n


static func _convert(s: BaseMaterial3D, vol: Texture3D, bounds: Rect2) -> Material:
	if _cache.has(s):
		return _cache[s]
	if s.albedo_texture and s.albedo_texture.resource_path == FoundryDressing.WINDOW_ATLAS:
		var wm := ShaderMaterial.new()
		wm.shader = WINDOW
		wm.set_shader_parameter("atlas", s.albedo_texture)
		_cache[s] = wm
		return wm
	# Leave glass, decals, glows, unlit and triplanar materials as they are.
	var decal := s.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and s.albedo_texture != null \
			and not s.albedo_texture.resource_path.contains("mosaic") \
			and s.albedo_texture.resource_path.begins_with(DECALS)
	if (s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not decal) or s.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			or s.emission_enabled or s.uv1_triplanar or s.billboard_mode != BaseMaterial3D.BILLBOARD_DISABLED:
		_cache[s] = s
		return s
	var m := ShaderMaterial.new()
	m.shader = SHADER_BLEND if decal else SHADER_2SIDED if s.cull_mode == BaseMaterial3D.CULL_DISABLED else SHADER
	# Decals were drawn too bright for full light: stains must stay darker than the wall.
	m.set_shader_parameter("albedo_color", s.albedo_color * (Color(0.55, 0.55, 0.55) if decal else Color.WHITE))
	if s.albedo_texture:
		m.set_shader_parameter("albedo_tex", s.albedo_texture)
	m.set_shader_parameter("use_vertex_color", 1.0 if s.vertex_color_use_as_albedo else 0.0)
	m.set_shader_parameter("uv1_scale", s.uv1_scale)
	m.set_shader_parameter("uv1_offset", s.uv1_offset)
	m.set_shader_parameter("roughness", s.roughness)
	m.set_shader_parameter("metallic", s.metallic)
	if s is ORMMaterial3D and (s as ORMMaterial3D).orm_texture:
		m.set_shader_parameter("orm_tex", (s as ORMMaterial3D).orm_texture)
		m.set_shader_parameter("use_orm", 1.0)
	if s.normal_enabled and s.normal_texture:
		m.set_shader_parameter("normal_tex", s.normal_texture)
		m.set_shader_parameter("use_normal", 1.0)
		m.set_shader_parameter("normal_depth", s.normal_scale)
	if s.detail_enabled and s.detail_albedo and s.detail_blend_mode == BaseMaterial3D.BLEND_MODE_MUL:
		m.set_shader_parameter("detail_tex", s.detail_albedo)
		m.set_shader_parameter("use_detail", 1.0)
	m.set_shader_parameter("light_volume", vol)
	m.set_shader_parameter("use_volume", 1.0)
	m.set_shader_parameter("volume_box", Vector4(bounds.position.x, bounds.position.y, bounds.size.x, bounds.size.y))
	var sky_floor: Variant = FoundryMap.LAYOUT.get("light", {}).get("baked_sky_floor", null)
	if sky_floor != null:
		m.set_shader_parameter("sky_floor", float(sky_floor))   # per map: Monsoon's dusk needs more fill
	m.set_shader_parameter("interior_fill", float(FoundryMap.LAYOUT.get("light", {}).get("interior_fill", INTERIOR_FILL)))
	m.set_shader_parameter("bounce", float(FoundryMap.LAYOUT.light.get("bounce", BOUNCE_STRENGTH)))
	_cache[s] = m
	return m
