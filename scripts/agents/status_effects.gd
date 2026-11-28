class_name StatusEffects
extends Node
## Timed buffs/debuffs on a body. Each has a duration, magnitude, removal on expiry
## and a stacking rule (the stronger/longer one wins):
##  slow (speed x (1-mag)), stim/stim_speed (fire rate / move speed x mag), heal (HP/s),
##  revealed (visible to enemies), blind (can't see), nearsight (short vision),
##  concuss (dazed: slower, inaccurate), channel (busy casting: can't move or shoot),
##  float (lifted off the ground: can't shoot, use abilities or walk), fire_slow (fire rate x (1-mag)),
##  burn (mag damage per second, credited to the source), deaf (local game audio muted),
##  holyfire (bullets set targets on fire).

signal changed

const BUFFS := ["stim", "heal"]

var effects: Dictionary = {}     # name -> {t: seconds left, mag: float, source: Node}
var body: Node3D                 # owner (has `health`)
var authority := true            # only the authority heals


func apply(effect: String, duration: float, mag: float = 1.0, source: Node = null) -> void:
	var cur: Dictionary = effects.get(effect, {})
	if cur.is_empty() or duration >= float(cur.t) or mag > float(cur.mag):
		var e := {"t": maxf(duration, float(cur.get("t", 0.0))), "mag": maxf(mag, float(cur.get("mag", 0.0))), "source": source}
		if effect == "float":
			e["base"] = float(cur.get("base", body.global_position.y if body else 0.0))
		if effect == "burn":
			e["source"] = source if source != null else cur.get("source", null)
			e["acc"] = float(cur.get("acc", 0.0))
		effects[effect] = e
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
	if has("float"):
		m *= 0.2
	return m


## Extra weapon spread in degrees from debuffs.
func extra_spread() -> float:
	return 3.0 if has("concuss") else 0.0


func can_act() -> bool:
	return not has("channel") and not has("float")


func fire_rate_mult() -> float:
	var m := mag("stim", 1.0) if has("stim") else 1.0
	if has("fire_slow"):
		m *= clampf(1.0 - mag("fire_slow"), 0.2, 1.0)
	return m


## Floating (Enraged Gust): vertical speed that lifts the body ~2 m above where it was and holds it.
func float_velocity(y: float) -> float:
	var base := float(effects["float"].get("base", y))
	return clampf((base + 2.0 - y) * 4.0, -3.0, 4.0)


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
		if e == "burn" and authority and body and body.health.alive:
			d.acc = float(d.get("acc", 0.0)) + float(d.mag) * dt
			if d.acc >= 1.0:
				var dmg := int(d.acc)
				d.acc -= dmg
				var src: Variant = d.get("source", null)
				var src_ok: bool = src is Node and is_instance_valid(src)
				body.health.take_hit({"amount": dmg, "zone": "body", "attacker": str(src.get("display_name")) if src_ok else "Fire",
					"attacker_node": src if src_ok else null, "weapon": "Holyfire"})
		if d.t <= 0.0:
			expired.append(e)
	for e in expired:
		effects.erase(e)
	if not expired.is_empty():
		changed.emit()
