class_name ViewmodelLook
extends RefCounted
## Gives the first-person gun (and arms) the studio-lit "showroom" finish (shaders/viewmodel_gun.gdshader).
## The gun's own StandardMaterial3D textures are carried over; third-person guns keep the plain material.
## Off on Low quality.

const SHADER := preload("res://shaders/viewmodel_gun.gdshader")
static var _cache := {}     # source material -> ShaderMaterial


## Guns whose own paint is flat (plain light grey) get a two-tone finish in first person.
const SKINS := {
	"rhino": {"skin_mix": 0.85, "skin_dark": Color(0.05, 0.055, 0.065), "skin_light": Color(0.46, 0.48, 0.52),
		"skin_metal": 0.5, "skin_rough": 0.32, "accent": Color(1.0, 0.42, 0.12), "accent_glow": 1.6},
}


static func apply(root: Node, gun_id := "") -> void:
	if Settings.quality < 1:
		return
	var skin: Dictionary = SKINS.get(gun_id, {})
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_surface_override_material(i)
			if src == null:
				src = mi.mesh.surface_get_material(i)
			if src is BaseMaterial3D:
				var sm := to_shader(src as BaseMaterial3D)
				if sm is ShaderMaterial:
					for k in skin:
						(sm as ShaderMaterial).set_shader_parameter(k, skin[k])
				mi.set_surface_override_material(i, sm)


static func to_shader(s: BaseMaterial3D) -> Material:
	if _cache.has(s):
		return _cache[s]
	if s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		_cache[s] = s        # glass, sights: keep as they are
		return s
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("albedo_color", s.albedo_color)
	if s.albedo_texture:
		m.set_shader_parameter("albedo_tex", s.albedo_texture)
	m.set_shader_parameter("roughness", s.roughness)
	if s.roughness_texture:
		m.set_shader_parameter("rough_tex", s.roughness_texture)
		m.set_shader_parameter("rough_channel", _mask(s.roughness_texture_channel))
	else:
		m.set_shader_parameter("rough_channel", Vector4(1, 0, 0, 0))
	m.set_shader_parameter("metallic", s.metallic)
	if s.metallic_texture:
		m.set_shader_parameter("metal_tex", s.metallic_texture)
		m.set_shader_parameter("metal_channel", _mask(s.metallic_texture_channel))
	else:
		m.set_shader_parameter("metal_channel", Vector4(1, 0, 0, 0))
	if s.ao_enabled and s.ao_texture:
		m.set_shader_parameter("ao_tex", s.ao_texture)
		m.set_shader_parameter("ao_channel", _mask(s.ao_texture_channel))
		m.set_shader_parameter("use_ao", 1.0)
	if s.normal_enabled and s.normal_texture:
		m.set_shader_parameter("normal_tex", s.normal_texture)
		m.set_shader_parameter("use_normal", 1.0)
		m.set_shader_parameter("normal_depth", s.normal_scale)
	if s.emission_enabled:
		m.set_shader_parameter("emission_color", s.emission)
		m.set_shader_parameter("emission_energy", s.emission_energy_multiplier)
		if s.emission_texture:
			m.set_shader_parameter("emission_tex", s.emission_texture)
		else:
			m.set_shader_parameter("emission_tex", _white())
	_cache[s] = m
	return m


static func _mask(ch: int) -> Vector4:
	match ch:
		BaseMaterial3D.TEXTURE_CHANNEL_GREEN: return Vector4(0, 1, 0, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_BLUE: return Vector4(0, 0, 1, 0)
		BaseMaterial3D.TEXTURE_CHANNEL_ALPHA: return Vector4(0, 0, 0, 1)
		BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE: return Vector4(0.333, 0.333, 0.333, 0)
	return Vector4(1, 0, 0, 0)


static var _white_tex: Texture2D
static func _white() -> Texture2D:
	if _white_tex == null:
		var img := Image.create(4, 4, false, Image.FORMAT_RGB8)
		img.fill(Color.WHITE)
		_white_tex = ImageTexture.create_from_image(img)
	return _white_tex
