class_name Player
extends CharacterBody3D
## First-person player: movement, crouch, jump, look, hitboxes, health, death and respawn.

var health: HealthComponent
var head: Node3D
var recoil_pivot: Node3D
var camera: Camera3D
var weapons: WeaponController
var display_name := "You"
var armor_kind := "heavy"
var spawn_transform := Transform3D.IDENTITY
# Match mode (Milestone 2)
var team := -1
var stats: CombatantStats = null
var match_mode := false
var interacting := false         # set by MatchManager while planting/defusing (or taking an ultimate orb)
var taking_orb := false          # interacting at an ultimate orb: you stand still but don't crouch
var height_limit := INF          # Training's height barrier: feet can't rise above this
var wants_interact := false
# Agents (Milestone 4)
var agent_id := ""
var kit: AbilityKit = null
var status: StatusEffects
var drone: Node3D = null         # active Recon Drone (camera follows it)
var _dash_t := 0.0
var _dash_vel := Vector3.ZERO

var crouched := false
var _crouch_t := 0.0
var _collider: CollisionShape3D
var _capsule: CapsuleShape3D
var _pitch := 0.0
var _was_on_floor := true
var _step_accum := 0.0
var _respawn_left := 0.0
var _hitboxes: Array[Hitbox] = []

const BASE_FOV := 70.0   # vertical FOV, ~103 deg horizontal on 16:9
## The view is tilted down a little so the aim point (and crosshair) sits above the
## middle of the screen, clear of the gun. Bullets still go exactly where the crosshair is.
const AIM_RAISE_MAX := 10.0   # the Settings slider goes from 0 (centre) to this
var _aim_raise := 3.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	floor_snap_length = 0.3
	floor_max_angle = deg_to_rad(46)

	_capsule = CapsuleShape3D.new()
	_capsule.radius = GameData.p("radius", 0.38)
	_capsule.height = GameData.p("height", 1.85)
	_collider = CollisionShape3D.new()
	_collider.shape = _capsule
	_collider.position.y = _capsule.height * 0.5
	add_child(_collider)

	head = Node3D.new()
	head.name = "Head"
	head.position.y = GameData.p("eye_height", 1.62)
	add_child(head)
	recoil_pivot = Node3D.new()
	recoil_pivot.name = "RecoilPivot"
	head.add_child(recoil_pivot)
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = BASE_FOV
	camera.near = 0.03
	camera.far = 400.0
	camera.current = true
	recoil_pivot.add_child(camera)

	health = HealthComponent.new()
	health.name = "Health"
	health.max_health = int(GameData.p("max_health", 100))
	add_child(health)
	health.died.connect(_on_died)
	health.damaged.connect(func(info): Events.player_damaged.emit(info))
	status = StatusEffects.new()
	status.name = "Status"
	status.body = self
	status.authority = not Net.is_client()
	add_child(status)

	_build_hitboxes()

	weapons = WeaponController.new()
	weapons.name = "Weapons"
	camera.add_child(weapons)
	weapons.setup(self)

	spawn_transform = global_transform
	health.reset(GameData.armor_value(armor_kind))


func _build_hitboxes() -> void:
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


func hitbox_rids() -> Array[RID]:
	var out: Array[RID] = [get_rid()]
	for hb in _hitboxes:
		out.append(hb.get_rid())
	return out


const RUNNING_FROM := 4.8     # walking tops out at 3.8 m/s (4.4 with a boost), running is 6.75
const RUNNING_TO := 9.5       # anything faster is a dash, not footsteps


## The one rule for "is this running": feet on the ground, standing, and faster than a walk.
static func running_pace(speed: float, grounded: bool, low: bool) -> bool:
	return grounded and not low and speed >= RUNNING_FROM and speed <= RUNNING_TO


func is_running() -> bool:
	return health.alive and running_pace(horizontal_speed(), is_on_floor(), crouched)


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func eye_position() -> Vector3:
	return head.global_position


func aim_basis() -> Basis:
	# Aim direction without the visual recoil punch.
	return head.global_transform.basis


func _physics_process(dt: float) -> void:
	if not health.alive:
		_process_dead(dt)
		return

	wants_interact = PlayerInput.interact_held

	# --- Look ---------------------------------------------------------------
	var look := PlayerInput.consume_look()
	if Settings.use_touch_ui():
		look *= _assist_factor()
		if Settings.gyro_ads and PlayerInput.ads_active:
			var g := Input.get_gyroscope()   # rad/s, already in screen orientation on Android
			look += Vector2(-g.y, -g.x) * rad_to_deg(dt) * Settings.gyro_sens
	rotate_y(deg_to_rad(-look.x))
	_pitch = clampf(_pitch - look.y, -88.0, 88.0)
	head.rotation_degrees.x = _pitch

	# --- Crouch -------------------------------------------------------------
	# Planting or defusing the Core is done crouched; you stand back up when it ends.
	var want_crouch := PlayerInput.crouch_held or (interacting and not taking_orb)
	if not want_crouch and crouched and not _can_stand():
		want_crouch = true
	crouched = want_crouch
	_crouch_t = move_toward(_crouch_t, 1.0 if crouched else 0.0, dt * 7.0)
	var stand_h := GameData.p("height", 1.85)
	var crouch_h := GameData.p("crouch_height", 1.3)
	_capsule.height = lerpf(stand_h, crouch_h, _crouch_t)
	_collider.position.y = _capsule.height * 0.5
	head.position.y = lerpf(GameData.p("eye_height", 1.62), GameData.p("crouch_eye_height", 1.1), _crouch_t)
	_update_hitbox_heights()

	# --- Move ---------------------------------------------------------------
	var flying_drone := drone != null and is_instance_valid(drone)
	var input := PlayerInput.move if not (interacting or flying_drone) else Vector2.ZERO
	var mag := clampf(input.length(), 0.0, 1.0)
	var wish := (transform.basis * Vector3(input.x, 0.0, -input.y))
	wish.y = 0.0
	if wish.length() > 0.001:
		wish = wish.normalized()

	var walking := PlayerInput.walk_held or (mag > 0.05 and mag < 0.6 and Settings.use_touch_ui())
	var target_speed := GameData.p("run_speed", 6.75)
	if crouched:
		target_speed = GameData.p("crouch_speed", 2.6)
	elif walking:
		target_speed = GameData.p("walk_speed", 3.8)
	target_speed *= weapons.move_multiplier() * status.speed_mult()

	var on_floor := is_on_floor()
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var target := wish * target_speed * (1.0 if mag > 0.05 else 0.0)
	if on_floor:
		var rate := GameData.p("accel_ground", 70.0) if target.length() > hv.length() else GameData.p("decel_ground", 55.0)
		hv = hv.move_toward(target, rate * dt)
	else:
		hv = hv.move_toward(target, GameData.p("accel_air", 9.0) * dt) if mag > 0.05 else hv
		velocity.y -= GameData.p("gravity", 16.0) * dt

	if on_floor and PlayerInput.consume_jump() and not crouched and status.can_act():
		velocity.y = GameData.p("jump_velocity", 4.8)
		Sfx.play("jump", -6.0)
	else:
		PlayerInput.jump_requested = false

	velocity.x = hv.x
	velocity.z = hv.z
	if _dash_t > 0.0:
		_dash_t -= dt
		velocity.x = _dash_vel.x
		velocity.z = _dash_vel.z
	if status.has("float"):
		velocity.y = status.float_velocity(global_position.y)   # Enraged Gust: held in the air
	if velocity.y > 0.0 and global_position.y + velocity.y * dt > height_limit:
		velocity.y = maxf(height_limit - global_position.y, 0.0) / dt   # stop exactly at the barrier
	move_and_slide()

	# Landing + footsteps (running is audible, walking/crouching is silent).
	if is_on_floor() and not _was_on_floor:
		Sfx.play("land", -4.0)
		weapons.add_landing_dip()
	_was_on_floor = is_on_floor()
	if is_on_floor() and not crouched and not walking and horizontal_speed() > 4.5:
		_step_accum += horizontal_speed() * dt
		if _step_accum > 2.3:
			_step_accum = 0.0
			Footsteps.play_self(global_position)

	weapons.tick(dt)

	if global_position.y < -30.0 and not Net.is_client():
		health.take_hit({"amount": 999, "zone": "body", "attacker": "World", "weapon": "Fall"})


func _update_hitbox_heights() -> void:
	var drop := (GameData.p("height", 1.85) - _capsule.height)
	for hb in _hitboxes:
		var cs := hb.get_child(0) as CollisionShape3D
		match hb.zone:
			"head": cs.position.y = 1.66 - drop
			"body": cs.position.y = 1.2 - drop * 0.8


func _can_stand() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CapsuleShape3D.new()
	s.radius = _capsule.radius * 0.95
	s.height = GameData.p("height", 1.85)
	q.shape = s
	q.transform = Transform3D(Basis(), global_position + Vector3(0, s.height * 0.5 + 0.05, 0))
	q.collision_mask = 1
	q.exclude = [get_rid()]
	return space.intersect_shape(q, 1).is_empty()


# --- Death & respawn ----------------------------------------------------------

func _on_died(info: Dictionary) -> void:
	_respawn_left = GameData.p("respawn_time", 3.0)
	weapons.on_owner_died()
	interacting = false
	for hb in _hitboxes:
		hb.set_deferred("monitorable", false)
		hb.set_deferred("collision_layer", 0)
	Events.player_died.emit(info)
	Sfx.play("death", -2.0)
	if match_mode:
		return   # MatchManager handles kill feed, spectating and the next round
	Events.kill.emit({
		"attacker": info.get("attacker", "?"), "victim": display_name,
		"weapon": info.get("weapon", ""), "headshot": info.get("headshot", false),
		"victim_is_player": true,
	})


func _process_dead(dt: float) -> void:
	# Camera slumps to the floor.
	head.position.y = move_toward(head.position.y, 0.35, dt * 2.5)
	head.rotation_degrees.z = move_toward(head.rotation_degrees.z, 25.0, dt * 40.0)
	velocity.x = move_toward(velocity.x, 0, dt * 20)
	velocity.z = move_toward(velocity.z, 0, dt * 20)
	velocity.y -= GameData.p("gravity", 16.0) * dt
	move_and_slide()
	if match_mode:
		return
	_respawn_left -= dt
	if _respawn_left <= 0.0:
		respawn()


func respawn_seconds_left() -> float:
	return maxf(_respawn_left, 0.0)


func respawn() -> void:
	global_transform = spawn_transform
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation_degrees = Vector3.ZERO
	head.position.y = GameData.p("eye_height", 1.62)
	for hb in _hitboxes:
		hb.monitorable = true
		hb.collision_layer = Ballistics.MASK_HITBOX
	health.reset(GameData.armor_value(armor_kind))
	weapons.refill_all()
	PlayerInput.reset()


func set_armor_kind(kind: String) -> void:
	armor_kind = kind
	health.reset(GameData.armor_value(armor_kind))


## Called by MatchManager at the start of every round.
func match_spawn(xform: Transform3D, primary: String, sidearm: String, armor: int) -> void:
	global_transform = xform
	spawn_transform = xform
	velocity = Vector3.ZERO
	_pitch = 0.0
	head.rotation_degrees = Vector3.ZERO
	head.position.y = GameData.p("eye_height", 1.62)
	crouched = false
	interacting = false
	for hb in _hitboxes:
		hb.monitorable = true
		hb.collision_layer = Ballistics.MASK_HITBOX
	health.reset(armor)
	weapons.set_loadout(primary, sidearm)
	PlayerInput.reset()
	camera.current = true


func loadout() -> Dictionary:
	return weapons.loadout()


func primary_ammo() -> Array:
	var g: WeaponState = weapons.slots[0]
	return [g.ammo, g.reserve] if g else []


func drop_primary() -> String:
	return weapons.drop_primary()



func on_floor() -> bool:
	return is_on_floor()


func current_weapon_id() -> String:
	var st := weapons.state()
	return st.def["id"] if st else ""



# --- Agents & abilities -------------------------------------------------------------

func set_agent(id: String, training := false) -> void:
	agent_id = id
	kit = AbilityKit.new(GameData.agent(id))
	if training:
		kit.fill_for_training()
	weapons.set_agent(GameData.agent(id))


## Horizontal direction the player is trying to move (world space), for dashes.
func move_direction() -> Vector3:
	var input := PlayerInput.move
	var wish := transform.basis * Vector3(input.x, 0.0, -input.y)
	wish.y = 0.0
	return wish


## Aim assist (phones): your swipe slows down while the crosshair is over an enemy you can see,
## so it is easier to stay on target. Never moves the crosshair by itself.
func _assist_factor() -> float:
	if Settings.aim_assist <= 0:
		return 1.0
	var eye := eye_position()
	var fwd := aim_direction()
	var cone := 3.0 if Settings.aim_assist == 1 else 5.0
	for t in get_tree().get_nodes_in_group("assist_targets"):
		if t == self or not is_instance_valid(t) or not (t is Node3D):
			continue
		if "health" in t and t.health != null and not t.health.alive:
			continue
		if "team" in t and int(t.team) >= 0 and int(t.team) == team:
			continue
		var to: Vector3 = (t as Node3D).global_position + Vector3(0, 1.25, 0) - eye
		var d := to.length()
		if d < 2.0 or d > 70.0:
			continue
		if rad_to_deg(fwd.angle_to(to / d)) > cone * (1.0 + 6.0 / d):
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, eye + to, 1)
		if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		return 0.62 if Settings.aim_assist == 1 else 0.42
	return 1.0


func aim_direction() -> Vector3:
	return -head.global_transform.basis.z


func look_direction() -> Vector3:
	return aim_direction()


var intangible := false

## Teleport transit: hits pass through and the body can't be touched.
func set_intangible(on: bool) -> void:
	intangible = on
	health.invulnerable = on
	collision_layer = 0 if on else 2
	for hb in _hitboxes:
		hb.collision_layer = 0 if on or not health.alive else Ballistics.MASK_HITBOX


func teleport_to(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO


func unequip_ult_weapon() -> void:
	weapons.unequip_ult()


func ult_weapon_id() -> String:
	return weapons.ult_weapon_id()


## kind "up": vertical launch; "dash": horizontal burst for `duration` seconds.
func apply_impulse(kind: String, vec: Vector3, duration: float) -> void:
	if kind == "up":
		velocity.y = vec.y
	elif kind == "dash":
		_dash_vel = vec
		_dash_t = duration
	elif kind == "teleport":
		teleport_to(vec)


func equip_ult_weapon(id: String) -> void:
	if id == "":
		weapons.unequip_ult()
	else:
		weapons.equip_ult(id)


func _process(dt: float) -> void:
	_update_deaf()
	# Aiming down sights centres the aim again (scopes and sights are in the middle).
	# Same view tilt hip-fire and aiming down sights: scoping in never moves the picture, and the
	# sight lands exactly where the crosshair was (the HUD draws sights on the real aim point).
	# When the view zooms in (ADS), the tilt shrinks with the field of view so the crosshair keeps
	# the same pixel position and the picture zooms around it, on every screen shape.
	var base := deg_to_rad(clampf(Settings.crosshair_height, 0.0, AIM_RAISE_MAX))
	var k := tan(deg_to_rad(camera.fov) * 0.5) / tan(deg_to_rad(BASE_FOV) * 0.5)
	_aim_raise = rad_to_deg(atan(tan(base) * k))
	_update_drone_camera()


## Stun Grenade: your game audio goes silent while you're deafened.
func _update_deaf() -> void:
	var bus := AudioServer.get_bus_index("Master")
	var want := health.alive and status.has("deaf")
	if AudioServer.is_bus_mute(bus) != want:
		AudioServer.set_bus_mute(bus, want)


func _exit_tree() -> void:
	AudioServer.set_bus_mute(AudioServer.get_bus_index("Master"), false)


func _update_drone_camera() -> void:
	if drone != null and is_instance_valid(drone):
		camera.global_transform = drone.global_transform
		if drone.has_method("pilot_view"):
			drone.pilot_view()
		return
	drone = null
	var xf := Transform3D(Basis(Vector3.RIGHT, -deg_to_rad(_aim_raise)), Vector3.ZERO)
	if status.has("concuss"):
		# Dazed: the view sways and bobs.
		var tt := Time.get_ticks_msec() / 1000.0
		var k := clampf(status.time_left("concuss"), 0.0, 1.0)
		xf = Transform3D(Basis(Vector3.FORWARD, sin(tt * 6.0) * 0.05 * k)
			.rotated(Vector3.RIGHT, sin(tt * 4.3) * 0.02 * k), Vector3(0, sin(tt * 8.0) * 0.02 * k, 0)) * xf
	camera.transform = xf


## Degrees between the middle of the picture and the line your bullets take.
func aim_raise() -> float:
	return _aim_raise


## Screen position of the real aim point (where bullets go), for the crosshair.
## `offset` (yaw right +, pitch up +, degrees) moves it the same way recoil moves a bullet.
func aim_screen_point(offset := Vector2.ZERO) -> Vector2:
	var basis_now := aim_basis()
	var dir := (-basis_now.z).rotated(basis_now.x, deg_to_rad(offset.y)).rotated(Vector3.UP, deg_to_rad(-offset.x))
	var p := eye_position() + dir * 50.0
	if camera.is_position_behind(p):
		return get_viewport().get_visible_rect().size * 0.5
	return camera.unproject_position(p)
