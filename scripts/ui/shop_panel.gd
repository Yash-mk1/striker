class_name ShopPanel
extends Control
## SHOP (lobby header): four skin crates. Tap one to see it turn, what it can drop and the chances; OPEN pays with Core Bits
## and plays the opening: the crate shakes, the lid swings up, and the gun rises out wearing its new skin.
## One crate = one skin for one gun. The drop is saved before the animation (see Online).

const YELLOW := Color(1.0, 0.9, 0.12)
const INK := Color(0.05, 0.06, 0.09)
const GOLD := Color(1, 0.82, 0.35)

var crate := "common"
var drop: Dictionary = {}              # what the last crate gave (while its reveal is on screen)
var _busy := false
var _note := ""                        # why the last try to open failed
var _vp: SubViewport
var _turn: Node3D                      # turns slowly
var _crate_node: Node3D
var _lid: Node3D
var _gun: Node3D
var _light: OmniLight3D
var _ring: MeshInstance3D
var _halo: MeshInstance3D
var _beam: MeshInstance3D
var _sparks: CPUParticles3D
var _coins: Label
var _info: VBoxContainer
var _cards: Dictionary = {}
var _tw: Tween
var _drag := false


static func open(parent: Node, first := "common") -> ShopPanel:
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	var s := ShopPanel.new()
	s.name = "ShopPanel"
	s.crate = first
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


static func box(col: Color, radius := 10, border := Color.TRANSPARENT, width := 0, pad := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(radius)
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_content_margin_all(pad)
	return sb


static func label(text: String, font := 18, col := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", font)
	l.add_theme_color_override("font_color", col)
	return l


static func button(text: String, h: int, font: int, bg: Color, ink := Color.WHITE) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", font)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("normal", box(bg, 11, Color.TRANSPARENT, 0, 8))
	b.add_theme_stylebox_override("disabled", box(Color(0.16, 0.18, 0.22), 11, Color.TRANSPARENT, 0, 8))
	for st in ["hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(st, box(bg.lightened(0.25), 11, Color.TRANSPARENT, 0, 8))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.55))
	return b


## Core Bits: glyph + balance, also used in the lobby header.
static func coin_pill(font := 20) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.name = "CoinPill"
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_theme_constant_override("separation", 7)
	var g := ModeGlyph.new("corebit", GOLD)
	g.custom_minimum_size = Vector2(font + 4, font + 4)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(g)
	var l := label(number(Crates.coins()), font, GOLD)
	l.name = "Coins"
	h.add_child(l)
	return h


## 12345 -> "12,345"
static func number(n: int) -> String:
	var s := str(n)
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.05, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# The stage fills the screen behind everything.
	var vc := SubViewportContainer.new()
	vc.name = "Stage"
	vc.stretch = true
	vc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vc.gui_input.connect(_on_drag)
	add_child(vc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X if Settings.quality >= 2 else Viewport.MSAA_DISABLED
	vc.add_child(_vp)
	_build_stage()

	var m := MarginContainer.new()
	m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 44)
	for side in ["top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 18)
	add_child(m)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 10)
	m.add_child(col)

	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("separation", 20)
	col.add_child(head)
	var back := button("BACK", 50, 18, Color(0.13, 0.15, 0.2))
	back.name = "BackButton"
	back.custom_minimum_size.x = 130
	back.pressed.connect(queue_free)
	back.add_to_group("go_back")
	head.add_child(back)
	head.add_child(label("SHOP  •  SKIN CRATES", 30, Color(1.0, 0.86, 0.6)))
	var fill := Control.new()
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(fill)
	var pill := coin_pill(28)
	_coins = pill.get_node("Coins")
	head.add_child(pill)

	var mid := HBoxContainer.new()
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.alignment = BoxContainer.ALIGNMENT_END
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(mid)
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(400, 0)
	side.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	side.add_theme_stylebox_override("panel", box(Color(0.05, 0.07, 0.11, 0.88), 16, Color.TRANSPARENT, 0, 18))
	mid.add_child(side)
	_info = VBoxContainer.new()
	_info.name = "Info"
	_info.add_theme_constant_override("separation", 7)
	side.add_child(_info)

	var row := HBoxContainer.new()
	row.name = "CrateCards"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 14)
	col.add_child(row)
	for id in Crates.TIERS:
		var c := _card(id)
		row.add_child(c)
		_cards[id] = c
	show_crate(crate)
	Online.changed.connect(_on_online)
	Online.sync()


## The server answered: new balance or skins. Not in the middle of an opening.
func _on_online() -> void:
	if not _busy and drop.is_empty():
		_refresh()


func _card(id: String) -> Button:
	var b := Button.new()
	b.name = "Crate_" + id
	b.custom_minimum_size = Vector2(0, 142)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(show_crate.bind(id))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/icons/crates/crate_%s.png" % id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(142, 0)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pic)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	v.add_child(label(Crates.RARITY[id].name, 21, Crates.RARITY[id].color))
	var price := HBoxContainer.new()
	price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price.add_theme_constant_override("separation", 6)
	var g := ModeGlyph.new("corebit", GOLD)
	g.custom_minimum_size = Vector2(20, 20)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	price.add_child(g)
	price.add_child(label(number(int(Crates.CRATES[id].price)), 20, GOLD))
	v.add_child(price)
	return b


# ------------------------------------------------------------------ side panel

## Picks a crate: puts it on the stage with what it can drop.
func show_crate(id: String) -> void:
	if _busy:
		return
	crate = id
	_note = ""
	drop = {}
	if _tw:
		_tw.kill()
	_place_crate()
	_refresh()


func _refresh() -> void:
	_coins.text = number(Crates.coins())
	for id in _cards:
		var col: Color = Crates.RARITY[id].color
		var on: bool = id == crate
		var sb := box(Color(col.r * 0.13, col.g * 0.13, col.b * 0.13 + 0.03, 0.94) if not on else Color(col.r * 0.26, col.g * 0.26, col.b * 0.26 + 0.03, 0.97),
			14, col if on else Color(col, 0.3), 3 if on else 1)
		for st in ["normal", "hover", "pressed", "focus", "hover_pressed", "disabled"]:
			_cards[id].add_theme_stylebox_override(st, sb)
		_cards[id].disabled = _busy
	for c in _info.get_children():
		_info.remove_child(c)
		c.queue_free()
	if not drop.is_empty():
		_fill_drop()
	else:
		_fill_crate()


func _fill_crate() -> void:
	var r: Dictionary = Crates.RARITY[crate]
	_info.add_child(label(r.name + " CRATE", 30, r.color))
	_info.add_child(label("One skin for one gun. No duplicates.", 16, Color(1, 1, 1, 0.65)))
	var odds := Crates.odds(crate)
	for t in Crates.CRATES[crate].odds:
		var row := HBoxContainer.new()
		row.name = "Odds_" + t
		row.add_theme_constant_override("separation", 10)
		var pc := label("%d%%" % roundi(odds.get(t, 0.0)), 22, Crates.RARITY[t].color)
		pc.custom_minimum_size = Vector2(62, 0)
		row.add_child(pc)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.add_child(label(Crates.RARITY[t].name + ("" if odds.has(t) else "  •  ALL OWNED"), 15, Crates.RARITY[t].color))
		var names := []
		for f in GunSkins.ORDER:
			if GunSkins.rarity(f) == t:
				names.append(GunSkins.FINISHES[f].name)
		var nl := label(", ".join(names), 16, Color(1, 1, 1, 0.85))
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.custom_minimum_size = Vector2(290, 0)
		v.add_child(nl)
		row.add_child(v)
		_info.add_child(row)
	var price := int(Crates.CRATES[crate].price)
	var short := price - Crates.coins()
	var b := button("", 66, 24, YELLOW, INK)
	b.name = "OpenButton"
	if _busy:
		b.text = "OPENING..."
	elif odds.is_empty():
		b.text = "YOU OWN IT ALL"
	elif short > 0:
		b.text = "%s MORE CB" % number(short)
	else:
		b.text = "OPEN  •  %s CB" % number(price)
	b.disabled = _busy or not Crates.can_open(crate)
	b.pressed.connect(open_crate)
	_info.add_child(b)
	var tip := label("Earn CB by playing: every match pays as many as its XP.", 14, Color(1, 1, 1, 0.5))
	tip.name = "Tip"
	if _note != "" and not _busy:
		tip.text = _note
		tip.add_theme_color_override("font_color", Color(1.0, 0.62, 0.45))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_child(tip)


func _fill_drop() -> void:
	var r: Dictionary = Crates.RARITY[drop.tier]
	_info.add_child(label("NEW  •  " + r.name, 20, r.color))
	_info.add_child(label(str(GunSkins.FINISHES[drop.finish].name).to_upper(), 36))
	_info.add_child(label("for the %s" % GameData.weapon(drop.gun).get("name", drop.gun), 22, Color(1, 1, 1, 0.8)))
	var eq := button("EQUIP", 62, 25, YELLOW, INK)
	eq.name = "EquipButton"
	eq.pressed.connect(func():
		GunSkins.select(drop.gun, drop.finish)
		Sfx.play("equip")
		eq.text = "EQUIPPED"
		eq.disabled = true)
	_info.add_child(eq)
	var again := button("BACK TO CRATES", 52, 18, Color(0.13, 0.15, 0.2))
	again.name = "AgainButton"
	again.pressed.connect(func(): show_crate(crate))
	_info.add_child(again)


# ------------------------------------------------------------------ opening

func open_crate() -> void:
	if _busy or not Crates.can_open(crate):
		return
	_note = ""
	if Online.enabled:
		_busy = true
		_refresh()
		Online.open_crate(crate, _opened)
	else:
		_opened(Crates.open(crate))


## The crate is paid and `got` {gun, finish, tier} is yours: show it. Or {error}: say why not.
func _opened(got: Dictionary) -> void:
	if got.is_empty() or got.has("error"):
		_busy = false
		_note = str(got.get("error", ""))
		_refresh()
		return
	if not GunSkins.FINISHES.has(got.finish) or GameData.weapon(got.gun).is_empty():
		_busy = false
		_note = "You won a skin this version doesn't have yet. Update IRONX to see it."
		_refresh()
		return
	_busy = true
	_refresh()
	Sfx.play("buy")
	var col: Color = Crates.RARITY[got.tier].color
	_turn.rotation.y = wrapf(_turn.rotation.y, -PI, PI)
	_tw = create_tween()
	_tw.tween_property(_turn, "rotation:y", -0.35, 0.3).set_trans(Tween.TRANS_SINE)
	# Shake, harder each time
	for i in 9:
		var a := 0.02 + 0.007 * i
		_tw.tween_property(_crate_node, "rotation:z", a if i % 2 == 0 else -a, 0.06)
	_tw.tween_property(_crate_node, "rotation:z", 0.0, 0.05)
	# The light tells the rarity before the gun shows
	_tw.tween_callback(func():
		Sfx.play("ab_ult" if got.tier == "legendary" else "ab_charge")
		_light.light_color = col
		(_beam.material_override as StandardMaterial3D).albedo_color = Color(col, 0.0)
		_beam.visible = true
		_sparks.color = col
		_sparks.restart()
		_sparks.emitting = true)
	_tw.tween_property(_lid, "rotation:x", deg_to_rad(-112), 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_light, "light_energy", 5.0, 0.3)
	_tw.parallel().tween_property(_beam, "material_override:albedo_color:a", 0.5, 0.3)
	_tw.tween_callback(func():
		_place_gun(got)
		Sfx.play("round_win" if got.tier in ["epic", "legendary"] else "agent_lock"))
	_tw.tween_interval(0.02)
	_tw.tween_method(_rise, 0.0, 1.0, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.parallel().tween_property(_crate_node, "position:y", -2.6, 0.75).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN).set_delay(0.15)
	_tw.parallel().tween_property(_beam, "material_override:albedo_color:a", 0.0, 0.7).set_delay(0.1)
	_tw.parallel().tween_property(_light, "light_energy", 0.8, 0.7)
	_tw.tween_callback(func():
		_busy = false
		_crate_node.visible = false
		drop = got
		_tint(col)
		_refresh())


func _rise(k: float) -> void:
	if is_instance_valid(_gun):
		_gun.position.y = lerpf(0.25, 0.42, k)
		_gun.scale = Vector3.ONE * _gun.get_meta("full") * lerpf(0.25, 1.0, k)


func _place_gun(got: Dictionary) -> void:
	var model := ModelFactory.weapon_for(GameData.weapon(got.gun))
	if model == null:
		return
	ViewmodelLook.apply(model, got.gun, got.finish)
	SkinFx.attach(model, got.gun, got.finish)
	var b := SkinsPanel._bounds(model)
	_gun = Node3D.new()
	_gun.name = "DropGun"
	_gun.rotation_degrees.y = 90
	_gun.add_child(model)
	model.position = -b.get_center()
	_gun.set_meta("full", 1.45 / maxf(maxf(b.size.x, maxf(b.size.y, b.size.z)), 0.05))
	_turn.add_child(_gun)
	_rise(0.0)


# ------------------------------------------------------------------ stage

func _place_crate() -> void:
	for n in [_crate_node, _gun]:
		if is_instance_valid(n):
			n.queue_free()
	_gun = null
	_beam.visible = false
	_light.light_energy = 0.8
	_crate_node = make_crate(crate)
	_lid = _crate_node.get_node("Hinge")
	_turn.add_child(_crate_node)
	_turn.rotation.y = -0.5
	_tint(Crates.RARITY[crate].color)


func _tint(col: Color) -> void:
	_light.light_color = col
	(_halo.material_override as StandardMaterial3D).albedo_color = Color(col, 0.34)
	_ring.material_override = WorldStyle.emissive(col, 1.6)


## The crate with its lid on a hinge along the back edge.
static func make_crate(id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Crate"
	root.add_child((load("res://models/crates/crate_%s_body.glb" % id) as PackedScene).instantiate())
	var hinge := Node3D.new()
	hinge.name = "Hinge"
	hinge.position = Vector3(0, 0.57, -0.38)
	var lid := (load("res://models/crates/crate_%s_lid.glb" % id) as PackedScene).instantiate() as Node3D
	lid.position = -hinge.position
	hinge.add_child(lid)
	root.add_child(hinge)
	return root


static func crate_lights(vp: Node, bg := true) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR if bg else Environment.BG_CLEAR_COLOR
	env.background_color = Color(0.045, 0.05, 0.075)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.68, 0.82)
	env.ambient_light_energy = 0.75
	# Something for the metal to mirror
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.75, 0.8, 0.95)
	sm.sky_horizon_color = Color(0.5, 0.52, 0.6)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.07)
	sm.ground_horizon_color = Color(0.3, 0.3, 0.36)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = Settings.quality >= 1 and bg
	env.glow_intensity = 0.55
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for l in [[Vector3(-42, 32, 0), 1.7, Color(1, 0.96, 0.9)], [Vector3(-15, -140, 0), 0.9, Color(0.6, 0.75, 1.0)]]:
		var d := DirectionalLight3D.new()
		d.rotation_degrees = l[0]
		d.light_energy = l[1]
		d.light_color = l[2]
		vp.add_child(d)


func _build_stage() -> void:
	crate_lights(_vp)
	var cam := Camera3D.new()
	cam.fov = 32
	# Aimed right of and below the crate, so it stands left of the side panel and above the cards.
	cam.look_at_from_position(Vector3(0.62, 1.15, 3.9), Vector3(0.62, 0.13, 0), Vector3.UP)
	_vp.add_child(cam)
	_turn = Node3D.new()
	_turn.name = "Turntable"
	_vp.add_child(_turn)
	_halo = _glow_quad(Vector2(5.2, 3.6), Vector3(0, 0.5, -1.7), SkinsPanel._radial())
	_beam = _glow_quad(Vector2(1.5, 3.2), Vector3(0, 1.5, 0), _beam_tex())
	(_beam.material_override as StandardMaterial3D).blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam.visible = false
	_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.94
	tm.outer_radius = 0.96
	_ring.mesh = tm
	_ring.position.y = -0.02
	_vp.add_child(_ring)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.75, 0.25)
	_light.omni_range = 2.6
	_vp.add_child(_light)
	_sparks = CPUParticles3D.new()
	_sparks.emitting = false
	_sparks.one_shot = true
	_sparks.amount = 60 if Settings.quality >= 1 else 24
	_sparks.lifetime = 1.3
	_sparks.explosiveness = 0.85
	_sparks.direction = Vector3.UP
	_sparks.spread = 38
	_sparks.initial_velocity_min = 1.4
	_sparks.initial_velocity_max = 3.2
	_sparks.gravity = Vector3(0, -2.6, 0)
	_sparks.scale_amount_min = 0.4
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 0.026
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	bm.material = sm
	_sparks.mesh = bm
	_sparks.position.y = 0.5
	_vp.add_child(_sparks)


func _glow_quad(size_: Vector2, pos: Vector3, tex: Texture2D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size_
	mi.mesh = q
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_texture = tex
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = gm
	mi.position = pos
	_vp.add_child(mi)
	return mi


## A soft column of light: bright at the bottom, gone at the top and at the sides.
static func _beam_tex() -> Texture2D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var side := sin(PI * (x + 0.5) / 32.0)
			img.set_pixel(x, y, Color(1, 1, 1, side * side * pow((y + 0.5) / 32.0, 1.6)))
	return ImageTexture.create_from_image(img)


func _process(dt: float) -> void:
	if _turn and not _busy and not _drag:
		_turn.rotation.y += dt * 0.45


func _on_drag(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		_drag = e.pressed
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag and not _busy:
		_turn.rotation.y += e.relative.x * 0.01
