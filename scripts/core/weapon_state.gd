class_name WeaponState
extends RefCounted
## Runtime state of one carried weapon: ammo, fire cooldown, reload, spray index.
## No scene dependencies, so it is unit-testable and server-portable.

var def: Dictionary
var ammo: int = 0
var reserve: int = 0
var cooldown: float = 0.0
var reloading: bool = false
var reload_left: float = 0.0
var spray: float = 0.0          # continuous spray index (decays when not firing)
var _spray_peak: float = 0.0    # spray value when the player stopped firing
var shots_in_burst: int = 0
var since_last_shot: float = 99.0
var trigger_released: bool = true
var burst_queue: int = 0        # burst rifles: shots of the current burst still to come


func _init(definition: Dictionary) -> void:
	def = definition
	ammo = int(def.get("mag", 0))
	reserve = int(def.get("reserve", 0))


## A gun picked up off the floor has the bullets it was dropped with ([magazine, spare]).
func load_with(left: Array) -> void:
	if left.size() == 2:
		ammo = clampi(int(left[0]), 0, int(def.get("mag", 0)))
		reserve = clampi(int(left[1]), 0, reserve)


func is_melee() -> bool:
	return def.get("slot", "") == "melee"


func is_auto() -> bool:
	return def.get("fire_mode", "semi") == "auto"


func is_burst() -> bool:
	return def.get("fire_mode", "semi") == "burst"


## Time between two shots. Burst rifles: the gap inside a burst.
func fire_interval() -> float:
	return 1.0 / maxf(float(def.get("fire_rate", 1.0)), 0.01)


## Burst rifles: the rest of a started burst fires by itself, without the trigger.
func burst_pending() -> bool:
	return burst_queue > 0 and not reloading and ammo > 0


func can_fire() -> bool:
	if reloading or cooldown > 0.0:
		return false
	if is_melee():
		return true
	return ammo > 0


## Call when a shot is actually fired. Returns the burst index of this shot (0 = first).
func consume_shot() -> int:
	var idx := shots_in_burst
	if not is_melee():
		ammo -= 1
	cooldown = fire_interval()
	if is_burst():
		burst_queue = (int(def.get("burst", 3)) - 1) if burst_queue <= 0 else burst_queue - 1
		if burst_queue <= 0 or ammo <= 0:
			burst_queue = 0
			cooldown = float(def.get("burst_delay", 0.35))   # the pause before the next burst
	since_last_shot = 0.0
	shots_in_burst += 1
	spray += 1.0
	_spray_peak = spray
	trigger_released = false
	return idx


func can_reload() -> bool:
	return not is_melee() and not reloading and ammo < int(def.get("mag", 0)) and reserve > 0


func start_reload() -> bool:
	if not can_reload():
		return false
	reloading = true
	burst_queue = 0
	reload_left = float(def.get("reload_time", 1.0))
	return true


func cancel_reload() -> void:
	reloading = false
	reload_left = 0.0


## Advance timers. Returns true on the frame a reload completes.
func tick(dt: float) -> bool:
	cooldown = maxf(cooldown - dt, 0.0)
	since_last_shot += dt
	# Tapping works sooner: the spray settles about 40% faster than the number in the weapon data.
	var recovery := float(def.get("recoil", {}).get("recovery", 0.4)) * 0.6
	# Spray recovers once the player stops firing for slightly longer than one shot interval.
	if since_last_shot > fire_interval() * 1.08:
		# Linear recovery: a full spray resets in `recovery` seconds.
		var rate := maxf(_spray_peak, 1.0) / maxf(recovery, 0.05)
		spray = maxf(spray - rate * dt, 0.0)
		if spray < 0.5:
			shots_in_burst = 0
		else:
			shots_in_burst = int(round(spray))
	if reloading:
		reload_left -= dt
		if reload_left <= 0.0:
			var need := int(def.get("mag", 0)) - ammo
			var take := mini(need, reserve)
			ammo += take
			reserve -= take
			reloading = false
			reload_left = 0.0
			spray = 0.0
			shots_in_burst = 0
			return true
	return false


func refill() -> void:
	burst_queue = 0
	ammo = int(def.get("mag", 0))
	reserve = int(def.get("reserve", 0))
	cancel_reload()
	spray = 0.0
	shots_in_burst = 0
