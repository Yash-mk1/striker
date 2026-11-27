class_name AgentVisuals
extends RefCounted
## Builds agent bodies from the shared role models and recolours them per agent
## with material overrides (cheap: no extra meshes or textures per agent).

const LOOPING := ["idle", "walk", "run", "crouch"]
static var _scenes: Dictionary = {}
static var _mat_cache: Dictionary = {}


## Shared realistic body used by every agent and bot (same height and hitboxes for all).
## Falls back to the old role models if it's missing.
const SOLDIER := "res://models/characters/agent_soldier.glb"
## Average colour of the soldier's skin texture, so each agent's skin tone can be tinted on top.
const SOLDIER_SKIN_REF := Color(0.7295, 0.5584, 0.4817)


static func body(agent_def: Dictionary, team_color: Color) -> Node3D:
	var style: String = agent_def.get("style", "duelist")
	var path := "res://models/characters/agent_%s.glb" % style
	if ResourceLoader.exists(SOLDIER):
		path = SOLDIER
	if not _scenes.has(path):
		_scenes[path] = load(path) if ResourceLoader.exists(path) else null
	var scene: PackedScene = _scenes[path]
	if scene == null:
		return Node3D.new()
	var inst := scene.instantiate() as Node3D
	recolor(inst, agent_def, team_color)
	if path == SOLDIER:
		_add_gear(inst, agent_def, team_color)
	_trim_shadows(inst)
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap:
		for n in LOOPING:
			if ap.has_animation(n):
				ap.get_animation(n).loop_mode = Animation.LOOP_LINEAR
	return inst


## Performance: only the big body parts cast shadows. Small gear (pouches, armbands,
## headgear, glasses) skips the shadow pass, which roughly halves each agent's shadow cost
## with no visible difference at play distance.
static func _trim_shadows(inst: Node3D) -> void:
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var m := (mi as MeshInstance3D).mesh
		var big := false
		if m:
			var aabb := m.get_aabb()
			big = aabb.size.length() > 0.9
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if big \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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
	var le := skel.find_bone("CC_Base_L_Eye")
	var re := skel.find_bone("CC_Base_R_Eye")
	if le >= 0 and re >= 0:
		# Soldier body: centre the yellow face on the eyes, following the head as it animates.
		var pl := (skel.global_transform * skel.get_bone_global_pose(le)).origin
		var pr := (skel.global_transform * skel.get_bone_global_pose(re)).origin
		var fwd := model.global_transform.basis.z.normalized()
		mask.global_position = (pl + pr) * 0.5 - Vector3(0, 0.02, 0) - fwd * 0.05
		return
	var bi := skel.find_bone("head")
	if bi < 0:
		mask.position = Vector3(0, 1.67, 0.035)
		return
	var pose := skel.global_transform * skel.get_bone_global_pose(bi)
	var up := pose.basis.y.normalized()
	var world_pos := pose.origin + up * 0.12
	mask.global_position = world_pos + (model.global_transform.basis.z.normalized() * 0.035)


## Puts a node on a bone, placed at `model_xf` (model space, at the bone's rest pose).
static func _on_bone(skel: Skeleton3D, bone: String, node: Node3D, model_xf: Transform3D) -> void:
	var bi := skel.find_bone(bone)
	if bi < 0:
		node.queue_free()
		return
	var att := BoneAttachment3D.new()
	att.bone_name = bone
	skel.add_child(att)
	var skel_model := _model_xf(skel)
	var bone_model := skel_model * skel.get_bone_global_rest(bi)
	node.transform = bone_model.affine_inverse() * model_xf
	att.add_child(node)


static func _model_xf(n: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur := n
	while cur != null and not (cur.get_parent() == null or cur.name == "AgentSoldier"):
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _bone_model_pos(skel: Skeleton3D, bone: String) -> Vector3:
	var bi := skel.find_bone(bone)
	return (_model_xf(skel) * skel.get_bone_global_rest(bi)).origin if bi >= 0 else Vector3.ZERO


static func _part(mesh: Mesh, color: Color, glow := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	if glow:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.6
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


## Team armbands on both upper arms (blue = your team, red = enemy) and role headgear
## modelled on the original agents: duelist visor band, controller hood + mask,
## initiator goggles, sentinel helmet.
static func _add_gear(root: Node3D, agent_def: Dictionary, team_color: Color) -> void:
	var skel := root.find_child("Skeleton3D", true, false) as Skeleton3D
	if skel == null:
		return
	var pal: Dictionary = agent_def.get("palette", {})
	var primary := GameData.color_of(pal.get("primary"), Color(0.3, 0.32, 0.36))
	var secondary := GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42))
	var visor := GameData.color_of(pal.get("visor"), Color(1, 0.7, 0.25))
	var dark := Color(0.12, 0.12, 0.14)
	# Armbands
	for side in ["L", "R"]:
		var a := _bone_model_pos(skel, "CC_Base_%s_Upperarm" % side)
		var b := _bone_model_pos(skel, "CC_Base_%s_Forearm" % side)
		var mid := a.lerp(b, 0.4)
		var dir := (b - a).normalized()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.058
		cm.bottom_radius = 0.058
		cm.height = 0.05
		cm.radial_segments = 12
		var band := _part(cm, team_color, true)
		var up := dir
		var x := up.cross(Vector3.FORWARD).normalized() if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
		var z := x.cross(up).normalized()
		_on_bone(skel, "CC_Base_%s_Upperarm" % side, band, Transform3D(Basis(x, up, z), mid))
	# Headgear
	var le := _bone_model_pos(skel, "CC_Base_L_Eye")
	var re := _bone_model_pos(skel, "CC_Base_R_Eye")
	var eyes := (le + re) * 0.5
	var head := _bone_model_pos(skel, "CC_Base_Head")
	var center := Vector3(0, eyes.y + 0.02, head.z + 0.01)
	var style := str(agent_def.get("style", "duelist"))
	var hide := []
	match style:
		"duelist":
			var bm := BoxMesh.new()
			bm.size = Vector3(0.17, 0.035, 0.03)
			_on_bone(skel, "CC_Base_Head", _part(bm, visor, true), Transform3D(Basis.IDENTITY, eyes + Vector3(0, 0.005, 0.035)))
			hide = ["Glass_LP1"]
		"controller":
			var sm := SphereMesh.new()
			sm.radius = 0.135
			sm.height = 0.29
			sm.radial_segments = 16
			sm.rings = 8
			var hood := _part(sm, primary)
			_on_bone(skel, "CC_Base_Head", hood, Transform3D(Basis.IDENTITY.scaled(Vector3(1.0, 1.0, 1.05)), center + Vector3(0, 0.02, -0.025)))
			var mm := BoxMesh.new()
			mm.size = Vector3(0.13, 0.06, 0.04)
			_on_bone(skel, "CC_Base_Head", _part(mm, dark), Transform3D(Basis.IDENTITY, eyes + Vector3(0, -0.065, 0.06)))
			var vb := BoxMesh.new()
			vb.size = Vector3(0.15, 0.02, 0.02)
			_on_bone(skel, "CC_Base_Head", _part(vb, visor, true), Transform3D(Basis.IDENTITY, eyes + Vector3(0, 0.0, 0.07)))
			hide = ["Hat_LP2", "Glass_LP1"]
		"initiator":
			for sx in [-1.0, 1.0]:
				var cm2 := CylinderMesh.new()
				cm2.top_radius = 0.026
				cm2.bottom_radius = 0.03
				cm2.height = 0.03
				cm2.radial_segments = 12
				_on_bone(skel, "CC_Base_Head", _part(cm2, visor, true),
					Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(sx * 0.032, eyes.y, eyes.z + 0.045)))
			var st := BoxMesh.new()
			st.size = Vector3(0.2, 0.025, 0.2)
			_on_bone(skel, "CC_Base_Head", _part(st, dark), Transform3D(Basis.IDENTITY, Vector3(0, eyes.y + 0.005, head.z + 0.005)))
			hide = ["Glass_LP1"]
		"sentinel":
			var hm := SphereMesh.new()
			hm.radius = 0.14
			hm.height = 0.2
			hm.is_hemisphere = true
			hm.radial_segments = 16
			hm.rings = 6
			_on_bone(skel, "CC_Base_Head", _part(hm, secondary), Transform3D(Basis.IDENTITY, Vector3(0, eyes.y + 0.015, head.z + 0.01)))
			var vz := BoxMesh.new()
			vz.size = Vector3(0.16, 0.035, 0.03)
			_on_bone(skel, "CC_Base_Head", _part(vz, visor, true), Transform3D(Basis.IDENTITY, eyes + Vector3(0, 0.0, 0.06)))
			hide = ["Hat_LP2", "Glass_LP1"]
	for n in hide:
		var node := root.find_child(n, true, false)
		if node:
			(node as Node3D).visible = false


static func recolor(root: Node, agent_def: Dictionary, team_color: Color) -> void:
	var pal: Dictionary = agent_def.get("palette", {})
	var colors := {
		"Primary": GameData.color_of(pal.get("primary"), Color(0.3, 0.32, 0.36)),
		"Secondary": GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42)),
		"Skin": GameData.color_of(pal.get("skin"), Color(0.62, 0.45, 0.35)),
		"Visor": GameData.color_of(pal.get("visor"), Color(1, 0.7, 0.25)),
		"Hat": GameData.color_of(pal.get("secondary"), Color(0.55, 0.5, 0.42)).darkened(0.35),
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
				if src.resource_name == "Skin" and src.albedo_texture:
					# Tint the photo skin texture toward this agent's skin tone.
					var want: Color = colors["Skin"]
					dup.albedo_color = Color(clampf(want.r / SOLDIER_SKIN_REF.r, 0.3, 1.6),
						clampf(want.g / SOLDIER_SKIN_REF.g, 0.3, 1.6), clampf(want.b / SOLDIER_SKIN_REF.b, 0.3, 1.6))
				elif src.albedo_texture and src.resource_name in ["Primary", "Secondary", "Hat"]:
					dup.albedo_color = colors[src.resource_name].lightened(0.1)
				if src.resource_name in ["Visor", "AccentTeam"]:
					dup.emission_enabled = true
					dup.emission = colors[src.resource_name]
					dup.emission_energy_multiplier = 1.6
				_mat_cache[key] = dup
			m.set_surface_override_material(i, _mat_cache[key])
