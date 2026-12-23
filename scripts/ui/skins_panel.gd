class_name SkinsPanel
extends Control
## ARMORY: pick a finish for each gun. Left: the guns. Middle: the gun turning on a lit stage, with the
## finish you're looking at (drag to turn it). Bottom: the finishes; tapping one you own equips it right away
## (saved in settings), a locked one is only shown, with the way to the SHOP. Skins only change your own first-person gun and the lobby showcase.

var gun_id := "kestrel"
var _viewing := ""             # finish shown in the preview (= the equipped one after a tap)
var _pivot: Node3D
var _gun: Node3D
var _gun_buttons: Dictionary = {}
var _finish_buttons: Dictionary = {}
var _title: Label
var _sub: Label
var _shop_btn: Button
var _kill_btn: Button
var _fx: SkinFx
var _kill_t := -1.0             # the kill preview playing (seconds in), -1 = none
var _kill_view: Control
var _drag := false
var _spin := 0.0
var _vp: SubViewport


static func open(parent: Node, gun := "") -> SkinsPanel:
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	var s := SkinsPanel.new()
	s.name = "SkinsPanel"
	if gun != "":
		s.gun_id = gun
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.035, 0.05, 0.98)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 48)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	margin.add_child(col)

	# Header: BACK, title
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 20)
	col.add_child(head)
	var back := _button("BACK", Vector2(130, 50), 18)
	back.name = "BackButton"
	back.pressed.connect(queue_free)
	back.add_to_group("go_back")
	head.add_child(back)
	var t := Label.new()
	t.text = "ARMORY  •  GUN SKINS"
	t.add_theme_font_size_override("font_size", 30)
	t.add_theme_color_override("font_color", Color(1.0, 0.86, 0.6))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	_shop_btn = _button("GET IT IN THE SHOP", Vector2(240, 50), 18)
	_shop_btn.name = "ToShop"
	_style(_shop_btn, true, Color(1, 0.82, 0.35))
	_shop_btn.pressed.connect(func():
		var s := ShopPanel.open(self, GunSkins.rarity(_viewing))
		s.tree_exited.connect(func():
			if is_inside_tree():
				show_gun(gun_id)))
	_kill_btn = _button("PREVIEW KILL", Vector2(190, 50), 18)
	_kill_btn.name = "KillPreview"
	_kill_btn.pressed.connect(preview_kill)
	head.add_child(_kill_btn)
	head.add_child(_shop_btn)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 18)
	col.add_child(body)

	# Gun list
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(240, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "GunList"
	list.add_theme_constant_override("separation", 6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for id in GunSkins.guns():
		var b := _button("", Vector2(220, 56), 17)
		b.name = "Gun_" + id
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(show_gun.bind(id))
		list.add_child(b)
		_gun_buttons[id] = b

	# Stage
	var stage := VBoxContainer.new()
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(stage)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 34)
	stage.add_child(_title)
	_sub = Label.new()
	_sub.add_theme_font_size_override("font_size", 18)
	_sub.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
	stage.add_child(_sub)
	var vc := SubViewportContainer.new()
	vc.name = "Preview"
	vc.stretch = true
	vc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vc.gui_input.connect(_on_preview_input)
	stage.add_child(vc)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.msaa_3d = Viewport.MSAA_4X if Settings.quality >= 2 else Viewport.MSAA_DISABLED
	vc.add_child(_vp)
	_build_stage(_vp)
	_kill_view = Control.new()
	_kill_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_kill_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_kill_view.draw.connect(_draw_kill)
	vc.add_child(_kill_view)

	# Finishes (more than fit: swipe sideways)
	var strip := ScrollContainer.new()
	strip.name = "FinishStrip"
	strip.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip.custom_minimum_size = Vector2(0, 122)
	col.add_child(strip)
	var fins := HBoxContainer.new()
	fins.name = "Finishes"
	fins.add_theme_constant_override("separation", 10)
	fins.alignment = BoxContainer.ALIGNMENT_CENTER
	strip.add_child(fins)
	for f in GunSkins.ORDER:
		var card := _finish_card(f)
		fins.add_child(card)
		_finish_buttons[f] = card
	if Settings.quality < 1:
		var note := Label.new()
		note.text = "Skins show on Medium and High graphics."
		note.add_theme_color_override("font_color", Color(1, 0.75, 0.4))
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(note)
	show_gun(gun_id)


## Plays the skin's kill: its sound, its banner (or the normal badge) and the surge on the gun.
func preview_kill() -> void:
	var fin: Dictionary = GunSkins.FINISHES[_viewing]
	Sfx.play(fin.kill_sound, fin.kill_db)
	_kill_t = 0.0
	if _fx:
		_fx.on_kill()


func _draw_kill() -> void:
	if _kill_t < 0.0:
		return
	var c := Vector2(_kill_view.size.x * 0.84, _kill_view.size.y * 0.32)
	var skin := str(GunSkins.FINISHES[_viewing].get("banner", ""))
	if skin != "":
		KillBanner.draw_skin(_kill_view, c, 46.0, skin, _kill_t)
	elif _kill_t < KillBanner.SHOW_TIME:
		KillBanner.draw_badge(_kill_view, c, 46.0, false, clampf((KillBanner.SHOW_TIME - _kill_t) / 0.35, 0.0, 1.0), 1, _kill_t / 0.15)


func _process(dt: float) -> void:
	if _kill_t >= 0.0:
		_kill_t += dt
		if _kill_t > KillBanner.SKIN_TIME:
			_kill_t = -1.0
		_kill_view.queue_redraw()
	if _pivot and not _drag:
		_spin += dt * 0.5
		_pivot.rotation.y = _spin
		_pivot.position.y = 0.02 * sin(_spin * 1.7)


## Shows a gun (its equipped finish) on the stage.
func show_gun(id: String) -> void:
	gun_id = id
	_viewing = GunSkins.selected(id)
	_refresh()


## Taps a finish: show it, and equip it when you own it for this gun.
func pick_finish(f: String) -> void:
	if Crates.owns(gun_id, f):
		GunSkins.select(gun_id, f)
	_viewing = f
	_refresh()


func _refresh() -> void:
	var w := GameData.weapon(gun_id)
	_title.text = str(w.get("name", gun_id)).to_upper()
	var fin: Dictionary = GunSkins.FINISHES[_viewing]
	var locked := not Crates.owns(gun_id, _viewing)
	_sub.text = "%s  •  %s finish  •  %s" % [str(w.get("category", "")), fin.name, "LOCKED, comes from crates" if locked else "EQUIPPED"]
	_shop_btn.visible = locked
	_kill_btn.visible = fin.has("kill_sound")
	_kill_t = -1.0
	_kill_view.queue_redraw()
	for id in _gun_buttons:
		var b: Button = _gun_buttons[id]
		b.text = "  %s\n  %s" % [str(GameData.weapon(id).get("name", id)), GunSkins.FINISHES[GunSkins.selected(id)].name]
		_style(b, id == gun_id, Color(1.0, 0.7, 0.35))
	for f in _finish_buttons:
		var c: Button = _finish_buttons[f]
		_style(c, f == _viewing, GunSkins.FINISHES[f].swatch[2])
		var tier := GunSkins.rarity(f)
		var own := Crates.owns(gun_id, f)
		var tag := c.find_child("Tag", true, false) as Label
		tag.text = "FREE" if tier == "" else ("OWNED" if own else "LOCKED  •  " + str(Crates.RARITY[tier].name))
		tag.add_theme_color_override("font_color", Color(1, 1, 1, 0.55) if tier == "" else Crates.RARITY[tier].color)
		(c.get_child(0) as Control).modulate.a = 1.0 if own else 0.6
	_place_gun()


func _place_gun() -> void:
	if _gun:
		_gun.queue_free()
	var model := ModelFactory.weapon_for(GameData.weapon(gun_id))
	if model == null:
		_gun = null
		return
	ViewmodelLook.apply(model, gun_id, _viewing)
	_fx = SkinFx.attach(model, gun_id, _viewing)
	# Fit the gun to ~1 m long, centred on the pivot, side-on (models point down -Z).
	_gun = Node3D.new()
	_gun.name = "Gun"
	_gun.rotation_degrees.y = 90
	_gun.add_child(model)
	var box := _bounds(model)
	var longest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	_gun.scale = Vector3.ONE * (1.0 / maxf(longest, 0.05))
	model.position = -box.get_center()
	_pivot.add_child(_gun)


static func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var b := _rel(root, mi) * mi.mesh.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	if n == root:
		return t
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


func _build_stage(vp: SubViewport) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.055, 0.08)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.38, 0.48)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = Settings.quality >= 1
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 1.4
	vp.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 30
	cam.position = Vector3(0, 0.26, 1.5)
	cam.look_at_from_position(cam.position, Vector3(0, -0.06, 0), Vector3.UP)
	vp.add_child(cam)
	# Backdrop: a soft warm glow behind the gun and a glowing ring below it.
	var glow := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(3.6, 1.8)
	glow.mesh = q
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_texture = _radial()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.95, 0.55, 0.3, 0.26)
	glow.material_override = gm
	glow.position = Vector3(0, 0.0, -1.6)
	vp.add_child(glow)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.42
	tm.outer_radius = 0.43
	ring.mesh = tm
	ring.material_override = WorldStyle.emissive(Color(1.0, 0.6, 0.3), 1.6)
	ring.position = Vector3(0, -0.3, -0.2)
	vp.add_child(ring)
	_pivot = Node3D.new()
	_pivot.name = "GunPivot"
	vp.add_child(_pivot)


static func _radial() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 128
	gt.height = 128
	return gt


func _on_preview_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch or e is InputEventMouseButton:
		_drag = e.pressed
	elif (e is InputEventScreenDrag or e is InputEventMouseMotion) and _drag:
		_spin += e.relative.x * 0.01
		_pivot.rotation.y = _spin


func _finish_card(f: String) -> Button:
	var d: Dictionary = GunSkins.FINISHES[f]
	var b := _button("", Vector2(156, 112), 16)
	b.name = "Finish_" + f
	b.mouse_filter = Control.MOUSE_FILTER_PASS      # lets a swipe scroll the strip
	b.pressed.connect(pick_finish.bind(f))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var sw := HBoxContainer.new()
	sw.add_theme_constant_override("separation", 0)
	sw.custom_minimum_size = Vector2(0, 46)
	sw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sw)
	if d.has("art") or d.has("emblem"):
		var pic := TextureRect.new()
		pic.texture = load(str(d.get("art", d.get("emblem", ""))))
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if d.has("art") else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.add_child(pic)
	else:
		_swatch(sw, d)
	var l := Label.new()
	l.text = d.name.to_upper()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 16)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	var tag := Label.new()
	tag.name = "Tag"
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.add_theme_font_size_override("font_size", 12)
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tag)
	return b


func _swatch(sw: Control, d: Dictionary) -> void:
	for i in 3:
		var cr := ColorRect.new()
		cr.color = d.swatch[i]
		cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr.size_flags_stretch_ratio = 0.5 if i == 2 else 1.0
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		sw.add_child(cr)


func _button(text: String, min_size: Vector2, font := 18) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", font)
	_style(b, false, Color.WHITE)
	return b


func _style(b: Button, on: bool, accent: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.1, 0.13, 0.95) if not on else Color(0.14, 0.13, 0.12, 0.98)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(3 if on else 1)
	sb.border_color = accent if on else Color(1, 1, 1, 0.12)
	for st in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
