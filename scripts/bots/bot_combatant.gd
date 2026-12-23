class_name BotCombatant
extends CharacterBody3D
## A match player body that is not the local human. `controller` decides who drives it:
##  - "ai":     a bot (host/offline). Gets orders from TeamAI and does its own
##              perception, aiming and shooting with the same ballistics as humans.
##  - "remote": on the host, a friend's player. Moved by their input packets; the host
##              keeps its health, hitboxes and loadout authoritative.
##  - "puppet": on a client, anyone else. Just follows the host's snapshots.

const RUN_SPEED := 6.75
const WALK_SPEED := 3.8
const EYE := 1.6
## How far the head hitbox drops in a crouch (the eyes and aim points follow it).
const CROUCH_DROP := 0.55
const FOV_COS := 0.42      # ~130 deg view cone

var stats: CombatantStats
var team := 0
var display_name := "Bot"
var health: HealthComponent
var manager: Node          # MatchManager
var difficulty: Dictionary = {}
var controller := "ai"
var interacting := false
var taking_orb := false
var wants_interact := false

# Orders
var order: Dictionary = {"type": "idle"}
var _path: PackedVector3Array = PackedVector3Array()
var _path_i := 0
var _path_goal := Vector3.INF
var _look_target := Vector3.INF

# Combat
var target: Node3D = null
var _seen_t := 0.0
var _scan_t := 0.0
var _burst_left := 0
var _burst_pause := 0.0
var _last_threat_pos := Vector3.INF
var _threat_t := 0.0
var _stuck_t := 0.0
var _unstick := Vector3.ZERO
var _unstick_t := 0.0

var weapons: Array = [null, null, null]  # [primary, sidearm, ultimate weapon] WeaponStates
# Agents
var kit: AbilityKit = null
var status: StatusEffects
var drone: Node3D = null
var drone_move := Vector2.ZERO          # a friend flying their Recon Drone: their move stick (sent from their phone)
var used_this_round: Dictionary = {}   # bot ability usage memory (reset each round)
var _anim: AnimationPlayer
var _anim_state := ""
var _reveal: MeshInstance3D
var is_enemy := false          # an enemy of the person holding this phone (gets the outline)
var _outline_on: Material      # the outline currently on the model, so it is only set when it changes
var _dash_t := 0.0
var _dash_vel := Vector3.ZERO
var _last_move := Vector3.ZERO
var _abil_t := 0.0
var _prev_pos := Vector3.ZERO
var _prev_pos_v := Vector3.ZERO
var _speed_est := 0.0
var cur := 1
var rng := RandomNumberGenerator.new()

var _model: Node3D
var _hitboxes: Array[Hitbox] = []
var _tag: Label3D
var _ally_pin: MeshInstance3D   # small cyan arrow over a teammate that shows through walls
var _gun: Node3D
var _death_t := 0.0
# Network-driven movement (remote / puppet)
var crouching := false
var net_running := false       # puppets: the host says this body is running
var _net_crouch := false      # crouch reported over the network (remote players and puppets)
var intangible := false        # teleport transit: no hitboxes, invisible
var _tp_guard := 0.0           # after a teleport, ignore stale network positions
var net_on_floor := true
var _net_pos := Vector3.INF
var _net_yaw := 0.0
var _net_weapon := ""


func _ready() -> void:
	add_to_group("assist_targets")
	collision_layer = 8
	collision_mask = 1
	rng.randomize()
	# Spread the bots' periodic work over different frames: with every bot looking for enemies on the
	# same tick, all their vision raycasts landed in one frame (a CPU spike every 0.12 s on phones).
	var phase := float(get_instance_id() % 16) / 16.0
	_scan_t = 0.12 * phase
	_abil_t = 0.5 * phase
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.85
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.925
	add_child(cs)

	_model = ModelFactory.load_scene("res://models/characters/training_bot.glb")
	if _model == null:
		_model = Node3D.new()
	add_child(_model)

	var head_shape := SphereShape3D.new()
	head_shape.radius = Hitbox.HEAD_RADIUS
	var body_shape := BoxShape3D.new()
	body_shape.size = Vector3(0.5, 0.65, 0.32)
	var leg_shape := BoxShape3D.new()
	leg_shape.size = Vector3(0.44, 0.85, 0.3)
	for hb in [
		Hitbox.make("head", self, head_shape, Vector3(0, 1.66, 0)),
		Hitbox.make("body", self, body_shape, Vector3(0, 1.2, 0)),
		Hitbox.make("leg", self, leg_shape, Vector3(0, 0.44, 0)),
	]:
		add_child(hb)
		_hitboxes.append(hb)

	health = HealthComponent.new()
	health.max_health = int(GameData.p("max_health", 100))
	add_child(health)
	health.damaged.connect(_on_damaged)
	health.died.connect(_on_died)
	status = StatusEffects.new()
	status.body = self
	add_child(status)
	_reveal = MeshInstance3D.new()
	var rm := PrismMesh.new()
	rm.size = Vector3(0.22, 0.22, 0.05)
	_reveal.mesh = rm
	var rmat := StandardMaterial3D.new()
	rmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rmat.albedo_color = Color(1, 0.2, 0.15)
	rmat.no_depth_test = true
	rmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	rmat.render_priority = 5
	_reveal.material_override = rmat
	_reveal.rotation_degrees.z = 180
	_reveal.position.y = 2.25
	_reveal.visible = false
	_reveal.ignore_occlusion_culling = true    # drawn through walls: must not be culled by them
	add_child(_reveal)

	_tag = Label3D.new()
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.font_size = 26
	_tag.outline_size = 6
	_tag.pixel_size = 0.006
	_tag.position.y = 2.32
	_tag.no_depth_test = false
	add_child(_tag)

	_ally_pin = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.24, 0.24)
	_ally_pin.mesh = qm
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pmat.albedo_texture = _pin_texture()
	pmat.no_depth_test = true
	pmat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	pmat.render_priority = 4
	_ally_pin.material_override = pmat
	_ally_pin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ally_pin.position.y = 2.12
	_ally_pin.visible = false
	_ally_pin.ignore_occlusion_culling = true
	add_child(_ally_pin)


static var _pin_tex: ImageTexture


## A soft-edged cyan triangle pointing down, shared by every teammate marker.
static func _pin_texture() -> ImageTexture:
	if _pin_tex == null:
		var n := 48
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var t := float(y) / float(n - 1)                   # 0 top .. 1 tip
				var half := (1.0 - t) * 0.5 * 0.9
				var d := half - absf(float(x) / float(n - 1) - 0.5)
				var a := clampf(d * float(n) * 0.5, 0.0, 1.0) if t > 0.06 and t < 0.94 else 0.0
				img.set_pixel(x, y, Color(0.35, 0.85, 1.0, a))
		_pin_tex = ImageTexture.create_from_image(img)
	return _pin_tex


## Allies are tinted blue with a name tag, enemies red with no tag.
func assign_stats(s: CombatantStats, ally_of_viewer: bool) -> void:
	stats = s
	team = s.team
	is_enemy = not ally_of_viewer
	display_name = s.display_name
	kit = s.kit
	status.authority = controller == "ai" or controller == "remote"
	_tag.text = display_name
	_tag.visible = ally_of_viewer
	_ally_pin.visible = ally_of_viewer
	_tag.set_meta("shown", ally_of_viewer)
	_tag.modulate = Color(0.55, 0.85, 1.0)
	var accent := Color(0.25, 0.65, 1.0) if ally_of_viewer else Color(1.0, 0.28, 0.25)
	if s.agent_id != "":
		# Agent body (shared role model, recoloured; same height and hitboxes for everyone).
		var old := _model
		_model = AgentVisuals.body(GameData.agent(s.agent_id), accent)
		add_child(_model)
		if old:
			old.queue_free()
		_blind_mask = AgentVisuals.add_blind_mask(_model)
		_outline_on = null
		_gun = null
		_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_anim_state = ""
		_build_gun()
		return
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(i)
			if mat and mat.resource_name.begins_with("Accent"):
				var dup := mat.duplicate() as StandardMaterial3D
				dup.albedo_color = accent
				dup.emission_enabled = true
				dup.emission = accent
				dup.emission_energy_multiplier = 1.4
				m.set_surface_override_material(i, dup)


func hitbox_rids() -> Array[RID]:
	var out: Array[RID] = [get_rid()]
	for hb in _hitboxes:
		out.append(hb.get_rid())
	return out


func eye_position() -> Vector3:
	return global_position + Vector3(0, EYE - (CROUCH_DROP * 0.95 if crouching else 0.0), 0)


## How much lower a target (player or bot) is because it is crouched, in metres.
static func crouch_drop_of(e: Object) -> float:
	return CROUCH_DROP if e.get("crouched") == true or e.get("crouching") == true else 0.0


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


## Running footsteps (what the direction arrows show). On a friend's phone the host says so,
## because a puppet only receives positions.
func is_running() -> bool:
	if controller == "puppet":
		return net_running and health.alive
	return health.alive and Player.running_pace(horizontal_speed(), on_floor(), crouching)


func on_floor() -> bool:
	return is_on_floor() if controller == "ai" else net_on_floor


func current_weapon_id() -> String:
	if controller != "ai" and _net_weapon != "":
		return _net_weapon
	var w: WeaponState = weapons[cur]
	return w.def["id"] if w else ""


func match_spawn(xform: Transform3D, primary: String, sidearm: String, armor: int) -> void:
	set_meta("move_free_until", Time.get_ticks_msec() + 1500)   # host: a respawn may move a friend anywhere
	global_transform = xform
	rotate_y(PI)   # spawn transforms face -Z; this model faces +Z
	velocity = Vector3.ZERO
	visible = true
	if _ally_pin:
		_ally_pin.visible = _tag.get_meta("shown", false)
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO
	_death_t = 0.0
	interacting = false
	wants_interact = false
	target = null
	order = {"type": "idle"}
	_path = PackedVector3Array()
	_net_pos = Vector3.INF
	_net_yaw = global_rotation.y
	_net_crouch = false
	net_running = false
	set_crouch(false)
	collision_layer = 8
	for hb in _hitboxes:
		hb.collision_layer = Ballistics.MASK_HITBOX
	health.reset(armor)
	weapons = [null, null, null]
	status.clear()
	used_this_round.clear()
	_dash_t = 0.0
	drone = null
	_anim_state = ""
	if primary != "":
		weapons[0] = WeaponState.new(GameData.weapon(primary))
	weapons[1] = WeaponState.new(GameData.weapon(sidearm if sidearm != "" else "sidekick"))
	cur = 0 if weapons[0] else 1
	_build_gun()


func loadout() -> Dictionary:
	return {
		"primary": weapons[0].def["id"] if weapons[0] else "",
		"sidearm": weapons[1].def["id"] if weapons[1] else "sidekick",
	}


func set_loadout(primary: String, sidearm: String, armor: int, keep_ult := false) -> void:
	weapons[0] = WeaponState.new(GameData.weapon(primary)) if primary != "" else null
	weapons[1] = WeaponState.new(GameData.weapon(sidearm if sidearm != "" else "sidekick"))
	if not keep_ult:
		weapons[2] = null
		_stash_ult = null
	cur = 0 if weapons[0] else 1
	health.armor = armor
	health.max_armor = armor
	_build_gun()


func give_primary(id: String, ammo: Array = []) -> void:
	weapons[0] = WeaponState.new(GameData.weapon(id))
	weapons[0].load_with(ammo)
	cur = 0
	_build_gun()


## [bullets in the magazine, spare bullets] of the main gun (it keeps them when it is dropped).
func primary_ammo() -> Array:
	return [weapons[0].ammo, weapons[0].reserve] if weapons[0] else []


func drop_primary() -> String:
	var id: String = weapons[0].def["id"] if weapons[0] else ""
	weapons[0] = null
	if cur == 0:
		cur = 1
		_build_gun()
	return id


func _build_gun() -> void:
	if _gun:
		_gun.queue_free()
	var w: WeaponState = weapons[cur]
	if w == null:
		return
	_build_gun_model(w.def)


func _build_gun_model(def: Dictionary) -> void:
	if _gun:
		_gun.queue_free()
	_gun = ModelFactory.weapon_for(def)
	var skel := _model.find_child("Skeleton3D", true, false) as Skeleton3D if _model else null
	if skel and skel.find_bone(HoldIK.CHEST) >= 0:
		# Soldier body: the gun sits in front of the chest and IK puts both hands on it.
		skel.add_child(_gun)
		if _hold_ik == null or not is_instance_valid(_hold_ik) or _hold_ik.get_parent() != skel:
			_hold_ik = HoldIK.new()
			skel.add_child(_hold_ik)
		_hold_ik.set_gun(_gun, _hold_kind(def), _model)
		return
	if _anim:
		_gun.position = Vector3(-0.1, 1.2, 0.34)
		_gun.rotation.y = PI
		_model.add_child(_gun)
		return
	_gun.position = Vector3(0.22, 1.25, 0.25)   # model faces +Z, gun held forward
	_gun.rotation.y = PI
	_model.add_child(_gun)


# --- Animation level of detail ------------------------------------------------------------
# Bodies far from the camera (or outside the view) update their skeleton (animation + gun IK) a few
# times per second instead of every frame. Close bodies keep the automatic every-frame update.
# Intervals are in physics ticks; the pose simply holds between updates.
const LOD_NEAR := 18.0
const LOD_MID := 40.0
const LOD_FAR := 90.0
var _lod_tier := -1          # -1 unset, 0 every frame, 1..3 manual stepping
var _lod_interval := 1
var _lod_acc := 0.0
var _lod_n := 0
var _lod_check := 0.0
var _lod_skel: Skeleton3D
var _lod_phase := -1
var _lod_settled := 0.0


static func lod_interval_for(dist: float, in_view: bool) -> int:
	if not in_view or dist > LOD_FAR:
		return 8
	if dist <= LOD_NEAR:
		return 1
	return 2 if dist <= LOD_MID else 3


func _update_skeleton_lod(dt: float) -> void:
	if _anim == null:
		return
	if _lod_skel == null or not is_instance_valid(_lod_skel):
		_lod_skel = _model.find_child("Skeleton3D", true, false) as Skeleton3D if _model else null
		_lod_tier = -1
		if _lod_skel == null:
			return
	if _lod_phase < 0:
		_lod_phase = int(get_instance_id() % 8)
	_lod_check -= dt
	if _lod_check <= 0.0:
		_lod_check = 0.15
		var want := 1
		if health.alive:
			want = _lod_want()
		elif _lod_settled > 2.5:
			want = 60            # lying still: effectively frozen
		_set_lod_interval(want)
	if health.alive:
		_lod_settled = 0.0
	else:
		_lod_settled += dt
	if _lod_interval <= 1:
		return
	_lod_acc += dt
	_lod_n += 1
	if _lod_n >= _lod_interval:
		_lod_n = 0
		_lod_step()


func _lod_want() -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 1
	var to := global_position + Vector3(0, 1.0, 0) - cam.global_position
	var d := to.length()
	if d <= LOD_NEAR:
		return 1
	var fwd := -cam.global_transform.basis.z
	var half_h := atan(tan(deg_to_rad(cam.fov) * 0.5) * get_viewport().get_visible_rect().size.aspect())
	var in_view := fwd.dot(to / maxf(d, 0.001)) > cos(minf(half_h + deg_to_rad(30.0), 2.6))
	return lod_interval_for(d, in_view)


func _set_lod_interval(n: int) -> void:
	if n == _lod_interval and _lod_tier >= 0:
		return
	_lod_interval = n
	_lod_tier = 0 if n <= 1 else 1
	var manual := n > 1
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL if manual \
		else AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	_lod_skel.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if manual \
		else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	_lod_acc = 0.0
	_lod_n = _lod_phase % maxi(n, 1)      # bodies don't all update on the same tick


func _lod_step() -> void:
	var t := _lod_acc
	_lod_acc = 0.0
	_anim.advance(t)
	_lod_skel.advance(t)


# --- Orders ------------------------------------------------------------------

func set_order(o: Dictionary) -> void:
	order = o
	var goal: Vector3 = o.get("pos", global_position)
	if goal.distance_to(_path_goal) > 0.5 or _path.is_empty():
		_path = manager.map.path_to(global_position, goal)
		_path_i = 0
		_path_goal = goal
		# If the goal was inside cover the path ends at the nearest good spot: aim for that.
		if not _path.is_empty():
			var end := _path[_path.size() - 1]
			if Vector2(end.x - goal.x, end.z - goal.z).length() > 0.5:
				order = o.duplicate()
				order["pos"] = end
				_path_goal = end
	_look_target = o.get("look", Vector3.INF)


func at_goal(radius := 1.2) -> bool:
	var goal: Vector3 = order.get("pos", global_position)
	return Vector2(global_position.x - goal.x, global_position.z - goal.z).length() <= radius


# --- Main loop -----------------------------------------------------------------

var _step_accum := 0.0
var _step_last := Vector3.INF


## Running bodies make footsteps you hear from where they are (stone, tile or wood by the floor).
## Measured from how far the body moved, so it works the same for bots, friends and puppets.
func _tick_footsteps() -> void:
	var p := global_position
	if not is_running():
		_step_last = p
		_step_accum = 0.0
		return
	if _step_last != Vector3.INF:
		var moved := Vector2(p.x - _step_last.x, p.z - _step_last.z).length()
		if moved < 3.0:      # a teleport or respawn is not a step
			_step_accum += moved
	_step_last = p
	if _step_accum >= Footsteps.STRIDE:
		_step_accum = 0.0
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		if cam != null:
			Footsteps.play_other(p, cam.global_position)


func _physics_process(dt: float) -> void:
	_sync_crouch()
	_update_anim(dt)
	_tick_footsteps()
	if not health.alive:
		if _anim == null:
			_death_t = minf(_death_t + dt * 3.0, 1.0)
			_model.rotation.x = lerpf(0.0, -PI * 0.5, ease(_death_t, 0.4))
			_model.position.y = lerpf(0.0, 0.15, _death_t)
		return
	if controller != "ai":
		_follow_network(dt)
		return
	if manager == null or not manager.combat_allowed():
		velocity = Vector3(0, velocity.y - 16.0 * dt, 0)
		move_and_slide()
		return

	var w: WeaponState = weapons[cur]
	if w:
		w.tick(dt)
	_threat_t -= dt

	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 0.12
		_perceive()

	var move_dir := Vector3.ZERO
	var speed := RUN_SPEED
	wants_interact = false

	if target and is_instance_valid(target) and target.health.alive and status.can_act():
		_fight(dt, w)
		var d := global_position.distance_to(target.global_position)
		var otype := str(order.get("type", "idle"))
		var tag := str(order.get("tag", ""))
		var pushing := otype in ["plant", "pickup", "defuse", "move"] or tag in ["exec", "retake", "post"] \
			or tag.begins_with("rot_") or tag.begins_with("stage") or tag.begins_with("lurk")
		var hold_dist := 10.0 if stats and stats.has_spike else 20.0
		if pushing and d > hold_dist and not at_goal(1.2):
			# Long-range contact while executing: keep walking toward the goal and shoot on the move.
			move_dir = _follow_path()
			speed = WALK_SPEED
		elif w and w.reloading:
			# Hold still while shooting (accurate), small strafe when reloading.
			move_dir = global_transform.basis.x * (1.0 if int(Time.get_ticks_msec() / 600) % 2 == 0 else -1.0)
			speed = WALK_SPEED
	else:
		target = null
		_seen_t = 0.0
		match str(order.get("type", "idle")):
			"plant", "defuse":
				if at_goal(0.9):
					wants_interact = true
					_face_point(order.get("look", global_position - global_transform.basis.z), dt)
				else:
					move_dir = _follow_path()
			"hold":
				if at_goal(1.0):
					var look: Vector3 = _look_target
					if _last_threat_pos != Vector3.INF and _threat_t > 0.0:
						look = _last_threat_pos
					if look != Vector3.INF:
						_face_point(look, dt)
				else:
					move_dir = _follow_path()
			"move", "pickup":
				move_dir = _follow_path()
			_:
				pass
		if move_dir != Vector3.ZERO and not wants_interact:
			_face_dir(move_dir, dt)
		if w and not w.reloading and w.ammo < int(w.def.get("mag", 1)) * 0.4 and w.reserve > 0:
			w.start_reload()

	if interacting:
		move_dir = Vector3.ZERO

	# Unstick: judged by real progress, not speed (sliding along a wall still has speed).
	if move_dir != Vector3.ZERO and _unstick_t <= 0.0:
		_stuck_t += dt
		if _stuck_t > 1.0:
			var moved := Vector2(global_position.x - _prog_pos.x, global_position.z - _prog_pos.z).length()
			_stuck_t = 0.0
			_prog_pos = global_position
			if moved < 0.8:
				_stuck_count += 1
				_unstick_from_wall(move_dir)
			else:
				_stuck_count = 0
	else:
		if move_dir == Vector3.ZERO:
			_stuck_t = 0.0
			_prog_pos = global_position
	if _unstick_t > 0.0:
		_unstick_t -= dt
		move_dir = (_unstick + move_dir * 0.3).normalized()

	var carry := float(w.def.get("carry_mult", 1.0)) if w else 1.0   # heavy guns (Rhino) slow you a little
	var target_v := move_dir.normalized() * speed * status.speed_mult() * carry
	if move_dir != Vector3.ZERO:
		_last_move = move_dir.normalized()
	# Ease in and out of movement (no instant starts/stops; path corners become curves).
	var cur_hv := Vector3(velocity.x, 0, velocity.z)
	var accel := 24.0 if target_v.length() >= cur_hv.length() else 30.0
	var hv := cur_hv.move_toward(target_v, accel * dt)
	velocity.x = hv.x
	velocity.z = hv.z
	if _dash_t > 0.0:
		_dash_t -= dt
		velocity.x = _dash_vel.x
		velocity.z = _dash_vel.z
	velocity.y = (0.0 if velocity.y < 0.0 else velocity.y) if is_on_floor() and velocity.y <= 0.0 else velocity.y - 16.0 * dt
	if status.has("float"):
		velocity.y = status.float_velocity(global_position.y)   # Enraged Gust: held in the air
	move_and_slide()
	if controller == "ai" and manager and manager.phase == MatchManager.Phase.COMBAT and manager.bots_use_abilities():
		_abil_t -= dt
		if _abil_t <= 0.0:
			_abil_t = 0.5
			BotAbilities.think(self, manager)


var _prog_pos := Vector3.ZERO
var _stuck_count := 0


## Escalating recovery when a bot isn't getting anywhere:
## 1) step away from the wall and re-path, 2) skip the waypoint, 3) give up on the spot.
func _unstick_from_wall(move_dir: Vector3) -> void:
	var away := global_transform.basis.x * (1.0 if rng.randf() < 0.5 else -1.0)
	if is_on_wall():
		var n := get_wall_normal()
		n.y = 0.0
		# Slide along the wall, slightly away from it.
		var along := n.cross(Vector3.UP).normalized()
		if along.dot(move_dir) < 0.0:
			along = -along
		away = (along + n * 0.6).normalized()
	_unstick = away
	_unstick_t = 0.6
	match _stuck_count:
		1:
			_path_goal = Vector3.INF
			set_order(order)
		2:
			_path_i = mini(_path_i + 1, _path.size())
		_:
			# Hold where we are instead of pushing into the wall forever.
			var here := global_position
			order = order.duplicate()
			order["pos"] = here
			_path = PackedVector3Array([here])
			_path_i = 1
			_path_goal = here
			_stuck_count = 0


func _follow_path() -> Vector3:
	while _path_i < _path.size():
		var p := _path[_path_i]
		var flat := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
		if flat.length() < 0.8:
			_path_i += 1
			continue
		return flat.normalized()
	return Vector3.ZERO


var _look_away_t := 0.0
var _look_away_dir := Vector3.ZERO


## Turn away for a moment (e.g. after throwing a flash, so the bot doesn't blind itself).
func look_away(seconds: float, from_dir: Vector3) -> void:
	_look_away_t = seconds
	_look_away_dir = -Vector3(from_dir.x, 0, from_dir.z).normalized()
	rotation.y = atan2(_look_away_dir.x, _look_away_dir.z)


func _face_dir(dir: Vector3, dt: float) -> void:
	if _look_away_t > 0.0:
		_look_away_t -= dt
		dir = _look_away_dir
	if dir.length() < 0.01:
		return
	var want := atan2(dir.x, dir.z)   # model faces +Z
	# Eased turn (fast start, soft finish) capped by the bot's turn speed.
	var eased := lerp_angle(rotation.y, want, 1.0 - exp(-dt * 12.0))
	var cap := deg_to_rad(float(difficulty.get("turn_speed", 360.0))) * dt
	rotation.y = rotate_toward(rotation.y, eased, cap)


func _face_point(p: Vector3, dt: float) -> void:
	_face_dir(Vector3(p.x - global_position.x, 0, p.z - global_position.z), dt)


func facing() -> Vector3:
	return global_transform.basis.z


# --- Perception -------------------------------------------------------------------

func _perceive() -> void:
	var best: Node3D = null
	var best_d := INF
	var eye := eye_position()
	var spot_range := float(difficulty.get("spot_range", 60.0))
	if status.has("blind"):
		target = null      # flashed: can't see anything
		_burst_left = 0
		return
	if status.has("nearsight"):
		spot_range = 5.0
	var foes: Array = manager.enemies_of(team)
	if manager.world:
		foes = foes + manager.world.zombies_hostile_to(team)   # Innate Hunter zombies get shot too
	for e in foes:
		if not e.health.alive or e.get("intangible"):
			continue
		var to: Vector3 = e.global_position - global_position
		var d := to.length()
		if d > spot_range:
			continue
		var in_fov := facing().dot(Vector3(to.x, 0, to.z).normalized()) > FOV_COS
		if not in_fov and d > 6.0 and e != target:
			continue
		if _can_see(eye, e):
			if d < best_d:
				best_d = d
				best = e
	if best != target:
		target = best
		_seen_t = 0.0
		_burst_left = 0
	if target:
		manager.report_spotted(team, target)


func _can_see(eye: Vector3, e: Node3D) -> bool:
	var space := get_world_3d().direct_space_state
	var drop := crouch_drop_of(e)
	for h in [1.62 - drop * 0.95, 1.15 - drop * 0.75]:
		var to := e.global_position + Vector3(0, h, 0)
		var q := PhysicsRayQueryParameters3D.create(eye, to, Ballistics.MASK_WORLD)
		if not space.intersect_ray(q).is_empty():
			continue
		# Smoke and fire walls block sight like a wall does (either end standing inside one counts).
		var sq := PhysicsRayQueryParameters3D.create(eye, to, AbilityWorld.MASK_SMOKE)
		sq.hit_from_inside = true
		if space.intersect_ray(sq).is_empty():
			return true
	return false


func _on_damaged(info: Dictionary) -> void:
	var src: Variant = info.get("from", null)
	if src is Vector3 and _hold_ik and is_instance_valid(_hold_ik):
		_hold_ik.hurt(global_transform.basis.inverse() * (src - global_position))
	if src is Vector3:
		_last_threat_pos = src
		_threat_t = 3.0
	var atk: Variant = info.get("attacker_node", null)
	if atk is Node3D and is_instance_valid(atk) and target == null:
		# Turn toward whoever is shooting us.
		_face_point((atk as Node3D).global_position, 1.0)
		_scan_t = 0.0


func _on_died(info: Dictionary) -> void:
	# Fall away from the shooter: the death animation goes over backwards.
	var by: Variant = info.get("from", null)
	_death_yaw = 0.0
	if by is Vector3:
		var d: Vector3 = global_transform.basis.inverse() * (by - global_position)
		if Vector2(d.x, d.z).length() > 0.5:
			_death_yaw = clampf(atan2(d.x, d.z), -1.9, 1.9)
	if _ally_pin:
		_ally_pin.visible = false
	interacting = false
	wants_interact = false
	target = null
	collision_layer = 0
	for hb in _hitboxes:
		hb.set_deferred("collision_layer", 0)


# --- Combat ----------------------------------------------------------------------

func _fight(dt: float, w: WeaponState) -> void:
	var aim_at: Vector3 = target.global_position + Vector3(0, 1.15 - crouch_drop_of(target) * 0.75, 0)
	_face_point(aim_at, dt)
	_seen_t += dt
	if w == null:
		return
	if w.ammo <= 0:
		if w.reserve > 0:
			w.start_reload()
		elif weapons[1] and cur == 0:
			cur = 1
			_build_gun()
		return
	var to := (aim_at - eye_position())
	var flat_angle := rad_to_deg(facing().angle_to(Vector3(to.x, 0, to.z).normalized()))
	if _seen_t < float(difficulty.get("reaction", 0.45)) or flat_angle > 8.0:
		return
	if _burst_pause > 0.0:
		_burst_pause -= dt
		return
	if not w.can_fire() or status.has("deaf"):
		return   # (deaf: a Stun Grenade disoriented the bot, it can't shoot for a moment)
	if w.burst_pending():
		pass   # a burst rifle finishes the burst it started
	elif w.is_auto():
		if _burst_left <= 0:
			_burst_left = rng.randi_range(3, 6)
		_burst_left -= 1
		if _burst_left <= 0:
			_burst_pause = rng.randf_range(0.18, 0.35)
	elif w.is_burst():
		_burst_pause = 0.0   # a burst rifle's own pause between bursts does the pacing
	else:
		_burst_pause = maxf(0.0, rng.randf_range(0.12, 0.3) - w.fire_interval())
	_shoot(w)


## The body reacts to its own shot (recoil). Also called for shots that arrive over the network.
func show_slash() -> void:
	if _hold_ik and is_instance_valid(_hold_ik):
		_hold_ik.slash()


func show_recoil() -> void:
	if _hold_ik and is_instance_valid(_hold_ik):
		_hold_ik.fire()
		_ready_t = 0.9


func _shoot(w: WeaponState) -> void:
	show_recoil()
	var shot_idx := w.consume_shot()
	w.cooldown /= status.fire_rate_mult()
	var eye := eye_position()
	var head_shot := rng.randf() < float(difficulty.get("headshot", 0.18))
	var drop := crouch_drop_of(target)
	var aim_h := 1.62 - drop * 0.95 if head_shot else 1.15 - drop * 0.75
	var aim_point: Vector3 = target.global_position + Vector3(0, aim_h, 0)
	# Leading a moving target a little.
	if "velocity" in target:
		aim_point += (target.velocity as Vector3) * 0.05
	var dir := (aim_point - eye).normalized()
	var spread := Ballistics.spread_deg(w.def, horizontal_speed(), is_on_floor(), false, false, w.spray, WALK_SPEED, RUN_SPEED) \
		+ status.extra_spread()
	if w.def.has("ammo_from_kit") and kit:
		kit.consume(str(w.def.ammo_from_kit))
	var rec := Ballistics.recoil_offset(w.def, shot_idx, rng) * 0.4   # bots partially control recoil
	dir = dir.rotated(Vector3.UP, deg_to_rad(-rec.x))
	dir = (dir + Vector3(0, deg_to_rad(rec.y), 0)).normalized()
	dir = Ballistics.apply_spread(dir, spread + float(difficulty.get("aim_error", 1.8)), rng)
	var space := get_world_3d().direct_space_state
	var shots := Ballistics.trace_shot(space, eye, dir, 150.0, w.def, GameData.penetration, hitbox_rids(), team)
	var res: Dictionary = shots[0]
	var muzzle := eye + dir * 0.6 + global_transform.basis.x * 0.2 - Vector3(0, 0.3, 0)
	Sfx.play_at("shot_" + str(w.def.get("sound", "rifle")), eye, 0.0)
	Net.broadcast_fx(muzzle, res.position, "shot_" + str(w.def.get("sound", "rifle")))
	for i in shots.size():
		var r: Dictionary = shots[i]
		if i == 0 or i % 3 == 1:
			Effects.tracer(get_parent(), muzzle, r.position)
		for imp in r.impacts:
			Effects.impact(get_parent(), imp.position, imp.normal)
		if r.hitbox == null:
			AbilityWorld.damage_wall(r, DamageModel.damage_for(w.def, "body", r.distance))
	if w.def.get("slot") == "ult" and w.ammo <= 0:
		weapons[2] = _stash_ult
		_stash_ult = null
		cur = 2 if weapons[2] != null else (0 if weapons[0] else 1)
		_build_gun()
	for g in Ballistics.group_hits(w.def, shots):
		var ent: Object = g.entity
		var hr: Dictionary = g.res
		if ent and "health" in ent and ent.health.alive:
			ent.health.take_hit({
				"amount": int(g.amount), "zone": g.zone, "attacker": display_name, "attacker_node": self,
				"weapon": w.def.get("name", ""), "distance": hr.distance, "from": eye,
				"penetrated": bool(g.penetrated),
			})
			Effects.blood_puff(get_parent(), hr.position, hr.normal)



# --- Network-driven bodies ---------------------------------------------------------

## Latest transform from the network (yaw: the direction the model faces, +Z forward).
func net_target(pos: Vector3, yaw: float, crouch: bool, weapon_id: String) -> void:
	if _tp_guard > 0.0 and Time.get_ticks_msec() / 1000.0 < _tp_guard and pos.distance_to(global_position) > 2.0:
		return   # a client still reporting where it was before our teleport
	if _net_pos == Vector3.INF or pos.distance_to(global_position) > 6.0:
		global_position = pos   # first update or teleport (spawn)
	_net_pos = pos
	_net_yaw = yaw
	_net_crouch = crouch
	_sync_crouch()
	if weapon_id != "" and weapon_id != _net_weapon:
		_net_weapon = weapon_id
		_build_gun_model(GameData.weapon(weapon_id))


func _follow_network(dt: float) -> void:
	if _net_pos == Vector3.INF:
		return
	global_position = global_position.lerp(_net_pos, clampf(dt * 15.0, 0.0, 1.0))
	rotation.y = lerp_angle(rotation.y, _net_yaw, clampf(dt * 15.0, 0.0, 1.0))


## Crouched while planting / defusing, or while the network says so.
func _sync_crouch() -> void:
	var want := health.alive and ((interacting and not taking_orb) or _net_crouch)
	if want != crouching:
		set_crouch(want)


## Lowers hitboxes and the model while crouched, matching the human player's crouch.
func set_crouch(on: bool) -> void:
	crouching = on
	var drop := CROUCH_DROP if on else 0.0
	for hb in _hitboxes:
		var cs := hb.get_child(0) as CollisionShape3D
		match hb.zone:
			"head": cs.position.y = 1.66 - drop
			"body": cs.position.y = 1.2 - drop * 0.8
	if _model:
		# Agents have a real crouch animation; only bodies without one are squashed.
		_model.scale.y = 0.72 if on and _anim == null else 1.0


## Client: the host says this body died.
func net_kill() -> void:
	health.alive = false
	_death_t = 0.0
	collision_layer = 0
	for hb in _hitboxes:
		hb.collision_layer = 0



# --- Agents: abilities, animation, reveal -------------------------------------------

func move_direction() -> Vector3:
	if controller != "ai":
		return Vector3(velocity.x, 0, velocity.z).normalized()
	return _last_move


func aim_direction() -> Vector3:
	if controller != "ai":
		return _net_aim
	if target and is_instance_valid(target):
		return ((target.global_position + Vector3(0, 1.2, 0)) - eye_position()).normalized()
	return facing()


var _net_aim := Vector3.FORWARD


func set_net_aim(yaw: float, pitch: float) -> void:
	# yaw is the model-facing yaw (+Z forward), pitch in radians (up positive)
	_net_aim = Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)).normalized()


func apply_impulse(kind: String, vec: Vector3, duration: float) -> void:
	set_meta("move_free_until", Time.get_ticks_msec() + int((duration + 1.5) * 1000.0))
	if controller == "remote":
		Net.send_impulse(stats.peer, kind, vec, duration)
		return
	if kind == "up":
		velocity.y = vec.y
		global_position.y += 0.05
	elif kind == "dash":
		_dash_vel = vec
		_dash_t = duration


func look_direction() -> Vector3:
	if controller != "ai":
		return _net_aim
	return aim_direction()


## Teleport transit: untouchable and unseen (hitboxes, body collision and model off).
func set_intangible(on: bool) -> void:
	intangible = on
	health.invulnerable = on
	collision_layer = 0 if on or not health.alive else 8
	for hb in _hitboxes:
		hb.collision_layer = 0 if on or not health.alive else Ballistics.MASK_HITBOX
	_model.visible = not on
	if _gun:
		_gun.visible = not on
	if _tag:
		_tag.visible = not on and _tag.get_meta("shown", true)
		_ally_pin.visible = _tag.visible


func teleport_to(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO
	_net_pos = p
	_tp_guard = Time.get_ticks_msec() / 1000.0 + 0.6
	if controller == "remote":
		Net.send_impulse(stats.peer, "teleport", p, 0.0)


var _stash_ult: WeaponState = null    # ultimate weapon put aside while the Leech is out


func unequip_ult_weapon() -> void:
	if weapons[2] == null:
		return
	weapons[2] = _stash_ult
	_stash_ult = null
	cur = 2 if weapons[2] != null else (0 if weapons[0] else 1)
	if controller == "remote":
		Net.send_ult_weapon(stats.peer, "")
	_build_gun()


func ult_weapon_id() -> String:
	return str(weapons[2].def.id) if weapons[2] != null else ""


func equip_ult_weapon(id: String) -> void:
	var is_ultimate := str(GameData.weapon(id).get("category", "")) == "Ultimate"
	if weapons[2] != null and not is_ultimate and str(weapons[2].def.get("category", "")) == "Ultimate":
		_stash_ult = weapons[2]
	elif is_ultimate:
		_stash_ult = null
	weapons[2] = WeaponState.new(GameData.weapon(id))
	if weapons[2].def.has("ammo_from_kit") and kit:
		weapons[2].ammo = int(kit.charges.get(str(weapons[2].def.ammo_from_kit), 0))
	cur = 2
	if controller == "remote":
		Net.send_ult_weapon(stats.peer, id)
	_build_gun()


## Client/host: a revived body comes back.
func net_revive() -> void:
	health.alive = true
	health.health = health.max_health
	collision_layer = 8
	for hb in _hitboxes:
		hb.collision_layer = Ballistics.MASK_HITBOX
	_anim_state = ""
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO


var _blind_mask: MeshInstance3D
var _haze: Node3D     # Dread Vision landed: dark purple smoke round the head, so the caster can see it hit


func _update_nearsight_haze() -> void:
	var on: bool = status.has("nearsight") and health.alive and not intangible
	if on and _haze == null:
		_haze = AgentVisuals.nearsight_haze()
		add_child(_haze)
	if _haze:
		_haze.visible = on
var _hold_ik: HoldIK


static func _hold_kind(def: Dictionary) -> String:
	var model := str(def.get("model", ""))
	if def.get("slot", "") == "melee" or "knife" in model:
		return "knife"
	if def.get("slot", "") == "sidearm" or model in ["gun_sidekick", "gun_hush", "gun_hammer"]:
		return "pistol"
	return "rifle"


const BLEND_SECONDS := 0.25    # cross-fade between body animations
var _anim_age := 0.0           # seconds since the current animation started
const WALK_ANIM_SPEED := 3.2     # m/s the walk cycle is matched to (feet don't skate)
const RUN_ANIM_SPEED := 6.0
var _vel_est := Vector3.ZERO
var _twist := 0.0
var _ready_t := 0.0              # just fired: the gun stays up this long
var _death_yaw := 0.0
var _trail := Vector3.ZERO
var _trail_set := Vector3.ZERO


## Playback speed follows ground speed; walking backwards plays the cycle in reverse;
## strafing turns the legs toward the movement while the torso keeps aiming (HoldIK).
func _update_gait(dt: float) -> void:
	var v := _vel_est
	var spd := Vector2(v.x, v.z).length()
	var fwd_dir := global_transform.basis.z
	var right_dir := -global_transform.basis.x
	var fwd := v.dot(fwd_dir)
	var side := v.dot(right_dir)
	var scale := 1.0
	var target_twist := 0.0
	if _anim_state == "walk" or _anim_state == "run" or (_anim_state == "crouch" and spd > 0.4):
		var ref := RUN_ANIM_SPEED if _anim_state == "run" else WALK_ANIM_SPEED
		scale = clampf(spd / ref, 0.6, 1.5)
		if fwd < -0.35 * spd:
			scale = -scale                     # backpedal
		target_twist = clampf(atan2(side, absf(fwd) + 0.001) * (1.0 if fwd >= -0.35 * spd else -1.0), -0.75, 0.75)
	elif _anim_state == "crouch":
		# Hold still when not moving, but only after the blend into the crouch has finished:
		# a paused player never finishes a cross-fade, which would leave the body standing.
		scale = 0.0 if spd < 0.2 and _anim_age > BLEND_SECONDS + 0.15 else 1.0
	_anim_age += dt
	_anim.speed_scale = lerpf(_anim.speed_scale, scale, clampf(dt * 8.0, 0.0, 1.0)) if signf(_anim.speed_scale) == signf(scale) else scale
	_twist = lerpf(_twist, target_twist if health.alive else 0.0, clampf(dt * 7.0, 0.0, 1.0))
	if _model and health.alive:
		_model.rotation.y = _twist
	if _hold_ik and is_instance_valid(_hold_ik):
		_hold_ik.torso_twist = -_twist
		# Running and not fighting: the gun comes down across the body. It is back up before a shot.
		_ready_t = maxf(_ready_t - dt, 0.0)
		var lowered := _anim_state == "run" and _ready_t <= 0.0 and target == null
		_hold_ik.carry = move_toward(_hold_ik.carry, 1.0 if lowered else 0.0, dt * (4.0 if lowered else 9.0))
		if _anim_state == "run" and _anim.current_animation_length > 0.0:
			_hold_ik.stride = TAU * _anim.current_animation_position / _anim.current_animation_length
		# Lean into the movement, look and aim up and down.
		var k := clampf(dt * 8.0, 0.0, 1.0)
		var want_lean := Vector2(clampf(side / 6.75, -1.0, 1.0) * 0.045, clampf(fwd / 6.75, -1.0, 1.0) * 0.05)
		_hold_ik.lean = _hold_ik.lean.lerp(want_lean, k)
		var look := look_direction()
		_hold_ik.aim_pitch = lerpf(_hold_ik.aim_pitch, clampf(asin(clampf(look.y, -1.0, 1.0)), -0.6, 0.6), clampf(dt * 12.0, 0.0, 1.0))
	if _model and not health.alive and absf(_death_yaw) > 0.01:
		_model.rotation.y = lerp_angle(_model.rotation.y, _death_yaw, clampf(dt * 9.0, 0.0, 1.0))
	# Coat tails and loose cloth stream behind (shaders/agent_body.gdshader).
	var local_v := _model.global_transform.basis.inverse() * v if _model else Vector3.ZERO
	_trail = _trail.lerp(Vector3(-local_v.x, 0.35 * minf(spd, 7.0), -local_v.z).limit_length(7.0) * 0.02, clampf(dt * 5.0, 0.0, 1.0))
	if _trail.distance_to(_trail_set) > 0.006 and _model and Settings.quality >= 1:
		_trail_set = _trail
		for q in _model.find_children("AgentBody*", "MeshInstance3D", true, false):
			(q as MeshInstance3D).set_instance_shader_parameter("trail", _trail)


## The enemy outline: only on living enemies, and never through smoke or fire walls.
## (Walls and cover hide it on their own: it is drawn with the same depth test as the body.)
func _update_outline() -> void:
	var want: Material = null
	if is_enemy and health.alive and not intangible and _model != null:
		want = AgentVisuals.outline_material(Settings.enemy_outline)
		if want != null and _vision_blocked():
			want = null
	if want != _outline_on:
		_outline_on = want
		AgentVisuals.set_outline(_model, want)


## True if smoke or another vision blocker is between the camera and this body. The outline is
## much brighter than the body, so it would otherwise glint through a 96% opaque smoke.
func _vision_blocked() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	var drop := CROUCH_DROP if crouching else 0.0
	var space := get_world_3d().direct_space_state
	for h in [1.62 - drop * 0.95, 1.1 - drop * 0.75]:
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, global_position + Vector3(0, h, 0), AbilityWorld.MASK_SMOKE)
		q.hit_from_inside = true      # either end standing inside a smoke counts too
		if not space.intersect_ray(q).is_empty():
			return true
	return false


func _update_anim(dt: float) -> void:
	if _hold_ik and is_instance_valid(_hold_ik):
		# Hands on the gun while alive; when dead the arms follow the death animation.
		_hold_ik.influence = 1.0 if health.alive else 0.0
	# Flashed: the face shows yellow for as long as the blind lasts.
	AgentVisuals.update_blind_mask(_model, _blind_mask, status.has("blind") and health.alive and not intangible)
	_update_nearsight_haze()
	_update_outline()
	# Estimate speed from movement (works for AI, remote and puppet bodies).
	var moved := Vector2(global_position.x - _prev_pos.x, global_position.z - _prev_pos.z).length()
	_prev_pos = global_position
	_speed_est = lerpf(_speed_est, moved / maxf(dt, 0.001), clampf(dt * 10.0, 0.0, 1.0))
	var step := global_position - _prev_pos_v
	_prev_pos_v = global_position
	if step.length() < 3.0:    # ignore teleports
		_vel_est = _vel_est.lerp(Vector3(step.x, 0, step.z) / maxf(dt, 0.001), clampf(dt * 10.0, 0.0, 1.0))
	if manager:
		_reveal.visible = health.alive and stats != null and manager.is_spotted(stats) \
			and stats.team != manager.viewer_team()
	if _anim == null:
		return
	var want := "idle"
	if not health.alive:
		want = "death"
	elif crouching:
		want = "crouch"
	elif _speed_est > 4.2:
		want = "run"
	elif _speed_est > 0.6:
		want = "walk"
	# Hysteresis so idle/walk/run don't flicker at the thresholds (walk 3.8 m/s, run 6.75 m/s).
	if health.alive and not crouching:
		var sp := _speed_est
		match _anim_state:
			"run": want = "run" if sp > 4.4 else ("walk" if sp > 0.35 else "idle")
			"walk": want = "run" if sp > 5.0 else ("walk" if sp > 0.35 else "idle")
			_: want = "run" if sp > 5.0 else ("walk" if sp > 0.7 else "idle")
	if want != _anim_state:
		_anim_state = want
		_anim_age = 0.0
		_anim.play(want, BLEND_SECONDS)
	_update_gait(dt)
	_update_skeleton_lod(dt)
