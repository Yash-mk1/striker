class_name Hud
extends Control
## In-game HUD: health/armor, ammo, weapon, dynamic crosshair, hit markers,
## damage-direction indicator, kill feed, scope overlay, death screen, FPS.

var player: Player
var world: AbilityWorld
var _font: Font
var _hit_t := 0.0
var _hit_color := Color.WHITE
var _hit_kill := false
var _dmg_dirs: Array = []       # [{src (world position of the shooter), t}]
var _feed: Array = []           # [{text, t, mine}]
var _toast := ""
var _toast_t := 0.0
var _flash_t := 0.0
var _sfx_kind := ""        # teleport screen pulse: charge / out / in
var _sfx_col := Color.WHITE
var _sfx_t := 0.0
var _sfx_dur := 0.01


var _vision: Control          # holds the two overlays below (visible when either is active)
var _tunnel: TextureRect      # nearsight: dark edges, clear centre (radial gradient, no shader)
var _white: ColorRect         # flash white-out
var _vignette: TextureRect    # soft dark corners, like Valorant's (Medium and High)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Blind / nearsight overlays drawn above the whole HUD (flashes hide everything).
	var status_fx := StatusFx.new()
	status_fx.player = player
	add_child(status_fx)
	_vision = Control.new()
	_vision.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vision.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vision.visible = false
	_vision.z_index = 10
	add_child(_vision)
	var grad := Gradient.new()
	grad.set_color(0, Color(0.06, 0.0, 0.1, 0.0))
	grad.set_color(1, Color(0.06, 0.0, 0.1, 0.97))
	grad.add_point(0.28, Color(0.06, 0.0, 0.1, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	_tunnel = TextureRect.new()
	_tunnel.texture = gt
	_tunnel.stretch_mode = TextureRect.STRETCH_SCALE
	_tunnel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tunnel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tunnel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vision.add_child(_tunnel)
	_white = ColorRect.new()
	_white.color = Color(1.0, 1.0, 0.96)
	_white.set_anchors_preset(Control.PRESET_FULL_RECT)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vision.add_child(_white)
	# Vignette: a cheap gradient texture drawn behind the HUD (no extra full-screen shader pass).
	var vg := Gradient.new()
	vg.set_color(0, Color(0.02, 0.02, 0.04, 0.0))
	vg.set_color(1, Color(0.02, 0.02, 0.04, 0.42))
	vg.add_point(0.55, Color(0.02, 0.02, 0.04, 0.0))
	var vt := GradientTexture2D.new()
	vt.gradient = vg
	vt.fill = GradientTexture2D.FILL_RADIAL
	vt.fill_from = Vector2(0.5, 0.5)
	vt.fill_to = Vector2(1.0, 0.5)
	vt.width = 128
	vt.height = 128
	_vignette = TextureRect.new()
	_vignette.texture = vt
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.show_behind_parent = true
	_vignette.visible = Settings.quality >= 1
	add_child(_vignette)
	Settings.changed.connect(func(): if is_instance_valid(_vignette): _vignette.visible = Settings.quality >= 1)
	_font = ThemeDB.fallback_font
	Events.player_hit_confirmed.connect(_on_hit_confirmed)
	Events.player_damaged.connect(_on_player_damaged)
	Events.kill.connect(_on_kill)
	Events.screen_fx.connect(func(kind: String, col: Color, time: float): _sfx_kind = kind; _sfx_col = col; _sfx_t = time; _sfx_dur = maxf(time, 0.05))
	Events.toast.connect(func(t): _toast = t; _toast_t = 2.2)


const HIT_TIME := 0.26
const KILL_HIT_TIME := 0.5


func _on_hit_confirmed(info: Dictionary) -> void:
	_hit_t = KILL_HIT_TIME if info.get("lethal", false) else HIT_TIME
	_hit_kill = info.get("lethal", false)
	if _hit_kill:
		_hit_color = Color(1.0, 0.3, 0.3)
	elif info.get("zone", "") == "head":
		_hit_color = Color(1.0, 0.85, 0.25)
	else:
		_hit_color = Color.WHITE


func _on_player_damaged(info: Dictionary) -> void:
	_flash_t = 0.35
	if info.has("from") and player:
		_dmg_dirs.append({"src": info["from"], "t": 1.4})


var _kb_t := 0.0          # kill banner time left
var _kb_head := false
var _kb_count := 0
var _kb_round := -1


## True when the local player made this kill (and it wasn't a teammate or themselves).
func is_my_kill(info: Dictionary) -> bool:
	if player == null or info.get("victim_is_player", false):
		return false
	if info.get("attacker_is_player", false):
		return true
	if player.stats != null and info.has("attacker_id"):
		return int(info.attacker_id) == player.stats.id and int(info.get("victim_team", -2)) != player.team
	return false


func _show_kill_banner(headshot: bool) -> void:
	var mgr := player.get_parent() as MatchManager if player else null
	var rn := mgr.round_no if mgr else -1
	if rn != _kb_round or (mgr == null and _kb_t <= 0.0):
		_kb_count = 0
	_kb_round = rn
	_kb_count += 1
	_kb_head = headshot
	_kb_t = KillBanner.SHOW_TIME


func _on_kill(info: Dictionary) -> void:
	if is_my_kill(info):
		_show_kill_banner(bool(info.get("headshot", false)))
	var weapon := str(info.get("weapon", ""))
	var kind := ""
	for id in GameData.weapons:
		if str(GameData.weapons[id].get("name", "")) == weapon:
			kind = WeaponIcons.kind_of(GameData.weapons[id])
			break
	var mine: bool = player != null and (info.get("attacker") == player.display_name or info.get("victim") == player.display_name)
	_feed.push_front({"text": "%s  [%s]  %s" % [info.get("attacker", "?"), weapon, info.get("victim", "?")],
		"att": str(info.get("attacker", "?")), "vic": str(info.get("victim", "?")), "weapon": weapon, "kind": kind,
		"hs": bool(info.get("headshot", false)), "wall": bool(info.get("penetrated", false)),
		"t": 5.0, "mine": mine, "death": info.get("victim_is_player", false)})
	if info.has("victim_team") and player and player.match_mode:
		_feed[0]["enemy_kill"] = info.get("attacker_team", -1) == player.team
	if _feed.size() > 5:
		_feed.pop_back()


## Flash white-out strength: full until the last half second, then fades.
static func blind_strength(left: float) -> float:
	return clampf(left / 0.5, 0.0, 1.0)


## While an ability is in your hand: how to use it.
func _draw_held_hint(sz: Vector2, u: float) -> void:
	var kind := PlayerInput.held_kind
	if kind == "" or kind in ["trap", "throw", "drone", "recon", "fire", "cloud"]:
		return
	var c := Vector2(sz.x * 0.5, sz.y * 0.645)
	var w := (580.0 if kind == "flash" else 450.0) * u
	draw_rect(Rect2(c.x - w * 0.5, c.y - 30 * u, w, 66 * u if kind == "flash" else 42 * u), Color(0, 0, 0, 0.45))
	if kind == "flash":
		var col := Color(1.0, 0.85, 0.4)
		for side in [-1.0, 1.0]:
			var tip := c + Vector2(side * 250 * u, 0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(-side * 34 * u, -22 * u), tip + Vector2(-side * 34 * u, 22 * u)]), col)
			draw_line(tip + Vector2(-side * 34 * u, 0), tip + Vector2(-side * 70 * u, 0), col, 8 * u)
		_text(c + Vector2(-170 * u, 0), "SWIPE TO THROW", int(22 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, 340 * u)
		_text(c + Vector2(-170 * u, 24 * u), "left = left flash   •   right = right flash", int(14 * u), Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_CENTER, 340 * u)
	else:
		var hint := "TAP THE RIFT BUTTON AGAIN TO PLACE IT"
		if kind == "grenade":
			hint = "TAP THE GRENADE BUTTON AGAIN TO THROW IT"
		elif kind == "fist":
			hint = "TAP THE BUTTON AGAIN TO TELEPORT"
		_text(c + Vector2(-200 * u, 0), hint, int(19 * u), Color(1.0, 0.85, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 400 * u)


## Deon: distance to your anchor, green while you can teleport, red when out of range.
func _draw_anchor_info(sz: Vector2, u: float) -> void:
	if player == null or player.kit == null or AbilityWorld.current == null:
		return
	var ab := player.kit.ability("E")
	if str(ab.get("type", "")) != "rendezvous":
		return
	var anchor := AbilityWorld.current.anchor_of(player)
	if anchor == null:
		return
	var reach := float(ab.get("params", {}).get("range", 20.0))
	var d := Vector2(anchor.global_position.x - player.global_position.x, anchor.global_position.z - player.global_position.z).length()
	var ok := d <= reach
	var txt := ("RIFT %d m" % int(d)) if ok else ("RIFT OUT OF RANGE  %d / %d m" % [int(d), int(reach)])
	if d <= AbilityWorld.ANCHOR_PICKUP_RANGE:
		txt = "RIFT AT YOUR FEET: tap to pick it up"
	var col := Color(0.55, 1.0, 0.6) if ok else Color(1.0, 0.45, 0.4)
	# Kept above the ability buttons so it never sits on their icons.
	var at := Vector2(sz.x * 0.5, sz.y * 0.69)
	draw_rect(Rect2(at.x - 190 * u, at.y - 20 * u, 380 * u, 28 * u), Color(0, 0, 0, 0.4))
	_text(at + Vector2(-190 * u, 0), txt, int(17 * u), col, HORIZONTAL_ALIGNMENT_CENTER, 380 * u)


func _update_vision() -> void:
	if player == null or not player.health.alive:
		_vision.visible = false
		return
	var b := blind_strength(player.status.time_left("blind"))
	var n := clampf(player.status.time_left("nearsight") / 0.4, 0.0, 1.0)
	# Stun Grenade: the picture washes out and pulses, the edges close in, until the daze wears off.
	var cl := clampf(player.status.time_left("concuss") / 0.8, 0.0, 1.0)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() / 1000.0 * 7.0)
	var dz := cl * (0.28 + 0.16 * pulse)
	_vision.visible = b > 0.0 or n > 0.0 or cl > 0.0
	_vision.size = get_viewport_rect().size
	_white.modulate.a = maxf(b, dz)
	_tunnel.modulate.a = maxf(n * (1.0 - b), cl * 0.85 * (1.0 - b))
	_nearsight_fog(n)


## Vatic's Dread Vision (Omen's Paranoia): past a few metres the world sinks into dark purple fog, so
## you only see what is right in front of you. Uses the scene's fog, restored when it wears off.
var _fog_saved: Array = []


func _nearsight_fog(n: float) -> void:
	var env: Environment = null
	var w3d := get_viewport().find_world_3d()
	if w3d:
		env = w3d.environment
	if env == null:
		return
	if n > 0.0:
		if _fog_saved.is_empty():
			_fog_saved = [env.fog_enabled, env.fog_light_color, env.fog_density, env.fog_sky_affect, env.fog_light_energy]
		env.fog_enabled = true
		env.fog_light_color = Color(0.05, 0.01, 0.08)
		env.fog_light_energy = 1.0
		env.fog_density = lerpf(float(_fog_saved[2]), NEARSIGHT_FOG, n)
		env.fog_sky_affect = 1.0
	elif not _fog_saved.is_empty():
		env.fog_enabled = _fog_saved[0]
		env.fog_light_color = _fog_saved[1]
		env.fog_density = _fog_saved[2]
		env.fog_sky_affect = _fog_saved[3]
		env.fog_light_energy = _fog_saved[4]
		_fog_saved = []


const NEARSIGHT_FOG := 0.45   # exponential fog: about 4 m of sight


func _process(dt: float) -> void:
	_update_vision()
	_hit_t = maxf(_hit_t - dt, 0.0)
	_kb_t = maxf(_kb_t - dt, 0.0)
	_toast_t = maxf(_toast_t - dt, 0.0)
	_flash_t = maxf(_flash_t - dt, 0.0)
	_sfx_t = maxf(_sfx_t - dt, 0.0)
	for i in range(_dmg_dirs.size() - 1, -1, -1):
		_dmg_dirs[i].t -= dt
		if _dmg_dirs[i].t <= 0.0:
			_dmg_dirs.remove_at(i)
	for i in range(_feed.size() - 1, -1, -1):
		_feed[i].t -= dt
		if _feed[i].t <= 0.0:
			_feed.remove_at(i)
	queue_redraw()


func _text(pos: Vector2, s: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	draw_string_outline(_font, pos, s, align, width, size, maxi(size / 6, 2), Color(0, 0, 0, 0.7 * col.a))
	draw_string(_font, pos, s, align, width, size, col)


func _draw() -> void:
	if player == null:
		return
	var sz := get_viewport_rect().size
	var u := sz.y / 720.0
	var c := sz * 0.5
	var w := player.weapons
	# The crosshair sits on the real aim point. With "crosshair follows spray" on, it (and every sight
	# and scope) moves with the spray to where the next bullet will go.
	var climb := w.spray_climb() if Settings.crosshair_follows_spray else Vector2.ZERO
	var aim_c := player.aim_screen_point(climb) if player.drone == null else c
	var st := w.state()

	# Damage flash on screen edges.
	if _flash_t > 0.0:
		var a := _flash_t / 0.35 * 0.35
		var edge := 60.0 * u
		draw_rect(Rect2(0, 0, sz.x, edge), Color(0.8, 0.05, 0.05, a))
		draw_rect(Rect2(0, sz.y - edge, sz.x, edge), Color(0.8, 0.05, 0.05, a))

	# Teleport: the edges fill with colour while it charges, the view goes dark in transit, a flash on arrival.
	if _sfx_t > 0.0:
		var k := _sfx_t / _sfx_dur
		match _sfx_kind:
			"charge":
				var e := (1.0 - k) * 120.0 * u
				var a2 := (1.0 - k) * 0.45
				draw_rect(Rect2(0, 0, sz.x, e), Color(_sfx_col, a2))
				draw_rect(Rect2(0, sz.y - e, sz.x, e), Color(_sfx_col, a2))
				draw_rect(Rect2(0, 0, e, sz.y), Color(_sfx_col, a2))
				draw_rect(Rect2(sz.x - e, 0, e, sz.y), Color(_sfx_col, a2))
			"out":
				draw_rect(Rect2(Vector2.ZERO, sz), Color(_sfx_col.darkened(0.7), 0.85))
			"in":
				draw_rect(Rect2(Vector2.ZERO, sz), Color(_sfx_col.lightened(0.5), 0.6 * k * k))

	# Inside a smoke: the view is mostly blocked.
	var smoke: AbilityWorld.SmokeCloud = world.smoke_at(player.camera.global_position) if world else null
	if smoke != null:
		# The screen takes the colour of the smoke you're standing in.
		var haze := Color(0.5, 0.54, 0.6) if smoke.color == AbilityWorld.SmokeCloud.GREY else smoke.color.darkened(0.2)
		draw_rect(Rect2(Vector2.ZERO, sz), Color(haze, 0.88))

	if not player.health.alive:
		_draw_death(sz, u)
		_draw_feed(sz, u)
		return

	_draw_anchor_info(sz, u)
	_draw_held_hint(sz, u)

	# Looking through a reflex sight (rifles / SMGs)
	# Sights are drawn on the real aim point (aim_c), the same spot as the hip crosshair.
	var sight := w.sight_id()
	if (w.is_reflex_view() or w.is_iron_view() or w.is_scoped()) and sight in GunSights.IDS:
		var sws: WeaponState = w.state()
		GunSights.draw(self, sight, aim_c, u, sz, Time.get_ticks_msec() / 1000.0, sws.ammo, int(sws.def.get("mag", 0)))
	elif w.is_reflex_view():
		_draw_reflex(aim_c, u, sz)
	elif w.is_iron_view():
		_draw_iron(aim_c, u, sz)
	# Scope overlay
	elif w.is_scoped():
		var sc := aim_c
		var rad := sz.y * 0.47
		var col := Color(0, 0, 0, 1)
		draw_rect(Rect2(0, 0, sc.x - rad, sz.y), col)
		draw_rect(Rect2(sc.x + rad, 0, sz.x - sc.x - rad, sz.y), col)
		draw_rect(Rect2(0, 0, sz.x, maxf(sc.y - rad, 0.0)), col)
		draw_rect(Rect2(0, sc.y + rad, sz.x, maxf(sz.y - sc.y - rad, 0.0)), col)
		var ring_w := rad * 0.6
		draw_arc(sc, rad + ring_w * 0.5, 0, TAU, 96, col, ring_w, true)
		draw_line(Vector2(sc.x - rad, sc.y), Vector2(sc.x + rad, sc.y), Color(0, 0, 0, 0.9), 1.5 * u)
		draw_line(Vector2(sc.x, sc.y - rad), Vector2(sc.x, sc.y + rad), Color(0, 0, 0, 0.9), 1.5 * u)
		draw_circle(sc, 2.0 * u, Color(1, 0.2, 0.2))
	elif not w.is_iron_view():
		_draw_crosshair(aim_c, u, sz)

	# Hit marker: an X that pops out from the crosshair and fades (head = gold, kill = larger red, held longer).
	if _hit_t > 0.0:
		var dur := KILL_HIT_TIME if _hit_kill else HIT_TIME
		var k := clampf(_hit_t / dur, 0.0, 1.0)
		var pop := 1.0 + 0.55 * pow(k, 3.0)
		var s := (8.0 + (7.0 if _hit_kill else 0.0)) * u * pop
		var g := (5.0 + (3.0 if _hit_kill else 0.0)) * u * pop
		var fade := minf(k * 2.5, 1.0)
		var col2 := Color(_hit_color, fade)
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			var dn: Vector2 = d.normalized()
			draw_line(aim_c + d * g, aim_c + d * (g + s), Color(0, 0, 0, 0.55 * fade), 4.6 * u, true)
			draw_line(aim_c + d * g, aim_c + d * (g + s), col2, 2.6 * u, true)

	# Damage direction: a chevron on a ring round the crosshair, pointing at where the shot came from.
	# The angle is worked out every frame, so it stays on the shooter as you turn.
	for d in _dmg_dirs:
		var to_src: Vector3 = d.src - player.global_position
		var fwd := -player.global_transform.basis.z
		var right := player.global_transform.basis.x
		var ang := atan2(to_src.dot(right), to_src.dot(fwd)) - PI * 0.5
		var alpha := clampf(d.t / 1.4, 0.0, 1.0)
		var dir := Vector2.from_angle(ang)
		var side := Vector2(-dir.y, dir.x)
		var base_p := c + dir * 150.0 * u
		var tip := base_p + dir * 22.0 * u
		var wing := 15.0 * u
		var poly := PackedVector2Array([tip, base_p + side * wing - dir * 6.0 * u, base_p + dir * 5.0 * u, base_p - side * wing - dir * 6.0 * u])
		draw_colored_polygon(poly, Color(1, 0.15, 0.1, 0.85 * alpha))
		draw_arc(c, 150.0 * u, ang - 0.38, ang + 0.38, 18, Color(1, 0.15, 0.1, 0.35 * alpha), 3.0 * u, true)

	# --- Bottom-left: health & armor --------------------------------------------
	var hp := player.health.health
	var ar := player.health.armor
	var base := Vector2(28 * u, sz.y - 34 * u)
	_text(base, str(hp), int(46 * u), Color(1, 1, 1) if hp > 30 else Color(1, 0.35, 0.3))
	var bar_x := base.x + 88 * u
	var bar_w := 160.0 * u
	draw_rect(Rect2(bar_x, base.y - 22 * u, bar_w, 9 * u), Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar_x, base.y - 22 * u, bar_w * hp / float(player.health.max_health), 9 * u), Color(0.92, 0.95, 0.97))
	if player.health.max_armor > 0 or ar > 0:
		var maxa := maxf(player.health.max_armor, 1.0)
		draw_rect(Rect2(bar_x, base.y - 8 * u, bar_w, 6 * u), Color(0, 0, 0, 0.45))
		draw_rect(Rect2(bar_x, base.y - 8 * u, bar_w * ar / maxa, 6 * u), Color(0.35, 0.85, 1.0))
		_text(Vector2(bar_x + bar_w + 10 * u, base.y - 4 * u), "%d" % ar, int(18 * u), Color(0.5, 0.88, 1.0))

	# Status effects
	var tags := []
	if player.status.has("slow"):
		tags.append(["SLOWED", Color(0.6, 0.8, 1.0)])
	if player.status.has("stim"):
		tags.append(["STIM", Color(0.4, 1.0, 0.6)])
	if player.status.has("heal"):
		tags.append(["HEALING", Color(0.5, 1.0, 0.7)])
	if player.status.has("concuss"):
		tags.append(["DAZED", Color(1.0, 0.75, 0.4)])
	if player.status.has("nearsight"):
		tags.append(["NEARSIGHTED", Color(0.75, 0.6, 1.0)])
	if player.status.has("channel"):
		tags.append(["TELEPORTING", Color(0.8, 0.7, 1.0)])
	if player.drone != null and is_instance_valid(player.drone):
		if player.drone.has_meta("guided"):
			tags.append(["RECON BOLT — aim to steer. You are exposed!", Color(0.5, 0.85, 1.0)])
		else:
			tags.append(["DRONE — move to fly, look to turn, FIRE to tag. You are exposed!", Color(1.0, 0.75, 0.35)])
	for i in tags.size():
		_text(Vector2(28 * u, sz.y - 84 * u - i * 20 * u), tags[i][0], int(15 * u), tags[i][1])
	if player.kit and not Settings.use_touch_ui():
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_draw_ability_bar(player.kit, Vector2(28 * u, sz.y - 150 * u - tags.size() * 20 * u), u)

	# --- Bottom-centre: weapon & ammo -------------------------------------------
	if st:
		var ammo_text := "" if st.is_melee() else "%d" % st.ammo
		var res_text := "" if st.is_melee() else " / %d" % st.reserve
		var wpos := Vector2(c.x - 140 * u, sz.y - 30 * u)
		var name_pos := Vector2(c.x - 150 * u, sz.y - 72 * u)
		if Settings.use_touch_ui():
			# The weapon slots sit along the bottom centre on phones: keep the ammo clear of them.
			wpos = Vector2(sz.x * 0.745 - 60 * u, sz.y * 0.835)
			name_pos = Vector2(sz.x * 0.745 - 150 * u, sz.y * 0.835 - 42 * u)
		var low := not st.is_melee() and st.ammo <= int(st.def.get("mag", 1)) * 0.25
		_text(wpos, ammo_text, int(40 * u), Color(1, 0.4, 0.3) if low else Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT, 140 * u)
		_text(wpos + Vector2(142 * u, 0), res_text, int(22 * u), Color(1, 1, 1, 0.7))
		_text(name_pos, st.def.get("name", "").to_upper(), int(16 * u),
			Color(1, 1, 1, 0.75), HORIZONTAL_ALIGNMENT_CENTER, 300 * u)
		if st.reloading:
			var t := 1.0 - st.reload_left / maxf(float(st.def.get("reload_time", 1.0)), 0.01)
			draw_arc(aim_c, 26 * u, -PI * 0.5, -PI * 0.5 + TAU * t, 40, Color(1, 1, 1, 0.85), 3.0 * u, true)
			_text(aim_c + Vector2(-60 * u, 52 * u), "RELOADING", int(14 * u), Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_CENTER, 120 * u)

	# Weapon list (top-centre, PC only): on phones the slot buttons show the loadout instead;
	# hidden in matches, where the round timer lives there.
	for i in (0 if player.match_mode or Settings.use_touch_ui() else 3):
		var s2: WeaponState = w.slots[i]
		if s2 == null:
			continue
		var x := c.x + (i - 1) * 150 * u
		var col3 := Color(1, 1, 1, 0.95) if i == w.current else Color(1, 1, 1, 0.4)
		_text(Vector2(x - 70 * u, 26 * u), s2.def.get("name", ""), int(15 * u), col3, HORIZONTAL_ALIGNMENT_CENTER, 140 * u)
		if i == w.current:
			draw_rect(Rect2(x - 40 * u, 32 * u, 80 * u, 2.5 * u), Color(1, 0.35, 0.3))

	_draw_feed(sz, u)

	if _toast_t > 0.0:
		_text(Vector2(0, sz.y * 0.22), _toast, int(22 * u), Color(1, 1, 1, minf(_toast_t, 1.0)), HORIZONTAL_ALIGNMENT_CENTER, sz.x)

	if _kb_t > 0.0:
		var pl: Array = KillBanner.placement()
		var age := KillBanner.SHOW_TIME - _kb_t
		KillBanner.draw_badge(self, (pl[0] as Vector2) * sz, KillBanner.RADIUS * float(pl[1]) * sz.y / 720.0, _kb_head,
			clampf(_kb_t / 0.35, 0.0, 1.0), _kb_count, age / 0.15)
	if Settings.show_fps:
		# FPS, frame time, slowest recent frame, hitches and what the GPU is drawing: screenshot this when reporting lag.
		var line := PerfGovernor.current.status_line() if PerfGovernor.current else "%d FPS" % Engine.get_frames_per_second()
		# Drag it anywhere in Settings > Edit button layout.
		var fp: Array = FpsLine.placement()
		FpsLine.draw(self, _font, (fp[0] as Vector2) * sz, FpsLine.RADIUS * float(fp[1]) * u, line)
	if Net.is_client():
		# Your connection to the host: green under 80 ms, yellow under 150, red above.
		var ping := Net.my_ping
		var pc := Color(0.5, 1, 0.6) if ping < 80 else (Color(1, 0.85, 0.4) if ping < 150 else Color(1, 0.45, 0.4))
		_text(Vector2(sz.x - 330 * u, 22 * u), "PING %d ms" % ping, int(14 * u), Color(pc, 0.85))
	if not player.match_mode:
		_text(Vector2(12 * u, 44 * u), "TRAINING  •  CREDITS: MAX", int(14 * u), Color(0.45, 1.0, 0.65, 0.85))


## Four ability tiles like Valorant's: icon, charge pips (or ultimate progress) above, key tab below.
func _draw_ability_bar(k, origin: Vector2, u: float) -> void:
	var keys := [["C", "Z"], ["Q", "X"], ["E", "E"], ["X", "V"]]   # slot, keyboard key
	var size := 48.0 * u
	var gap := 9.0 * u
	var agent_id := str(k.agent.get("id", ""))
	_text(origin + Vector2(0, -16 * u), str(k.agent.get("name", "")).to_upper(), int(12 * u), Color(1, 1, 1, 0.7))
	for i in keys.size():
		var slot: String = keys[i][0]
		var r := Rect2(origin + Vector2(i * (size + gap), 0), Vector2(size, size))
		var usable: bool = k.can_use(slot)
		var ult: bool = slot == "X"
		var edge := Color(1, 1, 1, 0.8) if usable else Color(1, 1, 1, 0.18)
		if ult and k.ult_ready():
			edge = Color(1, 0.85, 0.4)
		draw_rect(r, Color(0.04, 0.05, 0.08, 0.74))
		var tex := GameData.ability_icon(agent_id, slot)
		if tex:
			draw_texture_rect(tex, r.grow(-7.0 * u), false, Color(1, 1, 1, 0.96 if usable else 0.3))
		draw_rect(r, edge, false, 2.0 * u)
		if ult:
			var frac := 1.0 if k.ult_ready() else clampf(float(k.ult_points) / maxf(float(k.ult_needed()), 1.0), 0.0, 1.0)
			draw_rect(Rect2(r.position + Vector2(0, -8 * u), Vector2(size, 4 * u)), Color(1, 1, 1, 0.18))
			draw_rect(Rect2(r.position + Vector2(0, -8 * u), Vector2(size * frac, 4 * u)), Color(1, 0.85, 0.4))
		else:
			var have := int(k.charges[slot])
			var cap := maxi(int(k.max_charges(slot)), 1)
			var pw := minf(size / cap - 3.0 * u, 12.0 * u)
			for j in cap:
				draw_rect(Rect2(r.position + Vector2(j * (pw + 3.0 * u), -8 * u), Vector2(pw, 4 * u)),
					Color(1, 1, 1, 0.92) if j < have else Color(1, 1, 1, 0.2))
		var tab := Rect2(Vector2(r.get_center().x - 10 * u, r.end.y - 1 * u), Vector2(20 * u, 15 * u))
		draw_rect(tab, Color(0.04, 0.05, 0.08, 0.92))
		draw_rect(tab, edge, false, 1.5 * u)
		_text(tab.position + Vector2(0, 12 * u), str(keys[i][1]), int(12 * u), Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, tab.size.x)


## The view through the reflex sight: the dark hood frame around a clear window, the sight's
## body below it, and a green circle-dot reticle in the middle. No normal crosshair.
const RETICLE_GREEN := Color(0.25, 1.0, 0.45)
var _frame_box: StyleBoxFlat
var _base_box: StyleBoxFlat

func _draw_reflex(c: Vector2, u: float, sz: Vector2) -> void:
	var ww := sz.y * 0.66
	var wh := sz.y * 0.5
	var border := sz.y * 0.075
	var win := Rect2(c - Vector2(ww, wh) * 0.5, Vector2(ww, wh))
	if _frame_box == null:
		_frame_box = StyleBoxFlat.new()
		_frame_box.draw_center = false
		_frame_box.bg_color = Color(0, 0, 0, 0)
		_frame_box.border_color = Color(0.05, 0.05, 0.06, 0.96)
		_frame_box.shadow_color = Color(0.02, 0.02, 0.03, 0.55)
		_frame_box.anti_aliasing_size = 2.0
		_base_box = StyleBoxFlat.new()
		_base_box.bg_color = Color(0.06, 0.06, 0.07, 0.97)
		_base_box.shadow_color = Color(0.02, 0.02, 0.03, 0.5)
	_frame_box.set_border_width_all(int(border))
	_frame_box.set_corner_radius_all(int(sz.y * 0.08))
	_frame_box.shadow_size = int(sz.y * 0.04)
	# Soft out-of-focus edge: the frame is right in front of your eye.
	draw_style_box(_frame_box, win.grow(border))
	# Sight body / dial below the window.
	var bw := ww * 0.62
	_base_box.set_corner_radius_all(int(sz.y * 0.05))
	_base_box.shadow_size = int(sz.y * 0.03)
	draw_style_box(_base_box, Rect2(Vector2(c.x - bw * 0.5, win.end.y + border * 0.4), Vector2(bw, sz.y - win.end.y)))
	# Faint glass tint inside the window.
	draw_rect(win, Color(0.6, 0.8, 0.85, 0.05))
	# Reticle: glowing circle with a centre dot and four short ticks.
	var r := 13.0 * u
	draw_arc(c, r, 0, TAU, 48, Color(RETICLE_GREEN, 0.25), 5.0 * u, true)
	draw_arc(c, r, 0, TAU, 48, RETICLE_GREEN, 2.0 * u, true)
	for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		draw_line(c + d * r * 0.45, c + d * r * 0.85, RETICLE_GREEN, 1.6 * u, true)
	draw_circle(c, 2.0 * u, Color(RETICLE_GREEN, 0.35))
	draw_circle(c, 1.2 * u, RETICLE_GREEN)


## Pistol iron sights seen from behind the slide: the slide fills the lower screen, the rear
## sight is two blocks with a notch between them and the front post stands centred in it.
func _draw_iron(c: Vector2, u: float, sz: Vector2) -> void:
	# Everything is placed from the screen centre `c`, the same point the hip crosshair marks and
	# the shot goes to: the white dot on the front post sits exactly there on every screen shape.
	var steel := Color(0.07, 0.075, 0.085, 0.98)
	var edge := Color(0.26, 0.28, 0.31, 0.9)
	var skin := Color(0.84, 0.64, 0.54, 1.0)
	var sy := sz.y
	var pw := sy * 0.011                       # front post width
	var post_top := c.y - pw * 0.5             # dot centre == c
	var gap := sy * 0.022                      # half-width of the rear notch
	var bw := sy * 0.05
	var bh := sy * 0.05
	var rear_top := post_top                   # rear sight top level with the post top
	var slide_top := rear_top + bh * 0.6
	# Slide: narrow at the sights, widening down to the bottom of the screen.
	var sl := PackedVector2Array([
		Vector2(c.x - sy * 0.13, sy), Vector2(c.x - sy * 0.065, slide_top),
		Vector2(c.x + sy * 0.065, slide_top), Vector2(c.x + sy * 0.13, sy)])
	draw_colored_polygon(sl, steel)
	draw_line(sl[1], sl[2], edge, 2.0 * u)
	# Hands wrap the grip low on the screen.
	for sx in [-1.0, 1.0]:
		var hc := Vector2(c.x + sx * sy * 0.17, sy * 0.99)
		draw_set_transform(hc, sx * 0.35, Vector2(0.8, 1.0))
		draw_circle(Vector2.ZERO, sy * 0.08, skin)
		draw_circle(Vector2(0, -sy * 0.03), sy * 0.055, skin.lightened(0.06))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Rear sight: two blocks with the notch between them.
	draw_rect(Rect2(c.x - gap - bw, rear_top, bw, bh), steel)
	draw_rect(Rect2(c.x + gap, rear_top, bw, bh), steel)
	draw_line(Vector2(c.x - gap - bw, rear_top), Vector2(c.x - gap, rear_top), edge, 1.5 * u)
	draw_line(Vector2(c.x + gap, rear_top), Vector2(c.x + gap + bw, rear_top), edge, 1.5 * u)
	# Front post in the notch, white dot on top = the aim point.
	draw_rect(Rect2(c.x - pw * 0.5, post_top, pw, bh * 1.1), steel)
	draw_circle(c, pw * 0.42, Color(1, 1, 1, 0.95))
	draw_rect(Rect2(0, 0, sz.x, sz.y), Color(0, 0, 0, 0.08))


func _draw_crosshair(c: Vector2, u: float, sz: Vector2) -> void:
	var st := player.weapons.state()
	if st == null or st.is_melee():
		draw_circle(c, 2.0 * u, Color(1, 1, 1, 0.9))
		return
	# Convert spread angle to screen pixels so the crosshair shows real accuracy.
	var spread := player.weapons.crosshair_spread()
	var fov := deg_to_rad(player.camera.fov)
	var px := tan(deg_to_rad(spread)) / tan(fov * 0.5) * sz.y * 0.5
	var gap := clampf(px, 4.0 * u, 140.0 * u)
	var len := 7.0 * u
	var th := 2.0 * u
	var col := Color(0.4, 1.0, 0.75, 0.95)
	var out := Color(0, 0, 0, 0.6)
	for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		var a: Vector2 = c + d * gap
		var b: Vector2 = c + d * (gap + len)
		draw_line(a, b, out, th + 2.0 * u)
		draw_line(a, b, col, th)
	draw_circle(c, 1.4 * u, col)


func _draw_feed(sz: Vector2, u: float) -> void:
	var y := 70.0 * u
	var fs := int(15 * u)
	for f in _feed:
		var a := clampf(f.t, 0.0, 1.0)
		var gap := 10.0 * u
		var icon_w := 52.0 * u if f.kind != "" else _font.get_string_size(f.weapon, HORIZONTAL_ALIGNMENT_LEFT, -1, int(12 * u)).x
		var att_w := _font.get_string_size(f.att, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var vic_w := _font.get_string_size(f.vic, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var hs_w := 18.0 * u if f.hs else 0.0
		var wall_w := 18.0 * u if f.wall else 0.0
		var tw: float = att_w + gap + icon_w + gap + hs_w + wall_w + vic_w
		var x := sz.x - tw - 90 * u
		var bg := Color(0.1, 0.1, 0.12, 0.55 * a)
		if f.death:
			bg = Color(0.75, 0.12, 0.12, 0.55 * a)
		elif f.has("enemy_kill"):
			bg = Color(0.1, 0.3, 0.45, 0.55 * a) if f.enemy_kill else Color(0.45, 0.12, 0.1, 0.5 * a)
		draw_rect(Rect2(x - 10 * u, y - 18 * u, tw + 20 * u, 26 * u), bg)
		if f.mine and not f.death:
			draw_rect(Rect2(x - 10 * u, y - 18 * u, 3 * u, 26 * u), Color(1, 0.85, 0.3, a))
		var cx := x
		_text(Vector2(cx, y), f.att, fs, Color(1, 1, 1, a))
		cx += att_w + gap
		if f.kind != "":
			var ir := Rect2(cx, y - 16 * u, icon_w, 20 * u)
			WeaponIcons.draw(self, Rect2(ir.position + Vector2(1, 1) * u, ir.size), f.kind, Color(0, 0, 0, 0.6 * a))
			WeaponIcons.draw(self, ir, f.kind, Color(1, 1, 1, 0.95 * a))
		else:
			_text(Vector2(cx, y - 2 * u), f.weapon, int(12 * u), Color(1, 1, 1, 0.8 * a))
		cx += icon_w + gap
		if f.wall:
			# Wall-bang: two stacked bars.
			draw_rect(Rect2(cx + 3 * u, y - 14 * u, 3.0 * u, 16 * u), Color(0.8, 0.85, 0.9, a))
			draw_rect(Rect2(cx + 9 * u, y - 14 * u, 3.0 * u, 16 * u), Color(0.8, 0.85, 0.9, a))
			cx += wall_w
		if f.hs:
			# Headshot: ringed dot, gold.
			var hc := Vector2(cx + 7 * u, y - 6 * u)
			draw_arc(hc, 6.0 * u, 0.0, TAU, 20, Color(1, 0.85, 0.25, a), 2.0 * u, true)
			draw_circle(hc, 2.2 * u, Color(1, 0.85, 0.25, a))
			cx += hs_w
		_text(Vector2(cx, y), f.vic, fs, Color(1, 1, 1, a))
		y += 32 * u


func _draw_death(sz: Vector2, u: float) -> void:
	if player.match_mode:
		_text(Vector2(0, sz.y * 0.2), "ELIMINATED", int(30 * u), Color(1, 0.35, 0.3, 0.85), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
		return
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.25, 0.0, 0.0, 0.35))
	_text(Vector2(0, sz.y * 0.42), "ELIMINATED", int(48 * u), Color(1, 0.35, 0.3), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
	_text(Vector2(0, sz.y * 0.5), "Respawning in %.1f" % player.respawn_seconds_left(), int(22 * u),
		Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, sz.x)
