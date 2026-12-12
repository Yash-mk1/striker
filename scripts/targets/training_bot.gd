class_name TrainingBot
extends CharacterBody3D
## Practice-range target with head/body/leg hitboxes, armor, floating damage
## numbers, optional strafing, death animation and auto-respawn.
## Set `shoots_back = true` to make it a duel bot that fires at the player.

enum Mode { STATIONARY, STRAFE }

@export var mode: Mode = Mode.STATIONARY
@export var strafe_width: float = 3.0
@export var strafe_speed: float = 3.8
@export var bot_name: String = "Training Bot"
@export var armor_kind: String = "none"
@export var respawn_delay: float = 1.6
@export var shoots_back: bool = false
@export var bot_weapon: String = "sidekick"
@export var reaction_time: float = 0.55
@export var aim_error_deg: float = 2.2
@export var engage_range: float = 35.0

var health: HealthComponent
var status: StatusEffects
var team := -1
var target: Player = null
var _reveal: MeshInstance3D
var active := true

var _model: Node3D
var _numbers: Node3D
var _hitboxes: Array[Hitbox] = []
var _origin: Vector3
var _dir := 1.0
var _strafe_timer := 0.0
var _respawn_left := 0.0
var _death_t := 0.0
var _weapon: WeaponState
var _seen_for := 0.0
var _rng := RandomNumberGenerator.new()
var _combo_damage := 0
var _combo_label: Label3D
var _combo_timer := 0.0


func _ready() -> void:
	add_to_group("assist_targets")
	collision_layer = 8
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.85
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position.y = 0.925
	add_child(cs)

	_model = ModelFactory.load_scene("res://models/characters/training_bot.glb")
	if _model == null:
		_model = _fallback_model()
	add_child(_model)
	_tint_model()
	_blind_mask = AgentVisuals.add_blind_mask(_model, 1.67)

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
	health.reset(GameData.armor_value(armor_kind))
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
	_reveal.material_override = rmat
	_reveal.rotation_degrees.z = 180
	_reveal.position.y = 2.25
	_reveal.visible = false
	_reveal.ignore_occlusion_culling = true
	add_child(_reveal)

	_numbers = Node3D.new()
	add_child(_numbers)
	_combo_label = Label3D.new()
	_combo_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_combo_label.no_depth_test = true
	_combo_label.font_size = 40
	_combo_label.outline_size = 10
	_combo_label.position = Vector3(0, 2.35, 0)
	_combo_label.modulate = Color(1, 1, 1, 0)
	add_child(_combo_label)

	_origin = global_position
	_rng.randomize()
	if shoots_back:
		_weapon = WeaponState.new(GameData.weapon(bot_weapon))


func set_armor(kind: String) -> void:
	armor_kind = kind
	if health.alive:
		health.reset(GameData.armor_value(kind))
	_tint_model()


var _blind_mask: MeshInstance3D


func _physics_process(dt: float) -> void:
	_reveal.visible = health.alive and status.has("revealed")
	AgentVisuals.update_blind_mask(_model, _blind_mask, status.has("blind") and health.alive)
	_combo_timer -= dt
	if _combo_timer <= 0.0 and _combo_label.modulate.a > 0.0:
		_combo_label.modulate.a = move_toward(_combo_label.modulate.a, 0.0, dt * 3.0)
		if _combo_label.modulate.a <= 0.0:
			_combo_damage = 0

	if not health.alive:
		_death_t = minf(_death_t + dt * 3.0, 1.0)
		_model.rotation.x = lerpf(0.0, -PI * 0.5, ease(_death_t, 0.4))
		_model.position.y = lerpf(0.0, 0.15, _death_t)
		_respawn_left -= dt
		if _respawn_left <= 0.0:
			_respawn()
		return

	if not active:
		return

	if mode == Mode.STRAFE:
		_strafe_timer -= dt
		if _strafe_timer <= 0.0:
			_strafe_timer = _rng.randf_range(0.35, 1.1)
			_dir = -_dir if _rng.randf() < 0.8 else _dir
		var axis := global_transform.basis.x
		var offset := (global_position - _origin).dot(axis)
		if absf(offset) > strafe_width:
			_dir = -signf(offset)
		var vel := axis * _dir * strafe_speed * status.speed_mult()
		velocity.x = vel.x
		velocity.z = vel.z
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	velocity.y -= 16.0 * dt
	move_and_slide()

	if shoots_back and target and target.health.alive and not status.has("blind") and status.can_act():
		_combat(dt)


func _combat(dt: float) -> void:
	if _weapon == null:
		_weapon = WeaponState.new(GameData.weapon(bot_weapon))
	_weapon.tick(dt)
	var eye := global_position + Vector3(0, 1.6, 0)
	var aim_point := target.global_position + Vector3(0, 1.25, 0)
	var dist := eye.distance_to(aim_point)
	if dist > engage_range or not _has_line_of_sight(eye, aim_point):
		_seen_for = 0.0
		return
	# Face the player.
	var flat := Vector3(aim_point.x, global_position.y, aim_point.z)
	if flat.distance_to(global_position) > 0.1:
		look_at(flat, Vector3.UP)
		rotate_y(PI)  # model faces +Z
	_seen_for += dt
	if _seen_for < reaction_time:
		return
	if _weapon.ammo <= 0:
		_weapon.start_reload()
		return
	if not _weapon.can_fire():
		return
	_weapon.consume_shot()
	# Bots aim at the body with some error; occasionally at the head.
	if _rng.randf() < 0.2:
		aim_point = target.global_position + Vector3(0, 1.62, 0)
	var dir := Ballistics.apply_spread((aim_point - eye).normalized(), aim_error_deg + status.extra_spread(), _rng)
	var space := get_world_3d().direct_space_state
	var excl: Array[RID] = [get_rid()]
	for hb in _hitboxes:
		excl.append(hb.get_rid())
	var res := Ballistics.trace(space, eye, dir, 120.0, _weapon.def.get("penetration", "low"), GameData.penetration, excl)
	Sfx.play_at("shot_" + str(_weapon.def.get("sound", "pistol")), eye, 0.0)
	Effects.tracer(get_parent(), eye + dir * 0.5, res.position)
	for imp in res.impacts:
		Effects.impact(get_parent(), imp.position, imp.normal)
	if res.hitbox and res.hitbox.entity == target:
		var dmg := int(round(DamageModel.damage_for(_weapon.def, res.hitbox.zone, res.distance) * float(res.damage_mult)))
		target.health.take_hit({"amount": dmg, "zone": res.hitbox.zone, "attacker": bot_name,
			"weapon": _weapon.def.get("name", ""), "distance": res.distance, "from": eye})


func eye_position() -> Vector3:
	return global_position + Vector3(0, 1.6, 0)


## Where the dummy is looking (its model faces +Z).
func look_direction() -> Vector3:
	return global_transform.basis.z


func apply_impulse(kind: String, vec: Vector3, _duration: float) -> void:
	if kind == "up":
		velocity.y = vec.y
		global_position.y += 0.05


func _has_line_of_sight(from: Vector3, to: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(from, to, Ballistics.MASK_WORLD)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _on_damaged(info: Dictionary) -> void:
	var total := int(info.get("health_dealt", 0)) + int(info.get("armor_dealt", 0))
	_spawn_number(total, info.get("zone", "body"), info.get("lethal", false))
	_combo_damage += total
	_combo_timer = 1.5
	_combo_label.text = "%d" % _combo_damage
	_combo_label.modulate = Color(1, 1, 1, 0.9)


func _spawn_number(amount: int, zone: String, lethal: bool) -> void:
	var l := Label3D.new()
	l.text = str(amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 56 if zone == "head" else 44
	l.outline_size = 12
	l.modulate = Color(1.0, 0.82, 0.2) if zone == "head" else (Color(1, 0.35, 0.3) if lethal else Color.WHITE)
	l.position = Vector3(_rng.randf_range(-0.3, 0.3), 1.9, 0)
	_numbers.add_child(l)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", 2.6, 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.2)
	tw.chain().tween_callback(l.queue_free)


func _on_died(info: Dictionary) -> void:
	_respawn_left = respawn_delay
	_death_t = 0.0
	for hb in _hitboxes:
		hb.set_deferred("collision_layer", 0)
	Sfx.play_at("bot_down", global_position + Vector3(0, 1, 0), -2.0)
	Events.kill.emit({
		"attacker": info.get("attacker", "?"), "victim": bot_name, "weapon": info.get("weapon", ""),
		"headshot": info.get("headshot", false), "penetrated": info.get("penetrated", false),
		"attacker_is_player": true,   # only the player shoots training bots
	})


func _respawn() -> void:
	_model.rotation = Vector3.ZERO
	_model.position = Vector3.ZERO
	global_position = _origin
	velocity = Vector3.ZERO
	for hb in _hitboxes:
		hb.collision_layer = Ballistics.MASK_HITBOX
	health.reset(GameData.armor_value(armor_kind))
	_seen_for = 0.0
	if _weapon:
		_weapon.refill()


# --- Visuals -------------------------------------------------------------------

func _tint_model() -> void:
	if _model == null:
		return
	var accent := Color(0.95, 0.45, 0.2)
	match armor_kind:
		"light": accent = Color(0.3, 0.7, 1.0)
		"heavy": accent = Color(0.35, 1.0, 0.75)
	if shoots_back:
		accent = Color(1.0, 0.2, 0.3)
	for mi in _model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for i in m.get_surface_override_material_count():
			var mat := m.mesh.surface_get_material(i)
			if mat and mat.resource_name.begins_with("Accent"):
				var dup := mat.duplicate() as StandardMaterial3D
				dup.albedo_color = accent
				dup.emission_enabled = true
				dup.emission = accent
				dup.emission_energy_multiplier = 1.2
				m.set_surface_override_material(i, dup)


func _fallback_model() -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.77, 0.8)
	var parts := [
		[CapsuleMesh.new(), Vector3(0, 0.45, 0), Vector3(0.4, 0.9, 0.3)],
		[BoxMesh.new(), Vector3(0, 1.2, 0), Vector3(0.5, 0.65, 0.3)],
		[SphereMesh.new(), Vector3(0, 1.66, 0), Vector3(0.3, 0.3, 0.3)],
	]
	for pdat in parts:
		var mi := MeshInstance3D.new()
		mi.mesh = pdat[0]
		mi.position = pdat[1]
		mi.scale = pdat[2]
		mi.material_override = mat
		root.add_child(mi)
	return root
