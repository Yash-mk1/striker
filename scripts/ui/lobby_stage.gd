class_name LobbyStage
extends SubViewportContainer
## 3D lobby backdrop: agents standing on lit pads in a hangar. The first entry stands on the
## centre pad (your agent), the rest on the side pads. Used by the main menu and the friends room.

const PAD_X := [0.0, 1.55, -1.55, 2.9, -2.9]   # first squad mates go right (menus sit on the left)
const PAD_Z := [0.0, -0.75, -0.75, -1.6, -1.6]
const TEAM_COLORS := [Color(0.45, 0.85, 1.0), Color(1.0, 0.5, 0.45)]

## Shift the line-up sideways on screen (-1..1) so menus can sit beside it.
var screen_shift := 0.0:
	set(v):
		screen_shift = v
		_aim_camera()

## One big agent for the agent-select screen: closer camera, no side pads, drag to turn it.
var solo := false:
	set(v):
		solo = v
		_aim_camera()
var inspect_yaw := 0.0
var _idle_since := 0.0

var _vp: SubViewport
var _cam: Camera3D
var _slots: Node3D
var _sig := ""
var _t := 0.0


func _ready() -> void:
	stretch = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_2X if Settings.quality >= 1 else Viewport.MSAA_DISABLED
	add_child(_vp)
	_build_set()
	_slots = Node3D.new()
	_vp.add_child(_slots)


func _build_set() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.05, 0.06, 0.08)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.6, 0.7)
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.glow_enabled = true
	e.glow_intensity = 0.7
	e.fog_enabled = true
	e.fog_light_color = Color(0.12, 0.13, 0.17)
	e.fog_density = 0.035
	env.environment = e
	_vp.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-38, 28, 0)
	key.light_energy = 1.1
	key.light_color = Color(1.0, 0.94, 0.86)
	key.shadow_enabled = true
	_vp.add_child(key)
	var rim := OmniLight3D.new()
	rim.position = Vector3(0, 3.2, -3.2)
	rim.light_color = Color(1.0, 0.45, 0.35)
	rim.light_energy = 2.2
	rim.omni_range = 7.0
	_vp.add_child(rim)
	# Floor
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	floor_mi.material_override = _mat(Color(0.13, 0.14, 0.17), 0.0, 0.55)
	_vp.add_child(floor_mi)
	# Back wall with angled light strips (original hangar look)
	var wall := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(20, 7, 0.4)
	wall.mesh = bm
	wall.position = Vector3(0, 3.5, -4.6)
	wall.material_override = _mat(Color(0.1, 0.11, 0.14), 0.0, 0.8)
	_vp.add_child(wall)
	for i in 7:
		var strip := MeshInstance3D.new()
		var sm := BoxMesh.new()
		sm.size = Vector3(0.12, 4.2, 0.05)
		strip.mesh = sm
		strip.position = Vector3(-6.0 + i * 2.0, 2.6, -4.38)
		strip.rotation_degrees.z = 18.0
		strip.material_override = _emissive(Color(1.0, 0.38, 0.3) if i % 3 == 0 else Color(0.35, 0.75, 1.0), 2.2)
		_vp.add_child(strip)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(20, 0.08, 0.05)
	band.mesh = bb
	band.position = Vector3(0, 0.7, -4.38)
	band.material_override = _emissive(Color(1.0, 0.85, 0.5), 1.6)
	_vp.add_child(band)
	# Crates for depth
	for spec in [[Vector3(-5.2, 0.6, -2.8), 1.2, 20.0], [Vector3(-4.3, 0.45, -3.6), 0.9, -10.0], [Vector3(5.0, 0.7, -3.0), 1.4, -15.0]]:
		var c := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3.ONE * float(spec[1])
		c.mesh = cm
		c.position = spec[0]
		c.rotation_degrees.y = float(spec[2])
		c.material_override = _mat(Color(0.32, 0.3, 0.24), 0.0, 0.9)
		_vp.add_child(c)
	_cam = Camera3D.new()
	_cam.fov = 40.0
	_vp.add_child(_cam)
	_aim_camera()


func _aim_camera() -> void:
	if _cam == null:
		return
	if solo:
		_cam.position = Vector3(0.0, 1.25, 3.9)
		_cam.look_at(Vector3(0.0, 1.0, 0.0), Vector3.UP)
		return
	_cam.position = Vector3(-screen_shift * 2.2, 1.45, 6.4)
	_cam.look_at(Vector3(-screen_shift * 2.2, 1.0, 0.0), Vector3.UP)


## entries: [{agent, name, team}] — first one is centre stage.
func set_lineup(entries: Array) -> void:
	var sig := str(entries)
	if sig == _sig:
		return
	_sig = sig
	for c in _slots.get_children():
		c.queue_free()
	for i in mini(entries.size(), PAD_X.size()):
		var e: Dictionary = entries[i]
		var slot := Node3D.new()
		slot.position = Vector3(PAD_X[i], 0, PAD_Z[i])
		_slots.add_child(slot)
		var def := GameData.agent(str(e.get("agent", "")))
		var pal: Array = def.get("palette", {}).get("secondary", [1, 1, 1])
		var accent := Color(float(pal[0]), float(pal[1]), float(pal[2]))
		_add_pad(slot, accent, i == 0)
		if def.is_empty():
			continue
		var body := AgentVisuals.body(def, TEAM_COLORS[clampi(int(e.get("team", 0)), 0, 1)])
		body.rotation.y = deg_to_rad([0.0, -14.0, 14.0, -22.0, 22.0][i])
		slot.add_child(body)
		var anim := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if anim and anim.has_animation("idle"):
			anim.get_animation("idle").loop_mode = Animation.LOOP_LINEAR
			anim.play("idle")
			anim.seek(randf() * 1.5, true)
		if solo:
			_give_gun(body, str(ROLE_GUN.get(str(def.get("role", "")), "raptor")))
			_intro(body, anim, accent)
			continue
		_give_gun(body, ["raptor", "kestrel", "wasp", "longbow", "hammer"][i])
		var lbl := Label3D.new()
		lbl.text = "%s\n%s" % [str(e.get("name", "")), str(def.get("name", "")).to_upper()] if str(e.get("name", "")) != "" else str(def.get("name", "")).to_upper()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.font_size = 44 if i == 0 else 34
		lbl.pixel_size = 0.0045
		lbl.outline_size = 12
		lbl.position = Vector3(0, 2.15, 0)
		lbl.modulate = Color(1, 1, 1) if i == 0 else Color(1, 1, 1, 0.85)
		slot.add_child(lbl)


## Agent select: each role carries its signature gun.
const ROLE_GUN := {"Assault": "kestrel", "Recon": "raptor", "Control": "wasp", "Anchor": "longbow"}
var _intro_tw: Tween
var _flare: OmniLight3D


## Agent select entrance: the agent walks in from the side, turns to face you, the pad lights up.
func _intro(body: Node3D, anim: AnimationPlayer, accent: Color) -> void:
	if _intro_tw and _intro_tw.is_valid():
		_intro_tw.kill()
	body.position = Vector3(-1.6, 0, 0.0)
	inspect_yaw = PI * 0.5
	_idle_since = -1.2
	if anim and anim.has_animation("walk"):
		anim.get_animation("walk").loop_mode = Animation.LOOP_LINEAR
		anim.play("walk", 0.1)
	if _flare == null:
		_flare = OmniLight3D.new()
		_flare.position = Vector3(0, 1.6, 1.2)
		_flare.omni_range = 5.0
		_vp.add_child(_flare)
	_flare.light_color = accent
	_flare.light_energy = 0.0
	_intro_tw = create_tween()
	_intro_tw.tween_property(body, "position:x", 0.0, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_intro_tw.parallel().tween_property(_flare, "light_energy", 3.0, 0.4)
	_intro_tw.tween_callback(func():
		if anim and anim.has_animation("idle"):
			anim.play("idle", 0.25))
	_intro_tw.tween_property(self, "inspect_yaw", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_intro_tw.parallel().tween_property(_flare, "light_energy", 0.8, 0.8)
	_pad_pulse(accent)


## A ring of light expanding from the pad.
func _pad_pulse(accent: Color, strength := 1.0) -> void:
	if _slots.get_child_count() == 0:
		return
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.7
	tm.outer_radius = 0.78
	tm.rings = 32
	ring.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(accent, 0.9 * strength)
	ring.material_override = mat
	ring.position.y = 0.14
	_slots.get_child(0).add_child(ring)
	var tw := ring.create_tween()
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector3.ONE * (2.6 + strength), 0.7)
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.7)
	tw.chain().tween_callback(ring.queue_free)


## Lock-in: the agent drops into a ready crouch and stands, a burst of light, camera pushes in.
func play_lock(accent: Color) -> void:
	if _slots.get_child_count() == 0:
		return
	var anim := _slots.get_child(0).find_child("AnimationPlayer", true, false) as AnimationPlayer
	inspect_yaw = 0.0
	_idle_since = -3.0
	if anim and anim.has_animation("crouch"):
		anim.play("crouch", 0.12)
		get_tree().create_timer(0.35).timeout.connect(func():
			if is_instance_valid(anim) and anim.has_animation("idle"):
				anim.play("idle", 0.2))
	_pad_pulse(accent, 1.6)
	if _flare:
		_flare.light_color = accent
		var tw := create_tween()
		tw.tween_property(_flare, "light_energy", 6.0, 0.12)
		tw.tween_property(_flare, "light_energy", 1.2, 0.6)
	if _cam:
		var tw2 := create_tween()
		tw2.tween_property(_cam, "position", Vector3(0.0, 1.3, 3.1), 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## Same hold as in matches: gun in front of the chest, both hands on it.
func _give_gun(body: Node3D, weapon_id: String) -> void:
	var skel := body.find_child("Skeleton3D", true, false) as Skeleton3D
	var def := GameData.weapon(weapon_id)
	if skel == null or def.is_empty():
		return
	var gun := ModelFactory.weapon_for(def)
	skel.add_child(gun)
	var ik := HoldIK.new()
	skel.add_child(ik)
	ik.set_gun(gun, BotCombatant._hold_kind(def), body)


func _add_pad(slot: Node3D, accent: Color, main: bool) -> void:
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.75 if main else 0.6
	cm.bottom_radius = cm.top_radius + 0.08
	cm.height = 0.12
	cm.radial_segments = 6       # hexagonal pad
	pad.mesh = cm
	pad.position.y = 0.06
	pad.material_override = _mat(Color(0.2, 0.21, 0.25), 0.4, 0.4)
	slot.add_child(pad)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = cm.top_radius - 0.06
	tm.outer_radius = cm.top_radius + 0.02
	tm.rings = 6
	tm.ring_segments = 6
	ring.mesh = tm
	ring.position.y = 0.125
	ring.scale = Vector3(1, 0.3, 1)
	ring.material_override = _emissive(accent, 2.5 if main else 1.6)
	slot.add_child(ring)
	if main:
		var spot := SpotLight3D.new()
		spot.position = Vector3(0, 4.2, 1.2)
		spot.rotation_degrees.x = -75
		spot.spot_angle = 26
		spot.light_energy = 3.0
		spot.spot_range = 8.0
		spot.shadow_enabled = true
		slot.add_child(spot)


## Drag on the agent to turn it (inspect).
func drag(dx: float) -> void:
	inspect_yaw += dx * 0.012
	_idle_since = 0.0


func _process(dt: float) -> void:
	_t += dt
	_idle_since += dt
	if solo and _slots and _slots.get_child_count() > 0:
		if _idle_since > 2.5:
			inspect_yaw += dt * 0.35     # slow showroom turn when nobody is dragging
		for c in _slots.get_child(0).get_children():
			if c is Node3D and c.find_child("Skeleton3D", true, false):
				(c as Node3D).rotation.y = inspect_yaw
		return
	if _slots and _slots.get_child_count() > 0:
		# Centre agent turns a little, like on a showroom stand.
		var main := _slots.get_child(0)
		for c in main.get_children():
			if c is Node3D and c.find_child("Skeleton3D", true, false):
				(c as Node3D).rotation.y = sin(_t * 0.5) * 0.25


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _emissive(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m
