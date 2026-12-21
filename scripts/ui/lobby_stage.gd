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
var _emblem: Node3D
var _lamps: Array = []
var _pose: LockPose
var _pose_body: Node3D
var _pose_fx := {}
var _pose_float := 0.0       # 0..1 how far Aria has lifted off the pad
var _pose_cam_tw: Tween
var _pose_gun: Node3D
var _pose_ik: Node
var _shake := 0.0
var _locked_agent := ""
var _showcase: Node3D
var _sign: Node3D
var _holo: Node3D
## Text on the empty centre pad's hologram (main menu: "CHOOSE A MODE").
var empty_text := "CHOOSE A MODE"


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
	var set_nodes := LobbyScenery.build(_vp)
	_emblem = set_nodes.get("ring")
	_lamps = set_nodes.get("lights", [])
	var fx := LobbyFx.build(_vp)
	_showcase = fx.get("showcase")
	_sign = fx.get("sign")
	# Warm back light so the agents get a bright edge against the dusk.
	var rim := OmniLight3D.new()
	rim.position = Vector3(0, 3.2, -3.4)
	rim.light_color = Color(1.0, 0.62, 0.42)
	rim.light_energy = 1.8
	rim.omni_range = 7.0
	_vp.add_child(rim)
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
	_cam_base = Vector3(-screen_shift * 2.2, 1.45, 6.4)
	_cam_target = Vector3(-screen_shift * 2.2, 1.0, 0.0)
	_cam.position = _cam_base
	_cam.look_at(_cam_target, Vector3.UP)


var _cam_base := Vector3.ZERO
var _cam_target := Vector3.ZERO


## entries: [{agent, name, team}] — first one is centre stage.
func set_lineup(entries: Array) -> void:
	var sig := str(entries)
	if sig == _sig:
		return
	_sig = sig
	_reset_pose()
	for c in _slots.get_children():
		c.queue_free()
	for i in mini(entries.size(), PAD_X.size()):
		var e: Dictionary = entries[i]
		var slot := Node3D.new()
		slot.position = Vector3(PAD_X[i], 0, PAD_Z[i])
		_slots.add_child(slot)
		var def := GameData.agent(str(e.get("agent", ""))) if str(e.get("agent", "")) != "" else {}
		var pal: Array = def.get("palette", {}).get("secondary", [0.45, 0.85, 1.0])   # empty pad: cool cyan
		var accent := Color(float(pal[0]), float(pal[1]), float(pal[2]))
		_add_pad(slot, accent, i == 0)
		if def.is_empty():
			if i == 0:
				_holo = LobbyFx.empty_hologram(slot, empty_text)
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


## Lock-in camera per agent: where it sits and what it looks at.
const LOCK_CAM := {
	"default": [Vector3(0.0, 1.3, 3.1), Vector3(0.0, 1.0, 0.0)],
	"aria": [Vector3(0.0, 1.55, 3.6), Vector3(0.0, 1.25, 0.0)],
	"vatic": [Vector3(-0.2, 1.3, 2.3), Vector3(-0.25, 1.2, 0.8)],
	"shifa": [Vector3(0.0, 1.25, 3.3), Vector3(0.0, 1.0, 0.0)],
	"scout": [Vector3(0.0, 1.35, 3.4), Vector3(0.0, 1.15, 0.0)],
	"tremor": [Vector3(0.0, 1.2, 3.2), Vector3(0.0, 0.95, 0.0)],
}
var _look_at := Vector3(0, 1.0, 0)


## Lock-in: the agent strikes a signature pose with its own effect, camera pushes in, burst of light.
func play_lock(accent: Color, agent_id := "") -> void:
	if _slots.get_child_count() == 0:
		return
	var slot := _slots.get_child(0)
	var anim := slot.find_child("AnimationPlayer", true, false) as AnimationPlayer
	inspect_yaw = 0.0
	_idle_since = -3.0
	_locked_agent = agent_id
	var body := _pose_body_of(slot)
	var skel := slot.find_child("Skeleton3D", true, false) as Skeleton3D
	var posed := body != null and skel != null and LockPose.has_pose(agent_id)
	if posed:
		_start_pose(agent_id, body, slot, skel, accent)
	elif anim and anim.has_animation("crouch"):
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
		var cfg: Array = LOCK_CAM.get(agent_id, LOCK_CAM["default"])
		if _pose_cam_tw and _pose_cam_tw.is_valid():
			_pose_cam_tw.kill()
		_cam_pos = _cam.position
		_look_at = Vector3(0.0, 1.0, 0.0)
		_pose_cam_tw = create_tween().set_parallel(true)
		_pose_cam_tw.tween_property(self, "_cam_pos", cfg[0], 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_pose_cam_tw.tween_property(self, "_look_at", cfg[1], 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _pose_body_of(slot: Node) -> Node3D:
	for c in slot.get_children():
		if c is Node3D and c.find_child("Skeleton3D", true, false):
			return c
	return null


func _start_pose(agent_id: String, body: Node3D, slot: Node3D, skel: Skeleton3D, accent: Color) -> void:
	_pose_body = body
	if _pose_ik:
		_pose_ik.set("active", false)
	if _pose_gun and is_instance_valid(_pose_gun):
		_pose_gun.visible = false
	_pose = LockPose.new()
	_pose.agent_id = agent_id
	skel.add_child(_pose)
	create_tween().tween_property(_pose, "blend", 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_pose_fx = LockFx.spawn(agent_id, body, slot, skel, accent)
	if bool(_pose_fx.get("float", false)):
		create_tween().tween_property(self, "_pose_float", 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _tick_pose(dt: float) -> void:
	if _cam and _locked_agent != "":
		var shake_off := Vector3.ZERO
		if _shake > 0.0:
			_shake = maxf(_shake - dt * 2.6, 0.0)
			shake_off = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * _shake * 0.05
		_cam.position = _cam_pos + shake_off
		_cam.look_at(_look_at + shake_off * 0.3, Vector3.UP)
	if _pose == null or not is_instance_valid(_pose):
		return
	_pose.t += dt
	if _pose_body and is_instance_valid(_pose_body):
		_pose_body.position.y = _pose_float * (0.5 + sin(_pose.t * 1.8) * 0.05)
	if _pose.consume_impact():
		_shake = 1.0
		var slot := _slots.get_child(0) as Node3D
		LockFx.tremor_impact(slot, Color.WHITE)
		Sfx.play("round_win", -14.0, 0.6)
	LockFx.track(_pose_fx.get("follow", []))
	var drones: Array = _pose_fx.get("drones", [])
	for i in drones.size():
		var d := drones[i] as Node3D
		if is_instance_valid(d):
			d.position.y += sin(_pose.t * 2.4 + i * 2.1) * dt * 0.06
			d.rotation.y = sin(_pose.t * 1.1 + i) * 0.4 + (0.5 if i == 0 else -0.5) * 0.0


var _cam_pos := Vector3.ZERO


func _reset_pose() -> void:
	_pose = null
	_pose_body = null
	_pose_fx = {}
	_pose_float = 0.0
	_pose_gun = null
	_pose_ik = null
	_locked_agent = ""
	_shake = 0.0
	_cam_pos = Vector3.ZERO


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
	if solo:
		_pose_gun = gun
		_pose_ik = ik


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
	if _emblem:
		_emblem.rotation.z += dt * 0.28
	if _showcase:
		_showcase.rotation.y += dt * 0.6
		_showcase.position.y = 1.32 + sin(_t * 1.3) * 0.04
	if _sign:
		# Neon flicker: mostly steady, now and then a quick stutter.
		var flick := 1.0 if fmod(_t, 7.3) > 0.22 else (0.35 if fmod(_t * 23.0, 1.0) > 0.5 else 1.0)
		var letters := _sign.get_node_or_null("Letters") as Label3D
		if letters:
			letters.modulate.a = flick
	if is_instance_valid(_holo):
		for i in 2:
			var r := _holo.get_node_or_null("HoloRing%d" % i) as Node3D
			if r:
				r.rotation.y += dt * (0.8 if i == 0 else -0.55)
				r.position.y = (0.6 + i * 0.9) + sin(_t * 1.6 + i) * 0.08
		var ht := _holo.get_node_or_null("HoloText") as Label3D
		if ht:
			ht.modulate.a = 0.75 + 0.25 * sin(_t * 2.4)
	if not solo and _cam and _locked_agent == "" and _pose == null:
		# Slow handheld drift so the lobby never looks frozen.
		_cam.position = _cam_base + Vector3(sin(_t * 0.13) * 0.22, sin(_t * 0.19) * 0.07, sin(_t * 0.09) * 0.15)
		_cam.look_at(_cam_target, Vector3.UP)
	for i in _lamps.size():
		(_lamps[i] as OmniLight3D).light_energy = 1.3 + sin(_t * 3.1 + i * 2.0) * 0.08 + sin(_t * 7.3 + i) * 0.04
	_tick_pose(dt)
	if solo and _slots and _slots.get_child_count() > 0:
		if _idle_since > 2.5 and _locked_agent == "":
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
