class_name AgentVisuals
extends RefCounted
## Agent bodies. Every agent has its own model, built by tools/art/build_agents.py on a male or
## female base body (agents.json "look"). All share one size, so hitboxes stay fair. Models carry
## no textures: materials are made here and shared (cheap: four draw calls per agent).

const LOOPING := ["idle", "walk", "run", "crouch"]
const MODEL_DIR := "res://models/characters/agents/"
## Median colour of each skin texture, so each agent's skin tone can be tinted on top.
const SKIN_REF := {"male": Color(0.62, 0.443, 0.318), "female": Color(0.659, 0.471, 0.325)}
## Kit colours: each vertex of the "Kit" surface points at one cell of a 16x1 palette.
## The order must match build_agents.py.
enum Cell { JACKET, PANTS, VEST, DARK, BOOTS, TRIM, TEAM, VISOR, HELMET, METAL, SOLE }
const PALETTE_CELLS := 16
## Where the eyes sit at the rest pose (model space): the centre of the head hitbox.
const EYE_REST := Vector3(0.0, 1.66, 0.065)
static var _scenes: Dictionary = {}
static var _mat_cache: Dictionary = {}


static func body_type(agent_def: Dictionary) -> String:
	var look: Dictionary = agent_def.get("look", {})
	return "female" if str(look.get("body", "male")) == "female" else "male"


static func model_path(agent_def: Dictionary) -> String:
	return MODEL_DIR + "agent_%s.glb" % str(agent_def.get("id", ""))


static func body(agent_def: Dictionary, team_color: Color) -> Node3D:
	var path := model_path(agent_def)
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scenes[path]
	if scene == null:
		push_warning("No model for agent '%s'" % str(agent_def.get("id", "")))
		return Node3D.new()
	var inst := scene.instantiate() as Node3D
	recolor(inst, agent_def, team_color)
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for n in LOOPING:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return inst


## Flash feedback: a yellow face mask shown on a body while it is blinded (for as long
## as the blind lasts). A forward-facing half sphere over the face; cheap, no shaders.
const BLIND_COLOR := Color(1.0, 0.88, 0.1)
static var _blind_mat: StandardMaterial3D
static var _blind_mesh: SphereMesh


static func add_blind_mask(parent: Node3D, fixed_height := -1.0) -> MeshInstance3D:
	if _blind_mesh == null:
		_blind_mesh = SphereMesh.new()
		_blind_mesh.radius = 0.135
		_blind_mesh.height = 0.27
		_blind_mesh.is_hemisphere = true
		_blind_mesh.radial_segments = 16
		_blind_mesh.rings = 6
		_blind_mat = StandardMaterial3D.new()
		_blind_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_blind_mat.albedo_color = BLIND_COLOR
		_blind_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var m := MeshInstance3D.new()
	m.name = "BlindMask"
	m.mesh = _blind_mesh
	m.material_override = _blind_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.rotation.x = PI * 0.5            # dome faces forward (+Z, the way models look)
	m.visible = false
	m.set_meta("fixed_height", fixed_height)
	parent.add_child(m)
	if fixed_height >= 0.0:
		m.position = Vector3(0, fixed_height, 0.035)
	return m


## Shows/hides the mask and keeps it on the face (follows the head bone through
## crouch and death animations when the model has a skeleton).
## Enemy outline colours, in the order of Settings.enemy_outline (0 = off).
const OUTLINE_COLORS: Array[Color] = [Color(0, 0, 0, 0), Color(1.0, 0.12, 0.1), Color(1.0, 0.9, 0.1), Color(0.95, 0.2, 1.0)]
const OUTLINE_NAMES: Array[String] = ["Off", "Red", "Yellow", "Purple"]
const OUTLINE_SHADER := preload("res://shaders/enemy_outline.gdshader")
static var _outlines: Dictionary = {}


## Colour for enemies on the minimap, big map and range map. Follows the enemy outline choice, so a
## player who picked yellow or purple (colour-blind friendly) sees the same colour everywhere.
const ENEMY_UI_DEFAULT := Color(1, 0.35, 0.3)

static func enemy_ui_color() -> Color:
	var choice := Settings.enemy_outline
	if choice <= 0 or choice >= OUTLINE_COLORS.size():
		return ENEMY_UI_DEFAULT
	return OUTLINE_COLORS[choice].lerp(Color.WHITE, 0.15)


## One shared material per colour (null = no outline).
static func outline_material(choice: int) -> ShaderMaterial:
	if choice <= 0 or choice >= OUTLINE_COLORS.size():
		return null
	if not _outlines.has(choice):
		var m := ShaderMaterial.new()
		m.shader = OUTLINE_SHADER
		m.set_shader_parameter("colour", OUTLINE_COLORS[choice])
		_outlines[choice] = m
	return _outlines[choice]


## Puts the outline on the skinned body (not the gun or face mask), or takes it off with null.
static func set_outline(model: Node3D, mat: Material) -> void:
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.skin != null:
			mi.material_overlay = mat


## Shadow curling round a nearsighted agent's head (Vatic's Dread Vision).
static func nearsight_haze() -> Node3D:
	var n := Node3D.new()
	n.name = "NearsightHaze"
	n.position = Vector3(0, 1.62, 0)
	Vfx.emitter(n, {"tex": Vfx.tex("smoke"), "additive": false, "amount": 14, "life": 0.9, "size": Vector2(0.35, 0.35),
		"shape": "sphere", "radius": 0.18, "vel": Vector2(0.05, 0.25), "spin": 50.0, "scale": Vector2(0.7, 1.3),
		"colors": Vfx.ramp([[0.0, Color(0.1, 0.02, 0.16, 0.0)], [0.3, Color(0.12, 0.03, 0.2, 0.75)], [1.0, Color(0.05, 0.0, 0.08, 0.0)]])})
	Vfx.emitter(n, {"tex": Vfx.tex("soft"), "amount": 6, "life": 0.5, "size": Vector2(0.12, 0.12), "shape": "sphere",
		"radius": 0.16, "vel": Vector2(0.0, 0.1),
		"colors": Vfx.ramp([[0.0, Color(0.6, 0.25, 1.0, 0.0)], [0.4, Color(0.65, 0.3, 1.0, 0.8)], [1.0, Color(0.4, 0.1, 0.8, 0.0)]])})
	return n


static func update_blind_mask(model: Node3D, mask: MeshInstance3D, blinded: bool) -> void:
	if mask == null:
		return
	mask.visible = blinded
	if not blinded or float(mask.get_meta("fixed_height", -1.0)) >= 0.0 or model == null:
		return
	var skel := model.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		mask.position = Vector3(0, 1.67, 0.035)
		return
	var bi := skel.find_bone("Head")
	if bi < 0:
		mask.position = Vector3(0, 1.67, 0.035)
		return
	# Centre the yellow face on the eyes, following the head as it animates.
	var on_head := skel.get_bone_global_rest(bi).affine_inverse() * EYE_REST
	var eyes := skel.global_transform * (skel.get_bone_global_pose(bi) * on_head)
	var fwd := model.global_transform.basis.z.normalized()
	mask.global_position = eyes - Vector3(0, 0.02, 0) - fwd * 0.05


## The 16 kit colours for one agent. Second value: the parts that glow (team bands, visor).
static func kit_colors(agent_def: Dictionary, team_color: Color) -> Array:
	var pal: Dictionary = agent_def.get("palette", {})
	var primary := GameData.color_of(pal.get("primary"), Color(0.3, 0.32, 0.36))
	var secondary := GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42))
	var visor := GameData.color_of(pal.get("visor"), Color(1, 0.7, 0.25))
	var colors := []
	colors.resize(PALETTE_CELLS)
	colors.fill(Color.BLACK)
	colors[Cell.JACKET] = primary.lightened(0.06)
	colors[Cell.PANTS] = primary.lerp(secondary, 0.22).darkened(0.18)
	colors[Cell.VEST] = secondary.darkened(0.22)
	colors[Cell.DARK] = Color(0.115, 0.12, 0.135)
	colors[Cell.BOOTS] = Color(0.17, 0.14, 0.12)
	colors[Cell.TRIM] = primary.darkened(0.32)
	colors[Cell.TEAM] = team_color.darkened(0.3)
	colors[Cell.VISOR] = visor.darkened(0.45)
	colors[Cell.HELMET] = Color(0.24, 0.25, 0.28)
	colors[Cell.METAL] = Color(0.56, 0.58, 0.62)
	colors[Cell.SOLE] = Color(0.06, 0.06, 0.065)
	var glow := []
	glow.resize(PALETTE_CELLS)
	glow.fill(Color.BLACK)
	glow[Cell.TEAM] = team_color.darkened(0.3)
	glow[Cell.VISOR] = visor.darkened(0.55)
	return [colors, glow]


static func _palette_texture(colors: Array) -> ImageTexture:
	var img := Image.create_empty(PALETTE_CELLS, 1, false, Image.FORMAT_RGB8)
	for i in PALETTE_CELLS:
		img.set_pixel(i, 0, colors[i])
	return ImageTexture.create_from_image(img)


## The shared material for one surface of an agent model: "Kit", "Skin", "Eyes" or "Hair".
static func material(slot: String, agent_def: Dictionary, team_color: Color) -> StandardMaterial3D:
	var sex := body_type(agent_def)
	var look: Dictionary = agent_def.get("look", {})
	var key := ""
	match slot:
		"Kit":
			key = "Kit|%s|%s" % [agent_def.get("id", ""), team_color.to_html()]
		"Skin", "Hair":
			key = "%s|%s" % [slot, agent_def.get("id", "")]
		"Eyes":
			key = "Eyes"
		_:
			return null
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.resource_name = slot
	m.metallic = 0.0
	match slot:
		"Kit":
			var both := kit_colors(agent_def, team_color)
			m.albedo_texture = _palette_texture(both[0])
			m.emission_enabled = true
			m.emission = Color.BLACK
			m.emission_texture = _palette_texture(both[1])
			m.emission_energy_multiplier = 1.1
			m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			m.vertex_color_use_as_albedo = true      # baked soft shading
			m.roughness = 0.78
		"Skin":
			var pal: Dictionary = agent_def.get("palette", {})
			var want := GameData.color_of(pal.get("skin"), Color(0.62, 0.45, 0.35))
			var ref: Color = SKIN_REF[sex]
			m.albedo_texture = load(MODEL_DIR + "skin_%s.jpg" % sex)
			m.albedo_color = Color(clampf(want.r / ref.r, 0.35, 1.45), clampf(want.g / ref.g, 0.35, 1.45),
				clampf(want.b / ref.b, 0.35, 1.45))
			m.roughness = 0.75
		"Eyes":
			m.albedo_texture = load(MODEL_DIR + "eyes.png")
			m.roughness = 0.3
		"Hair":
			m.albedo_texture = load(MODEL_DIR + "hair.jpg")
			m.albedo_color = GameData.color_of(look.get("hair_color"), Color(0.15, 0.1, 0.07))
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.roughness = 0.7
	_mat_cache[key] = m
	return m


## The painted body of an agent (shaders/agent_body.gdshader), one shared material per agent and team colour.
const BODY_SHADER := preload("res://shaders/agent_body.gdshader")
static var _volume := []      # [Texture3D, bounds, bounce] of the map in play, or empty


static func body_material(id: String, team_color: Color) -> ShaderMaterial:
	var key := "Body|%s|%s|%d" % [id, team_color.to_html(), mini(Settings.quality, 1)]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := ShaderMaterial.new()
	m.resource_name = "Body"
	m.shader = BODY_SHADER
	var base := MODEL_DIR + "agent_%s_%s" % [id, id]
	m.set_shader_parameter("paint", load(base + "_col0.jpg"))
	m.set_shader_parameter("folds", load(base + "_nrm1.png"))
	m.set_shader_parameter("mask", load(MODEL_DIR + "agent_%s_mask.png" % id))
	m.set_shader_parameter("team_color", team_color)
	m.set_shader_parameter("detail", 1.0 if Settings.quality >= 1 else 0.0)
	_apply_volume(m)
	_mat_cache[key] = m
	return m


## Tells the agents which map's baked light they stand in. MapLook calls it when a map is dressed; no volume
## (menus, Training, Low quality) means plain sky light.
static func set_light_volume(vol: Texture3D = null, bounds := Rect2(), bounce := 0.0) -> void:
	_volume = [vol, bounds, bounce] if vol else []
	for k in _mat_cache:
		if str(k).begins_with("Body|"):
			_apply_volume(_mat_cache[k])


static func _apply_volume(m: ShaderMaterial) -> void:
	m.set_shader_parameter("use_volume", 0.0 if _volume.is_empty() else 1.0)
	if _volume.is_empty():
		m.set_shader_parameter("light_volume", null)
		return
	var b: Rect2 = _volume[1]
	m.set_shader_parameter("light_volume", _volume[0])
	m.set_shader_parameter("volume_box", Vector4(b.position.x, b.position.y, b.size.x, b.size.y))
	m.set_shader_parameter("bounce", _volume[2])


## Gives every surface under `root` (an agent body or first-person arms) its agent's materials.
static func recolor(root: Node, agent_def: Dictionary, team_color: Color) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(i)
			if src == null:
				continue
			var mat := material(src.resource_name, agent_def, team_color)
			if mat:
				m.set_surface_override_material(i, mat)
			elif src.resource_name.ends_with("Body"):
				m.set_surface_override_material(i, body_material(str(agent_def.get("id", "")), team_color))
