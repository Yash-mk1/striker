class_name ViewmodelLook
extends RefCounted
## Gives the first-person gun (and arms) the studio-lit "showroom" finish (shaders/viewmodel_gun.gdshader).
## The gun's own StandardMaterial3D textures are carried over; third-person guns keep the plain material.
## Off on Low quality.

const SHADER := preload("res://shaders/viewmodel_gun.gdshader")
const AURA := preload("res://shaders/viewmodel_aura.gdshader")
const OUTLINE := preload("res://shaders/viewmodel_outline.gdshader")
static var _cache := {}     # source material -> ShaderMaterial


static var _skinned := {}   # "source id|finish" -> ShaderMaterial with that finish


## finish "" = the finish the player picked for this gun (GunSkins); arms pass no gun id.
static func apply(root: Node, gun_id := "", finish := "") -> void:
	if Settings.quality < 1:
		return
	var fin := finish if finish != "" else (GunSkins.selected(gun_id) if gun_id != "" else "stock")
	var skin: Dictionary = GunSkins.params(gun_id, fin)
	var info: Dictionary = GunSkins.FINISHES.get(fin, {})
	var lift: bool = info.get("lift", false)
	var drawn: bool = info.has("art") or info.has("emblem")
	var body := _body_mesh(root) if drawn else null
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var src: Material = mi.get_surface_override_material(i)
			if src == null:
				src = mi.mesh.surface_get_material(i)
			if src is BaseMaterial3D:
				# Arms and stock guns share one material per source; a finish gets its own copy.
				var base_src: Material = src.get_meta("vm_source", src)
				var sm := to_shader(base_src as BaseMaterial3D, gun_id)
				if sm is ShaderMaterial and not skin.is_empty():
					# Artwork is fitted to each mesh of each gun, so those copies are per gun and part.
					var key := "%d|%s" % [base_src.get_instance_id(), fin] + ("|%s|%d" % [gun_id, mi.mesh.get_instance_id()] if drawn else ("|" + gun_id if lift else ""))
					if not _skinned.has(key):
						var dup := (sm as ShaderMaterial).duplicate() as ShaderMaterial
						for k in skin:
							dup.set_shader_parameter(k, skin[k])
						if drawn:
							_fit_art(dup, info, gun_id, mi, mi == body)
						if lift:
							dup.set_shader_parameter("skin_gain", float(GunSkins.TONE_LIFT.get(gun_id, 1.0)))
						_skinned[key] = dup
					sm = _skinned[key]
				mi.set_surface_override_material(i, sm)


## The gun itself, not its sight: the longest mesh (names change when a merged gun is copied).
static func _body_mesh(root: Node) -> MeshInstance3D:
	var best: MeshInstance3D = null
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh and (best == null or mi.mesh.get_aabb().size.z > best.mesh.get_aabb().size.z):
			best = mi
	return best


## The skin's artwork and badge, fitted to this gun part: the picture is one gun-body high and repeats along the gun.
static func _fit_art(m: ShaderMaterial, info: Dictionary, gun_id: String, mi: MeshInstance3D, body: bool) -> void:
	var box := mi.mesh.get_aabb()
	m.set_shader_parameter("art_box", Vector4(box.position.z, box.position.y, maxf(box.size.y, 0.06), box.position.x))
	if info.has("art"):
		m.set_shader_parameter("art_tex", load(info.art))
	if info.has("emblem") and body:
		var at: Array = GunSkins.EMBLEM_AT.get(gun_id, [0.6, 0.7, 0.3])
		var h: float = box.size.y * float(at[2]) * float(info.get("emblem_size", 1.0))
		var aspect: float = info.emblem_aspect
		if aspect > 2.0:
			h *= float(at[3]) if at.size() > 3 else 0.62                       # a nameplate is wide: keep it inside the same spot
		m.set_shader_parameter("emblem_tex", load(info.emblem))
		m.set_shader_parameter("emblem_rect", Vector4(box.position.z + box.size.z * float(at[0]), box.position.y + box.size.y * float(at[1]), h * aspect, h))
	if info.has("outline") and m.get_shader_parameter("albedo_tex") != null:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE
		o.set_shader_parameter("color", info.outline)
		m.next_pass = o
	if info.has("aura") and m.get_shader_parameter("albedo_tex") != null:
		var u := ShaderMaterial.new()
		u.shader = AURA
		u.set_shader_parameter("color", info.aura)
		u.set_shader_parameter("width", info.aura_width)
		u.set_shader_parameter("strength", info.aura_strength)
		m.next_pass = u


static func to_shader(s: BaseMaterial3D, gun_id := "") -> Material:
	if _cache.has(s):
		return _cache[s]
	# (The Wasp's body was exported as "blend" although its paint is solid.)
	if s.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and not (gun_id == "wasp" and s.albedo_texture != null):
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
			m.set_shader_parameter("accent_map", 1.0)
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
