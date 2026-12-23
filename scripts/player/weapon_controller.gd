class_name WeaponController
extends Node3D
## Carried weapons, firing, recoil, spread, reload, switching and the first-person viewmodel.

const SLOT_NAMES := ["primary", "sidearm", "melee", "ult"]
# Viewmodels are real-scale models placed in a root shrunk toward the camera:
# identical on-screen look, but they stay inside the player's collision capsule
# so the gun never pokes through walls. Positions below are in model (1:1) units.
const VM_SCALE := 0.4
const HIP_POS := Vector3(0.29, -0.275, -0.54)
const HIP_ROT := Vector3(0.0, 8.0, -2.0)
const ADS_Z := -0.64
const MELEE_POS := Vector3(0.2, -0.235, -0.5)
const MELEE_ROT := Vector3(34.0, 52.0, 6.0)      # blade up and across, its flat side to the player
const PISTOL_POS := Vector3(0.2, -0.205, -0.5)   # small guns sit higher and nearer the middle than rifles
# Height of each model's sight line above its origin, used to centre it when aiming.
const SIGHT_Y := {
	"pistol_light": 0.057, "pistol_suppressed": 0.057, "revolver": 0.062,
	"smg": 0.084, "rifle_heavy": 0.098, "rifle_suppressed": 0.098, "sniper": 0.11,
}

var player: Player
var vm_root: Node3D
var slots: Array = [null, null, null, null]   # WeaponState per slot (3 = ultimate weapon)
var arms: ViewArms
var _stash: WeaponState = null              # ultimate weapon put aside while an ability weapon (Leech) is out
var current := 0
var equip_left := 0.0
var ads := false
var rng := RandomNumberGenerator.new()

var _models: Dictionary = {}               # weapon id -> Node3D viewmodel
var _skin_fx: Dictionary = {}              # weapon id -> SkinFx or null
var _moves: Dictionary = {}                # weapon id -> its skin's way of moving (SkinFx.equip_pose)
var _sight_cache: Dictionary = {}          # model name -> the point you aim through
var _recoil_punch := Vector2.ZERO          # visual camera punch in degrees (yaw, pitch)
var _climb := Vector2.ZERO                 # where the next bullet will go, off the aim (yaw, pitch degrees)
var _kick := 0.0                           # viewmodel kickback 0..1
var _bob_t := 0.0
var _sway := Vector2.ZERO                  # gun lags behind the view while you turn (x = yaw, y = pitch)
var _last_yaw := 0.0
var _last_pitch := 0.0
var _strafe_roll := 0.0
var _sprint_t := 0.0
var _land_dip := 0.0
var _equip_anim := 0.0
var _last_spread := 0.0


func setup(p: Player) -> void:
	player = p
	position = Vector3.ZERO
	vm_root = Node3D.new()
	vm_root.name = "Viewmodel"
	vm_root.scale = Vector3.ONE * VM_SCALE
	add_child(vm_root)
	arms = ViewArms.new()
	arms.name = "Arms"
	vm_root.add_child(arms)
	give("raptor")
	give("sidekick")
	give("knife")
	equip(0, true)


## Replaces all carried weapons (used at round start in matches).
func set_agent(agent_def: Dictionary) -> void:
	arms.set_agent(agent_def)


## Ability/ultimate weapon (Enraged Gust, Leech, Innate Hunter): takes slot 3
## until its ammo runs out. Kit-fed weapons (Leech) load the kit's charges.
func equip_ult(id: String) -> void:
	# An ability weapon (Leech) never costs you a held ultimate weapon: the ultimate is put aside, with its
	# bullets, and comes back when the Leech is holstered or runs dry.
	var held: WeaponState = slots[3]
	var is_ultimate := str(GameData.weapon(id).get("category", "")) == "Ultimate"
	if held != null and not is_ultimate and str(held.def.get("category", "")) == "Ultimate":
		_stash = held
	elif is_ultimate:
		_stash = null
	give(id)
	var s: WeaponState = slots[3]
	if s and s.def.has("ammo_from_kit") and player.kit:
		s.ammo = int(player.kit.charges.get(str(s.def.ammo_from_kit), 0))
	equip(3)


func unequip_ult() -> void:
	if slots[3] != null:
		_drop_ult()


func ult_weapon_id() -> String:
	return str(slots[3].def.id) if slots[3] != null else ""


func _drop_ult() -> void:
	slots[3] = null
	if _stash != null:
		slots[3] = _stash
		_stash = null
		equip(3)
		return
	equip(0 if slots[0] else 1, true)


## keep_ult: shopping. An ability weapon already in your hands (Innate Hunter, Leech) survives the purchase.
func set_loadout(primary: String, sidearm: String, keep_ult := false) -> void:
	set_held("")
	var ult: WeaponState = slots[3] if keep_ult and slots.size() > 3 else null
	if not keep_ult:
		_stash = null
	slots = [null, null, null, ult]
	if primary != "":
		give(primary)
	give(sidearm if sidearm != "" else "sidekick")
	give("knife")
	equip(0 if slots[0] != null else 1, true)


func loadout() -> Dictionary:
	return {
		"primary": slots[0].def["id"] if slots[0] else "",
		"sidearm": slots[1].def["id"] if slots[1] else "sidekick",
	}


func drop_primary() -> String:
	var id: String = slots[0].def["id"] if slots[0] else ""
	slots[0] = null
	if current == 0:
		equip(1, true)
	return id


func give(weapon_id: String) -> void:
	var def := GameData.weapon(weapon_id)
	if def.is_empty():
		return
	var idx := SLOT_NAMES.find(def["slot"])
	if idx < 0:
		return
	slots[idx] = WeaponState.new(def)
	if not _models.has(weapon_id):
		var m := ModelFactory.weapon_for(def)
		ViewmodelLook.apply(m, weapon_id)        # studio-lit first-person finish (own materials, third-person untouched)
		_skin_fx[weapon_id] = SkinFx.attach(m, weapon_id, GunSkins.selected(weapon_id))
		KillBanner.warm(GunSkins.kill_look(weapon_id).banner)
		_moves[weapon_id] = str(GunSkins.FINISHES[GunSkins.selected(weapon_id)].get("move", ""))
		m.visible = false
		vm_root.add_child(m)
		_models[weapon_id] = m
	if idx == current:
		equip(idx, true)


var _last_gun := 0
# Knife: two cuts that take turns. Each key: time (0..1), offset from the guard pose, extra rotation (degrees).
const SWING_TIME := 0.42
const SWINGS := [
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.17, Vector3(0.13, 0.12, 0.05), Vector3(16, -38, -30)], [0.33, Vector3(-0.10, 0.11, -0.13), Vector3(-26, 22, 34)],
		[0.48, Vector3(-0.33, -0.04, -0.04), Vector3(-48, 66, 62)], [0.62, Vector3(-0.36, -0.10, 0.0), Vector3(-50, 74, 66)], [1.0, Vector3.ZERO, Vector3.ZERO]],
	[[0.0, Vector3.ZERO, Vector3.ZERO], [0.17, Vector3(-0.30, 0.0, 0.02), Vector3(-24, 62, 40)], [0.33, Vector3(-0.08, 0.09, -0.14), Vector3(-30, 8, -14)],
		[0.48, Vector3(0.14, 0.05, -0.05), Vector3(-22, -52, -52)], [0.62, Vector3(0.17, 0.02, 0.0), Vector3(-18, -60, -56)], [1.0, Vector3.ZERO, Vector3.ZERO]],
]
var _swing := -1.0                # 0..1 while the knife is cutting, -1 = on guard
var _swing_kind := 1
var _trail: BladeTrail
var _throw_t := 0.0               # the arm is still following through after a throw
var held_item: Node3D = null      # flare or rift in the hand instead of the gun
var cast_lock := 0.0              # an ability was just used: the gun can't fire yet
var _fire_after_cast := false     # FIRE was held through a cast: wait for it to be let go
var _held_nodes := {}             # kind -> Node3D (built once)
var _held_raise := 0.0
var _held_spin := 0.0
var held_kind := ""


func state() -> WeaponState:
	return slots[current]


func equip(idx: int, instant: bool = false) -> void:
	if idx < 0 or idx >= slots.size() or slots[idx] == null:
		return
	var prev: WeaponState = slots[current] if current < slots.size() else null
	if prev and prev.reloading:
		prev.cancel_reload()
	current = idx
	_climb = Vector2.ZERO
	var s: WeaponState = slots[idx]
	equip_left = 0.0 if instant else float(s.def.get("equip_time", 0.75))
	_equip_anim = 0.0 if instant else 1.0
	ads = false
	PlayerInput.ads_active = false
	for id in _models:
		_models[id].visible = (id == s.def["id"])
	if not instant:
		Sfx.play("equip", -8.0)
		var fx: SkinFx = _skin_fx.get(s.def["id"])
		if fx:
			fx.on_equip()


func cycle() -> void:
	for step in range(1, slots.size() + 1):
		var idx := (current + step) % slots.size()
		if slots[idx] != null:
			equip(idx)
			return


func move_multiplier() -> float:
	var s := state()
	if s == null:
		return 1.0
	var carry := float(s.def.get("carry_mult", 1.0))   # heavy guns (Rhino) slow you a little while held
	if ads:
		return carry * float(s.def.get("ads", {}).get("move_mult", 1.0))
	return carry


func is_scoped() -> bool:
	var s := state()
	return s != null and ads and bool(s.def.get("ads", {}).get("scoped", false)) and equip_left <= 0.0


## Aiming through a sight on the rail (rifles, SMGs, heavy guns): the HUD adds the sight's reticle.
func is_reflex_view() -> bool:
	var s := state()
	return s != null and _ads_blend > 0.85 and s.def.has("reflex") and not s.reloading


var _ads_blend := 0.0


## Which sight look (GunSights id, set per gun in weapons.json) the HUD draws while aiming.
func sight_id() -> String:
	var s := state()
	return "" if s == null else str(s.def.get("sight", ""))


## Aiming a sidearm over its iron sights.
func is_iron_view() -> bool:
	var s := state()
	return s != null and _ads_blend > 0.85 and not s.def.has("reflex") and not s.reloading \
		and s.def.get("slot") == "sidearm" and not s.is_melee()


func current_spread() -> float:
	return _last_spread


## What the crosshair shows: the bullet spread, plus a shotgun's pellet cone.
func crosshair_spread() -> float:
	var s := state()
	if s and s.def.has("pellets"):
		return _last_spread + float(s.def.get("pellet_spread", 0.0))
	return _last_spread


func tick(dt: float) -> void:
	var s := state()
	if s == null:
		return
	if player.drone != null and is_instance_valid(player.drone):
		# The camera is out with the drone / dart: your gun and arms stay home with your body.
		vm_root.visible = false
		_animate(dt, s)
		return
	vm_root.visible = true

	# Switching
	var want_slot := PlayerInput.consume_switch()
	if want_slot >= 0 and want_slot != current:
		if current in [0, 1]:
			_last_gun = current
		equip(want_slot)
	elif want_slot == current and want_slot in [0, 1] and slots.size() > 2 and slots[2] != null:
		# Tap the gun you are holding again: quick-switch to the knife.
		_last_gun = current
		equip(2)
	elif want_slot == 2 and current == 2 and slots[_last_gun] != null:
		equip(_last_gun)   # tap the knife again: back to the gun you had
	if PlayerInput.consume_cycle():
		cycle()
		s = state()

	for st in slots:
		if st == null:
			continue
		if st == s:
			st.tick(dt)
		else:
			st.cooldown = maxf(st.cooldown - dt, 0.0)
			st.burst_queue = 0   # a burst stops when the gun is put away

	equip_left = maxf(equip_left - dt, 0.0)
	_update_climb(dt, s)

	# ADS
	var can_ads := not s.is_melee() and not s.reloading and equip_left <= 0.0
	ads = PlayerInput.ads_active and can_ads
	var zoom := float(s.def.get("ads", {}).get("fov_zoom", 1.0)) if ads else 1.0
	var target_fov := Player.BASE_FOV / zoom
	player.camera.fov = lerpf(player.camera.fov, target_fov, clampf(dt * 18.0, 0.0, 1.0))

	# Reload
	if PlayerInput.consume_reload() and s.start_reload():
		_begin_reload_fx(s)
	if not s.is_melee() and s.ammo <= 0 and s.reserve > 0 and not s.reloading and s.cooldown <= 0.0:
		if s.start_reload():
			_begin_reload_fx(s)

	# Spread is always computed so the HUD crosshair can show it.
	_last_spread = Ballistics.spread_deg(s.def, player.horizontal_speed(), player.is_on_floor(),
		player.crouched, ads, s.spray, GameData.p("walk_speed", 3.8), GameData.p("run_speed", 6.75)) \
		+ player.status.extra_spread()

	# Fire. Never while an ability is in the hand or being cast: the trigger has to be let go and pressed
	# again afterwards, so holding FIRE through a cast doesn't spray the moment it ends.
	cast_lock = maxf(cast_lock - dt, 0.0)
	var casting := held_item != null or cast_lock > 0.0
	if casting:
		s.trigger_released = false
		_fire_after_cast = true
	elif not PlayerInput.fire_held:
		s.trigger_released = true
		_fire_after_cast = false
	# The Leech and Innate Hunter can be in your hands (and scoped) before the round, but they wait for the start to shoot.
	var sealed: bool = (s.def.has("ammo_from_kit") or str(s.def.get("category", "")) == "Ultimate") and AbilityWorld.current != null and AbilityWorld.current.waiting_for_round()
	if sealed and PlayerInput.fire_held and s.trigger_released and not casting:
		s.trigger_released = false
		Events.toast.emit("%s is ready: it shoots when the round starts" % str(s.def.get("name", "")))
		Sfx.play("dry_fire", -8.0)
	if sealed and s.def.has("ammo_from_kit") and player.kit:
		s.ammo = int(player.kit.charges.get(str(s.def.ammo_from_kit), 0))      # bought more while holding it
	var wants_fire := PlayerInput.fire_held and not sealed and (s.is_auto() or s.trigger_released) and not player.interacting \
		and player.status.can_act() and not casting and not _fire_after_cast
	# Burst rifles: once a burst starts, its other shots follow on their own.
	var burst_go := s.burst_pending() and not casting and not player.interacting and player.status.can_act()
	if (wants_fire or burst_go) and equip_left <= 0.0:
		if s.can_fire():
			_fire(s)
		elif not s.is_melee() and s.ammo <= 0 and s.trigger_released and s.cooldown <= 0.0:
			Sfx.play("dry_fire", -6.0)
			s.trigger_released = false

	_animate(dt, s)


func _begin_reload_fx(s: WeaponState) -> void:
	ads = false
	PlayerInput.ads_active = false
	Sfx.play("reload", -4.0)


## Follows the spray pattern the bullets are on, eased so a crosshair drawn with it glides.
func _update_climb(dt: float, s: WeaponState) -> void:
	var target := Vector2.ZERO
	if not s.is_melee() and s.shots_in_burst > 0:
		target = Ballistics.recoil_path_point(s.def, s.shots_in_burst)
	_climb = _climb.lerp(target, clampf(dt * 22.0, 0.0, 1.0))


## Degrees (yaw right +, pitch up +) from the aim point to where the next bullet goes, without its random wobble.
func spray_climb() -> Vector2:
	return _climb


var real_ammo := false            # Basics (the tutorial): bullets run out in Training too


## Training option: the magazine never empties and there's nothing to reload.
func infinite_ammo() -> bool:
	return Settings.infinite_ammo and not real_ammo and player != null and not player.match_mode


## Top up every magazine without switching weapons (infinite ammo turned on).
func refill_mags() -> void:
	for ws in slots:
		if ws != null and not ws.is_melee() and not ws.def.has("ammo_from_kit"):
			ws.cancel_reload()
			ws.ammo = int(ws.def.get("mag", ws.ammo))


func _fire(s: WeaponState) -> void:
	var shot_idx := s.consume_shot()
	if infinite_ammo() and not s.is_melee():
		s.ammo += 1          # the shot is fired but the magazine count stays the same
	s.cooldown /= player.status.fire_rate_mult()   # stim beacon: faster fire
	if s.def.has("ammo_from_kit") and player.kit:
		player.kit.consume(str(s.def.ammo_from_kit))   # Leech: each bullet is a charge
	var spread := _last_spread
	var origin := player.eye_position()
	var basis := player.aim_basis()
	var forward := -basis.z

	if s.is_melee():
		_melee(s, origin, forward)
		return

	# Recoil: bullets follow the full pattern, the camera shows part of it.
	var rec := Ballistics.recoil_offset(s.def, shot_idx, rng)   # first bullet (index 0) has no recoil
	var dir := forward.rotated(basis.x, deg_to_rad(rec.y)).rotated(Vector3.UP, deg_to_rad(-rec.x))
	dir = Ballistics.apply_spread(dir, spread, rng)
	_recoil_punch = Vector2(rec.x, rec.y) * 0.45
	_kick = 1.0

	var space := player.get_world_3d().direct_space_state
	# One trace per pellet (shotguns), one for every other gun.
	var shots := Ballistics.trace_shot(space, origin, dir, 250.0, s.def, GameData.penetration,
		player.hitbox_rids(), player.team)
	var res: Dictionary = shots[0]

	var muzzle := _muzzle_position()
	var mz := _muzzle_node()
	if mz:
		Effects.muzzle_flash(mz, Vector3.ZERO, s.def.get("sound", "") in ["pistol_suppressed", "rifle_suppressed"], 1.0 / VM_SCALE,
			_skin_fx[s.def["id"]].tint if _skin_fx.get(s.def["id"]) else Color.TRANSPARENT)
	_eject_casing(s)
	for i in shots.size():
		var r: Dictionary = shots[i]
		if i == 0 or i % 2 == 1:   # a shotgun shows every other pellet's streak: enough to read the spread
			Effects.tracer(player.get_parent(), muzzle, r.position)
		for imp in r.impacts:
			Effects.impact(player.get_parent(), imp.position, imp.normal)
	Sfx.play("shot_" + str(s.def.get("sound", "rifle")), -2.0)

	if Net.is_client():
		# The host resolves damage (it traces the same pellets); it confirms hits back to us.
		Net.send_fire(s.def["id"], origin, dir)
	else:
		Net.broadcast_fx(muzzle, res.position, "shot_" + str(s.def.get("sound", "rifle")))
		for g in Ballistics.group_hits(s.def, shots):
			_apply_hit(s, g)
		for r in shots:
			if r.hitbox == null:
				AbilityWorld.damage_wall(r, DamageModel.damage_for(s.def, "body", r.distance))
	if s.def.get("slot") == "ult" and s.ammo <= 0:
		_drop_ult()


## A brass casing leaves the gun's right side (barrel runs along -Z, right is +X) and tumbles to the floor.
func _eject_casing(s: WeaponState) -> void:
	var gun: Node3D = _models.get(s.def["id"])
	if gun == null or s.def.has("ammo_from_kit") or s.def.get("slot") == "ult":
		return
	var gr := gun.find_child("GripR", true, false) as Node3D
	var gb := gun.global_transform.basis.orthonormalized()
	var at := gun.global_transform * ((gr.position if gr else Vector3.ZERO) + Vector3(0.03, 0.055, -0.07))
	var vel := gb.x * rng.randf_range(1.5, 2.4) + gb.y * rng.randf_range(1.1, 2.0) + gb.z * rng.randf_range(0.1, 0.7)
	var snd := str(s.def.get("sound", ""))
	var size := 1.5 if snd.contains("sniper") else (0.8 if snd.contains("pistol") else 1.0)
	Effects.eject_shell(player.get_parent(), at, vel, size)


func _melee(s: WeaponState, origin: Vector3, forward: Vector3) -> void:
	_swing = 0.0
	_swing_kind = 1 - _swing_kind
	Sfx.play("shot_knife", -4.0, 1.0 if _swing_kind == 0 else 1.12)
	var space := player.get_world_3d().direct_space_state
	var reach := float(s.def.get("melee_range", 2.2))
	var res := Ballistics.trace(space, origin, forward, reach, "none", {}, player.hitbox_rids(), player.team)
	if Net.is_client():
		Net.send_fire(s.def["id"], origin, forward)
		return
	Net.broadcast_fx(origin, res.position, "shot_knife")
	if res.hitbox:
		_apply_hit(s, res)
	elif res.hit:
		Effects.impact(player.get_parent(), res.position, res.normal)


## The knife's cut at `t`: [offset, rotation], a smooth curve through the keys.
static func swing_pose(kind: int, t: float) -> Array:
	var keys: Array = SWINGS[kind]
	var i := 0
	while i < keys.size() - 2 and t > float(keys[i + 1][0]):
		i += 1
	var a: Array = keys[i]
	var b: Array = keys[i + 1]
	var pa: Array = keys[maxi(i - 1, 0)]
	var nb: Array = keys[mini(i + 2, keys.size() - 1)]
	var k := clampf((t - float(a[0])) / (float(b[0]) - float(a[0])), 0.0, 1.0)
	if i == 0 or i == keys.size() - 2:
		k = smoothstep(0.0, 1.0, k)       # leaves and returns to the guard gently
		return [(a[1] as Vector3).lerp(b[1], k), (a[2] as Vector3).lerp(b[2], k)]
	return [(a[1] as Vector3).cubic_interpolate(b[1], pa[1], nb[1], k), (a[2] as Vector3).cubic_interpolate(b[2], pa[2], nb[2], k)]


## Applies one shot's damage to one player: `g` is an entry of Ballistics.group_hits (all pellets that struck them).
## (A plain trace result works too: it counts as one bullet.)
func _apply_hit(s: WeaponState, g: Dictionary) -> void:
	if not g.has("pellets"):
		var one := Ballistics.group_hits(s.def, [g])
		if one.is_empty():
			return
		g = one[0]
	var hb: Hitbox = g.hitbox
	var res: Dictionary = g.res
	var ent := hb.entity
	if ent == null or not ("health" in ent):
		return
	var hc: HealthComponent = ent.health
	if not hc.alive:
		return
	var out := hc.take_hit({
		"amount": int(g.amount), "zone": g.zone, "attacker": player.display_name, "attacker_node": player,
		"weapon": s.def.get("name", ""), "distance": res.distance,
		"penetrated": bool(g.penetrated), "position": res.position,
	})
	if out.is_empty():
		return
	Effects.blood_puff(player.get_parent(), res.position, res.normal)
	Events.player_hit_confirmed.emit(out)
	if g.zone == "head":
		Sfx.play("hit_head", -3.0)
	else:
		Sfx.play("hit_body", -5.0)
	if out.get("lethal", false):
		kill_feedback(s.def["id"])


## A kill with this gun ("" = the one in your hands): its skin's sound, and its glow surges.
func kill_feedback(gun_id := "") -> void:
	if gun_id == "" and state():
		gun_id = str(state().def["id"])
	var k := GunSkins.kill_look(gun_id)
	Sfx.play(k.sound, k.db)
	var fx: SkinFx = _skin_fx.get(gun_id)
	if fx:
		fx.on_kill()


func _muzzle_node() -> Node3D:
	var s := state()
	if s == null:
		return null
	var m: Node3D = _models.get(s.def["id"])
	if m == null:
		return null
	return m.find_child("Muzzle", true, false) as Node3D


func _muzzle_position() -> Vector3:
	var mz := _muzzle_node()
	return mz.global_position if mz else global_position + -global_transform.basis.z * 0.3


# --- Held ability items ---------------------------------------------------------

## Shows an ability item in the hand ("flash" or "rift") in place of the gun; "" puts it away.
func set_held(kind: String) -> void:
	if held_item:
		held_item.visible = false
	held_item = null
	held_kind = kind
	_throw_t = 0.0
	if _trail:
		_trail.stop()
	if kind == "":
		return
	if not _held_nodes.has(kind):
		var n := _build_held(kind)
		vm_root.add_child(n)
		_held_nodes[kind] = n
	held_item = _held_nodes[kind]
	held_item.visible = true
	for c in held_item.get_children():
		if c is Node3D:
			(c as Node3D).visible = true      # hidden by the last throw
	_held_raise = 1.0
	ads = false


## The held bottle or grenade has just left the hand: the empty arm follows through, then the gun comes back.
func throw_held() -> void:
	if held_item == null:
		return
	for c in held_item.get_children():
		if c.name != "GripR" and c is Node3D:
			(c as Node3D).visible = false
	_throw_t = 0.26


func _build_held(kind: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Held_" + kind
	var grip := Node3D.new()
	grip.name = "GripR"       # ViewArms puts the right hand here
	grip.position = Vector3(0.0, -0.085, 0.0)
	root.add_child(grip)
	var add := func(mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.material_override = mat
		m.position = at
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(m)
		return m
	var ball := func(r: float) -> SphereMesh:
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 16
		sm.rings = 8
		return sm
	if kind == "flash":
		# Flashorb: a fierce ball of fire in the open hand (Valorant's Curveball), not a yellow bulb.
		var hot := AbilityModels.hand_fire(true)
		root.add_child(hot)
		root.set_meta("open_hand", true)
	elif kind == "fist":
		root.add_child(AbilityModels.shadow_fist())
	elif kind == "cloud":
		root.add_child(AbilityModels.cloud_wisp())
		root.set_meta("open_hand", true)
	elif kind == "grenade":
		# Major's Stun Grenade held in the fingers, ready to throw (tap again).
		var g := AbilityModels.stun_grenade(1.15)
		g.position = Vector3(0, 0.005, 0)
		root.add_child(g)
	elif kind == "molotov":
		var bottle := AbilityModels.molotov()
		bottle.position = Vector3(-0.010, -0.062, -0.012)        # the fist closes round the label
		root.add_child(bottle)
	elif kind == "throw":
		# Grenade / smoke canister / seeker: a metal body with a glowing band and a pin.
		var body := StandardMaterial3D.new()
		body.albedo_color = Color(0.22, 0.25, 0.22)
		body.metallic = 0.6
		body.roughness = 0.4
		var can := CylinderMesh.new()
		can.top_radius = 0.042
		can.bottom_radius = 0.042
		can.height = 0.12
		add.call(can, body, Vector3.ZERO)
		var band := CylinderMesh.new()
		band.top_radius = 0.0445
		band.bottom_radius = 0.0445
		band.height = 0.02
		add.call(band, AbilityWorld.mat_unshaded(Color(0.9, 0.25, 0.2), 0.95), Vector3(0, 0.01, 0))
		add.call(ball.call(0.016), AbilityWorld.mat_unshaded(Color(0.9, 0.9, 0.95)), Vector3(0, 0.07, 0))
	elif kind == "trap":
		# Watcher: a squat sensor pod with a lit eye.
		var shell := StandardMaterial3D.new()
		shell.albedo_color = Color(0.14, 0.15, 0.17)
		shell.metallic = 0.75
		shell.roughness = 0.35
		var pod := CylinderMesh.new()
		pod.top_radius = 0.05
		pod.bottom_radius = 0.075
		pod.height = 0.06
		add.call(pod, shell, Vector3.ZERO)
		add.call(ball.call(0.026), AbilityWorld.mat_unshaded(Color(0.4, 1.0, 0.6)), Vector3(0, 0.04, 0))
		var leg := CylinderMesh.new()
		leg.top_radius = 0.006
		leg.bottom_radius = 0.006
		leg.height = 0.09
		add.call(leg, shell, Vector3(0.05, -0.04, 0))
		add.call(leg, shell, Vector3(-0.05, -0.04, 0))
	elif kind == "drone":
		var d := AbilityModels.drone()
		d.position = Vector3(0, 0.02, 0)
		root.add_child(d)
		root.set_meta("rotors", d.get_meta("rotors"))
		root.set_meta("lamp", d.get_meta("lamp"))
	elif kind == "recon":
		root.add_child(AbilityModels.recon_launcher())
	elif kind == "seeker":
		root.add_child(AbilityModels.seeker_missile())
	elif kind == "dread":
		root.add_child(AbilityModels.hand_orb(Color(0.5, 0.18, 0.95), true))
		root.set_meta("open_hand", true)
	elif kind == "orb":
		root.add_child(AbilityModels.hand_orb(Color(0.35, 1.0, 0.75)))
		root.set_meta("open_hand", true)
	elif kind in ["charge", "flash_charge"]:
		root.add_child(AbilityModels.wall_charge(Color(1.0, 0.5, 0.15) if kind == "charge" else Color(0.95, 0.95, 0.7)))
	elif kind in ["spike", "quake"]:
		root.add_child(AbilityModels.fault_spike(kind == "quake"))
	elif kind == "fire":
		root.add_child(AbilityModels.hand_fire())
		root.set_meta("open_hand", true)
	else:
		# Deon's Zap Rift: the anchor device he places.
		var dark := StandardMaterial3D.new()
		dark.albedo_color = Color(0.18, 0.18, 0.2)
		dark.metallic = 0.7
		dark.roughness = 0.35
		var disc := CylinderMesh.new()
		disc.top_radius = 0.06
		disc.bottom_radius = 0.075
		disc.height = 0.035
		add.call(disc, dark, Vector3.ZERO)
		var ring := TorusMesh.new()
		ring.inner_radius = 0.085
		ring.outer_radius = 0.1
		add.call(ring, AbilityWorld.mat_unshaded(Color(1.0, 0.78, 0.3), 0.95), Vector3.ZERO)
		add.call(ball.call(0.022), AbilityWorld.mat_unshaded(Color(1.0, 0.85, 0.45)), Vector3(0, 0.04, 0))
	return root


func _animate_held(dt: float) -> void:
	for id in _models:
		_models[id].visible = false
	_held_raise = move_toward(_held_raise, 0.0, dt * 5.0)
	var speed := player.horizontal_speed()
	if player.is_on_floor() and speed > 0.5:
		_bob_t += dt * speed * 1.6
	var bob := Vector3(sin(_bob_t) * 0.009, -absf(cos(_bob_t)) * 0.007, 0.0) * clampf(speed / 6.75, 0.0, 1.0)
	held_item.position = Vector3(0.2, -0.17, -0.55) + bob + Vector3(0, -0.22 * _held_raise, 0)
	held_item.rotation_degrees = Vector3(14.0, 0.0, 0.0)
	held_item.scale = Vector3.ONE * 0.72
	if held_kind == "recon":
		held_item.position = Vector3(0.17, -0.2, -0.5) + bob + Vector3(0, -0.22 * _held_raise, 0)
		held_item.rotation_degrees = Vector3(3.0, 5.0, 0.0)
		held_item.scale = Vector3.ONE * 1.05
	elif held_kind == "drone":
		held_item.position = Vector3(0.16, -0.2, -0.5) + bob + Vector3(0, -0.22 * _held_raise, 0)
		held_item.scale = Vector3.ONE * 0.36
	elif held_kind == "molotov":
		held_item.position = Vector3(0.2, -0.155, -0.5) + bob + Vector3(0, -0.22 * _held_raise, 0)
		held_item.rotation_degrees = Vector3(6.0, 0.0, 9.0)
		held_item.scale = Vector3.ONE * 0.95
	if _throw_t > 0.0:
		_throw_t -= dt
		if _throw_t <= 0.0:
			set_held("")
			_equip_anim = 0.6
			return
		var f := 1.0 - _throw_t / 0.26
		var out := sin(minf(f * 1.6, 1.0) * PI * 0.5)
		held_item.position += Vector3(-0.09 * out, 0.10 * out - 0.34 * f * f, -0.26 * out)
		held_item.rotation_degrees += Vector3(-75.0 * out, 10.0 * out, 20.0 * out)
	if held_item.has_meta("rotors"):
		_held_spin += dt * 55.0
		for r in held_item.get_meta("rotors"):
			(r as Node3D).rotation.y = _held_spin
		var lamp: Node3D = held_item.get_meta("lamp")
		lamp.visible = fmod(_held_spin / 55.0, 0.5) < 0.3
	arms.pose(held_item, -1.0, true, held_item.has_meta("open_hand"))


# --- Viewmodel animation --------------------------------------------------------

func add_landing_dip() -> void:
	_land_dip = 1.0


func _animate(dt: float, s: WeaponState) -> void:
	var m: Node3D = _models.get(s.def["id"])
	if m == null:
		return
	if held_item != null:
		ads = false
		_ads_blend = 0.0
		_recoil_punch = _recoil_punch.lerp(Vector2.ZERO, clampf(dt * 9.0, 0.0, 1.0))
		player.recoil_pivot.rotation_degrees = Vector3(_recoil_punch.y, -_recoil_punch.x, 0.0)
		_animate_held(dt)
		return
	_ads_blend = move_toward(_ads_blend, 1.0 if ads and equip_left <= 0.0 else 0.0, dt * 7.0)
	var fx: SkinFx = _skin_fx.get(s.def["id"])
	if fx:
		fx.set_aiming(_ads_blend > 0.4)
	m.visible = not is_scoped()        # only sniper scopes replace the gun; every other sight is a real model you look through
	# Only the gun in your hands is ever shown (guards against a stale model staying on screen).
	for id in _models:
		var other: Node3D = _models[id]
		if other != m and other.visible:
			other.visible = false

	# Recoil punch recovers smoothly.
	_recoil_punch = _recoil_punch.lerp(Vector2.ZERO, clampf(dt * 9.0, 0.0, 1.0))
	player.recoil_pivot.rotation_degrees = Vector3(_recoil_punch.y, -_recoil_punch.x, 0.0)

	_kick = move_toward(_kick, 0.0, dt * 9.0)
	_land_dip = move_toward(_land_dip, 0.0, dt * 4.0)
	_equip_anim = move_toward(_equip_anim, 0.0, dt / maxf(float(s.def.get("equip_time", 0.75)), 0.1))

	var speed := player.horizontal_speed()
	if player.is_on_floor() and speed > 0.5:
		_bob_t += dt * speed * 1.6
	var bob_amt := clampf(speed / 6.75, 0.0, 1.0) * (0.25 if ads else 1.0)
	var bob := Vector3(sin(_bob_t) * 0.009, -absf(cos(_bob_t)) * 0.007, 0.0) * bob_amt

	var base_pos := HIP_POS
	if ads:
		base_pos = Vector3(0.0, -_sight_pos(s).y, ADS_Z)
	if s.def.get("slot") == "sidearm" and not ads:
		base_pos = PISTOL_POS
	if s.is_melee():
		base_pos = MELEE_POS

	var pos := base_pos + bob
	pos.z += _kick * 0.045
	pos.y += _kick * 0.008 - _land_dip * 0.03
	var rot := (Vector3.ZERO if ads else MELEE_ROT if s.is_melee() else HIP_ROT) + Vector3(_kick * 4.0, 0.0, 0.0)
	# Hip-fire life: the gun lags behind a turn, rolls into a strafe and tilts up when running flat out.
	# All of it fades to nothing while aiming so the sight stays exactly on the crosshair.
	var free := 1.0 - _ads_blend
	var yaw := player.rotation.y
	var pitch := player.head.rotation.x
	var dyaw := wrapf(yaw - _last_yaw, -PI, PI)
	var dpitch := pitch - _last_pitch
	_last_yaw = yaw
	_last_pitch = pitch
	var turn := Vector2(clampf(dyaw / maxf(dt, 0.001) * 0.25, -1.0, 1.0), clampf(dpitch / maxf(dt, 0.001) * 0.25, -1.0, 1.0))
	_sway = _sway.lerp(turn, clampf(dt * 6.0, 0.0, 1.0))
	var side := player.global_transform.basis.x.dot(player.velocity) / 6.75
	_strafe_roll = lerpf(_strafe_roll, clampf(side, -1.0, 1.0), clampf(dt * 8.0, 0.0, 1.0))
	var running := player.is_on_floor() and speed > 5.4 and not s.reloading and _equip_anim <= 0.0
	_sprint_t = move_toward(_sprint_t, 1.0 if running else 0.0, dt * 5.0)
	pos.x += _sway.x * 0.035 * free
	pos.y -= _sway.y * 0.03 * free
	rot += Vector3(-_sway.y * 5.0, _sway.x * 6.0, _sway.x * 5.0 - _strafe_roll * 4.5) * free
	pos.y -= _sprint_t * 0.025 * free
	rot += Vector3(_sprint_t * 6.0, _sprint_t * 9.0, -_sprint_t * 7.0) * free

	var style: String = _moves.get(s.def["id"], "")
	if s.reloading:
		# Tilt the gun away while the magazine comes out and goes in, snap it level with a little overshoot,
		# then a short chamber tug at the very end.
		var rt := float(s.def.get("reload_time", 1.0))
		var t := clampf(1.0 - s.reload_left / maxf(rt, 0.01), 0.0, 1.0)
		var down := smoothstep(0.0, 0.2, t) * (1.0 - smoothstep(0.74, 0.88, t))
		var snap := sin(clampf((t - 0.74) / 0.26, 0.0, 1.0) * PI)
		var tug := sin(clampf((t - 0.9) / 0.1, 0.0, 1.0) * PI)
		pos.y -= down * 0.1
		pos.x -= down * 0.04
		pos.z += tug * 0.025
		rot += Vector3(-down * 22.0 + snap * 7.0, down * 6.0, down * 34.0 - snap * 9.0)
		var mv := SkinFx.reload_pose(style, t)
		pos += mv[0]
		rot += mv[1]
	if _equip_anim > 0.0:
		# Rises from low with an ease-out, and a small roll that settles as it arrives.
		pos.y -= _equip_anim * _equip_anim * 0.27
		rot.x -= _equip_anim * _equip_anim * 38.0
		rot.z += sin(_equip_anim * PI * 2.0) * 5.0 * _equip_anim
		var ev := SkinFx.equip_pose(style, 1.0 - _equip_anim)
		pos += ev[0]
		rot += ev[1]
	var follow := 20.0
	if s.is_melee() and _swing >= 0.0:
		_swing += dt / SWING_TIME
		if _swing >= 1.0:
			_swing = -1.0
		else:
			var cut := swing_pose(_swing_kind, _swing)
			pos += cut[0]
			rot += cut[1]
			follow = 60.0
			# The view leans a touch into the cut.
			var side_way := 1.0 if _swing_kind == 0 else -1.0
			var lean := sin(clampf((_swing - 0.12) / 0.5, 0.0, 1.0) * PI)
			player.recoil_pivot.rotation_degrees += Vector3(-0.5 * lean, 0.9 * lean * side_way, 0.7 * lean * side_way)
	elif not s.is_melee():
		_swing = -1.0

	# Aiming: the middle of the gun's own sight comes to the line your bullets take, close to the eye. The gun is
	# foreshortened (you look along it) so its stock stays out of the picture. Recoil climb moves it with the aim.
	var squash := 1.0
	if ads and not s.is_melee() and s.def.has("optic"):
		var op: Dictionary = s.def.optic
		squash = float(op.get("squash", 0.4))
		var line := Vector3(player.aim_raise() + _climb.y, -_climb.x, 0.0)
		var at := _sight_pos(s)
		var ab := Basis.from_euler(line * (PI / 180.0))
		pos = ab * (Vector3(-at.x, -at.y, -at.z * squash - float(op.get("dist", 0.25)) + _kick * 0.018) + bob * 0.3)
		rot = line
	m.scale.z = lerpf(m.scale.z, squash, clampf(dt * 20.0, 0.0, 1.0))
	m.position = m.position.lerp(pos, clampf(dt * follow, 0.0, 1.0))
	m.rotation_degrees = m.rotation_degrees.lerp(rot, clampf(dt * follow, 0.0, 1.0))
	if s.is_melee():
		if _trail == null:
			_trail = BladeTrail.new()
			vm_root.add_child(_trail)
		_trail.feed(dt, _swing > 0.18 and _swing < 0.56, m.transform * Vector3(0, 0.0, -0.10), m.transform * Vector3(0, 0.0075, -0.236))
	elif _trail:
		_trail.stop()
	var reload_t := -1.0
	if s.reloading:
		reload_t = 1.0 - s.reload_left / maxf(float(s.def.get("reload_time", 1.0)), 0.01)
	arms.pose(m, reload_t, s.is_melee() or s.def.get("slot") == "ult", false, _ads_blend if reload_t < 0.0 else 0.0)


func on_owner_died() -> void:
	set_held("")
	PlayerInput.fire_held = false
	slots[3] = null
	_stash = null
	for id in _models:
		_models[id].visible = false
	arms.visible = false


func refill_all() -> void:
	for st in slots:
		if st:
			st.refill()
	equip(0, true)


## The point you aim through, in the gun's own space: its "Sight" marker, or the table for the built-in models.
func _sight_pos(s: WeaponState) -> Vector3:
	var model_name := str(s.def.get("model", ""))
	if _sight_cache.has(model_name):
		return _sight_cache[model_name]
	var at := Vector3(0, float(SIGHT_Y.get(model_name, 0.08)), 0)
	var m: Node3D = _models.get(s.def.get("id", ""))
	if m:
		var mk := m.find_child("Sight", true, false) as Node3D
		if mk:
			at = mk.position
	_sight_cache[model_name] = at
	return at
