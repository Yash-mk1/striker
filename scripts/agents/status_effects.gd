class_name StatusEffects
extends Node
## Timed buffs/debuffs on a body. Each has a duration, magnitude, removal on expiry
## and a stacking rule (the stronger/longer one wins):
##  slow (speed x (1-mag)), stim/stim_speed (fire rate / move speed x mag), heal (HP/s),
##  revealed (visible to enemies), blind (can't see), nearsight (short vision),
##  concuss (dazed: slower, inaccurate), channel (busy casting: can't move or shoot).

signal changed

const BUFFS := ["stim", "heal"]

var effects: Dictionary = {}     # name -> {t: seconds left, mag: float, source: Node}
var body: Node3D                 # owner (has `health`)
var authority := true            # only the authority heals


func apply(effect: String, duration: float, mag: float = 1.0, source: Node = null) -> void:
	var cur: Dictionary = effects.get(effect, {})
	if cur.is_empty() or duration >= float(cur.t) or mag > float(cur.mag):
		effects[effect] = {"t": maxf(duration, float(cur.get("t", 0.0))), "mag": maxf(mag, float(cur.get("mag", 0.0))), "source": source}
	changed.emit()


func has(effect: String) -> bool:
	return effects.has(effect)


func time_left(effect: String) -> float:
	return float(effects[effect].t) if effects.has(effect) else 0.0


func mag(effect: String, fallback := 0.0) -> float:
	return float(effects[effect].mag) if effects.has(effect) else fallback


func clear() -> void:
	effects.clear()
	changed.emit()


func speed_mult() -> float:
	var m := 1.0
	if has("slow"):
		m *= clampf(1.0 - mag("slow"), 0.1, 1.0)
	if has("stim"):
		m *= mag("stim_speed", 1.0) if has("stim_speed") else 1.0
	if has("concuss"):
		m *= 0.75
	if has("channel"):
		m = 0.0
	return m


## Extra weapon spread in degrees from debuffs.
func extra_spread() -> float:
	return 3.0 if has("concuss") else 0.0


func can_act() -> bool:
	return not has("channel")


func fire_rate_mult() -> float:
	return mag("stim", 1.0) if has("stim") else 1.0


func _physics_process(dt: float) -> void:
	if effects.is_empty():
		return
	var expired := []
	for e in effects:
		var d: Dictionary = effects[e]
		d.t -= dt
		if e == "heal" and authority and body and body.health.alive:
			# mag = health per second
			var hc: HealthComponent = body.health
			var before := hc.health
			hc.heal(float(d.mag) * dt)
			if hc.health != before:
				hc.changed.emit(hc.health, hc.armor)
		if d.t <= 0.0:
			expired.append(e)
	for e in expired:
		effects.erase(e)
	if not expired.is_empty():
		changed.emit()
