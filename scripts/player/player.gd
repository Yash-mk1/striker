class_name Player
extends CharacterBody3D
## First-person player: movement, crouch, jump, look, hitboxes, health, death and respawn.

signal state_changed

var health: HealthComponent
var head: Node3D
var recoil_pivot: Node3D
var camera: Camera3D
var weapons: WeaponController
var display_name := "You"
var armor_kind := "heavy"
var spawn_transform := Transform3D.IDENTITY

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

	_build_hitboxes()

	weapons = WeaponController.new()
	weapons.name = "Weapons"
	camera.add_child(weapons)
	weapons.setup(self)

	spawn_transform = global_transform
	health.reset(GameData.armor_value(armor_kind))


func _build_hitboxes() -> void:
	var head_shape := SphereShape3D.new()
	head_shape.radius = 0.15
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


func horizontal_speed() -> float:
	return Vector2(velocity.x, velocity.z).length()


func eye_position() -> Vector3:
	return camera.global_position


func aim_basis() -> Basis:
	# Aim direction without the visual recoil punch.
	return head.global_transform.basis


func _physics_process(dt: float) -> void:
	if not health.alive:
		_process_dead(dt)
		return

	# --- Look ---------------------------------------------------------------
	var look := PlayerInput.consume_look()
	rotate_y(deg_to_rad(-look.x))
	_pitch = clampf(_pitch - look.y, -88.0, 88.0)
	head.rotation_degrees.x = _pitch

	# --- Crouch -------------------------------------------------------------
	var want_crouch := PlayerInput.crouch_held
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
	var input := PlayerInput.move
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
	target_speed *= weapons.move_multiplier()

	var on_floor := is_on_floor()
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var target := wish * target_speed * (1.0 if mag > 0.05 else 0.0)
	if on_floor:
		var rate := GameData.p("accel_ground", 70.0) if target.length() > hv.length() else GameData.p("decel_ground", 55.0)
		hv = hv.move_toward(target, rate * dt)
	else:
		hv = hv.move_toward(target, GameData.p("accel_air", 9.0) * dt) if mag > 0.05 else hv
		velocity.y -= GameData.p("gravity", 16.0) * dt

	if on_floor and PlayerInput.consume_jump() and not crouched:
		velocity.y = GameData.p("jump_velocity", 4.8)
		Sfx.play("jump", -6.0)
	else:
		PlayerInput.jump_requested = false

	velocity.x = hv.x
	velocity.z = hv.z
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
			Sfx.play("step", -9.0)

	weapons.tick(dt)

	if global_position.y < -30.0:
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
	for hb in _hitboxes:
		hb.set_deferred("monitorable", false)
		hb.set_deferred("collision_layer", 0)
	Events.player_died.emit(info)
	Events.kill.emit({
		"attacker": info.get("attacker", "?"), "victim": display_name,
		"weapon": info.get("weapon", ""), "headshot": info.get("headshot", false),
		"victim_is_player": true,
	})
	Sfx.play("death", -2.0)


func _process_dead(dt: float) -> void:
	# Camera slumps to the floor.
	head.position.y = move_toward(head.position.y, 0.35, dt * 2.5)
	head.rotation_degrees.z = move_toward(head.rotation_degrees.z, 25.0, dt * 40.0)
	velocity.x = move_toward(velocity.x, 0, dt * 20)
	velocity.z = move_toward(velocity.z, 0, dt * 20)
	velocity.y -= GameData.p("gravity", 16.0) * dt
	move_and_slide()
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
	Events.player_respawned.emit()


func set_armor_kind(kind: String) -> void:
	armor_kind = kind
	health.reset(GameData.armor_value(armor_kind))
