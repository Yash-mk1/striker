class_name SettingsScreen
extends Control
## Full settings screen (main menu, pause menu, training): sensitivity, crosshair height,
## button size/opacity, a drag-and-drop button layout editor, graphics and profile name.

signal closed

var _start_tab := ""
var _tabs: TabContainer
var _presets_page: VBoxContainer


static func open(parent: Node, tab := "") -> SettingsScreen:
	# Own canvas layer so it always draws above the match HUD and touch buttons.
	var layer := CanvasLayer.new()
	layer.layer = 50
	parent.add_child(layer)
	var s := SettingsScreen.new()
	s._start_tab = tab
	layer.add_child(s)
	s.tree_exited.connect(layer.queue_free)
	return s


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 50
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.05, 0.07, 0.97)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 60)
	for side in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	margin.add_child(outer)
	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var done := _btn("SAVE & CLOSE", Color(0.25, 0.7, 0.45))
	done.pressed.connect(_close)
	done.add_to_group("go_back")
	top.add_child(done)
	outer.add_child(top)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_theme_font_size_override("font_size", 22)
	outer.add_child(tabs)
	_tabs = tabs
	tabs.add_child(_controls_tab())
	tabs.add_child(_crosshair_tab())
	tabs.add_child(_presets_tab())
	tabs.add_child(_video_tab())
	tabs.add_child(_profile_tab())
	tabs.add_child(_credits_tab())
	for i in tabs.get_tab_count():
		if tabs.get_tab_title(i) == _start_tab:
			tabs.current_tab = i


func _page(name_: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = name_
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 14)
	scroll.add_child(v)
	return v


func _controls_tab() -> Control:
	var v := _page("Controls")
	v.add_child(_slider("Look sensitivity", 0.2, 3.0, 0.05, Settings.look_sensitivity, "%.2f", func(x): Settings.look_sensitivity = x))
	v.add_child(_slider("Aim (ADS) sensitivity", 0.2, 1.5, 0.05, Settings.ads_sensitivity, "%.2f", func(x): Settings.ads_sensitivity = x))
	v.add_child(_slider("Crosshair height (0 = centre)", 0.0, Player.AIM_RAISE_MAX, 0.5, Settings.crosshair_height, "%.1f°", func(x): Settings.crosshair_height = x))
	var climb := CheckButton.new()
	climb.name = "CrosshairFollowsSpray"
	climb.text = "Crosshair and scope move with your spray (shows where bullets are going)"
	climb.button_pressed = Settings.crosshair_follows_spray
	climb.add_theme_font_size_override("font_size", 22)
	climb.toggled.connect(func(on): Settings.crosshair_follows_spray = on)
	v.add_child(climb)
	v.add_child(_slider("All buttons size", 0.6, 1.6, 0.05, Settings.button_scale, "%.2fx", func(x): Settings.button_scale = x; Settings.changed.emit()))
	v.add_child(_slider("Buttons opacity", 0.2, 1.0, 0.05, Settings.controls_opacity, "%.2f", func(x): Settings.controls_opacity = x))
	var aa := HBoxContainer.new()
	aa.add_theme_constant_override("separation", 10)
	var al := Label.new()
	al.text = "Aim assist"
	al.custom_minimum_size = Vector2(330, 0)
	al.add_theme_font_size_override("font_size", 22)
	aa.add_child(al)
	var agroup := ButtonGroup.new()
	for i in 3:
		var ab := Button.new()
		ab.text = ["Off", "Low", "High"][i]
		ab.toggle_mode = true
		ab.button_group = agroup
		ab.button_pressed = Settings.aim_assist == i
		ab.custom_minimum_size = Vector2(130, 52)
		ab.add_theme_font_size_override("font_size", 20)
		ab.pressed.connect(func(): Settings.aim_assist = i)
		aa.add_child(ab)
	v.add_child(aa)
	var gyro := CheckButton.new()
	gyro.text = "Gyro aiming while scoped (tilt the phone)"
	gyro.button_pressed = Settings.gyro_ads
	gyro.add_theme_font_size_override("font_size", 22)
	gyro.toggled.connect(func(on): Settings.gyro_ads = on)
	v.add_child(gyro)
	v.add_child(_slider("Gyro sensitivity", 0.2, 3.0, 0.1, Settings.gyro_sens, "%.1f", func(x): Settings.gyro_sens = x))
	var steps := CheckButton.new()
	steps.text = "Footstep markers (show where enemy steps come from)"
	steps.button_pressed = Settings.footstep_hints
	steps.add_theme_font_size_override("font_size", 22)
	steps.toggled.connect(func(on): Settings.footstep_hints = on)
	v.add_child(steps)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var edit := _btn("EDIT BUTTON LAYOUT", Color(0.3, 0.55, 0.85))
	edit.pressed.connect(func(): add_child(LayoutEditor.new()))
	row.add_child(edit)
	var reset := _btn("RESET LAYOUT", Color(0.55, 0.3, 0.3))
	reset.pressed.connect(func():
		Settings.button_layout = {}
		Settings.save_settings())
	row.add_child(reset)
	v.add_child(row)
	var hint := Label.new()
	hint.text = "Edit button layout: drag any button to move it, tap it to select and change its size."
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	hint.add_theme_font_size_override("font_size", 17)
	v.add_child(hint)
	return v.get_parent()


func _video_tab() -> Control:
	var v := _page("Graphics")
	var q := HBoxContainer.new()
	q.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = "Quality"
	l.custom_minimum_size = Vector2(330, 0)
	l.add_theme_font_size_override("font_size", 22)
	q.add_child(l)
	var group := ButtonGroup.new()
	for i in 4:
		var b := Button.new()
		b.text = ["Low (fastest)", "Medium", "High", "Ultra (new phones)"][i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = Settings.quality == i
		b.custom_minimum_size = Vector2(170, 56)
		b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func():
			Settings.quality = i
			Settings.render_scale = 0.0)
		q.add_child(b)
	v.add_child(q)
	# Frame-rate cap: 60 is smooth and kind to the battery on mid-range phones.
	var cap_row := HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 10)
	var cl := Label.new()
	cl.text = "FPS limit"
	cl.custom_minimum_size = Vector2(330, 0)
	cl.add_theme_font_size_override("font_size", 22)
	cap_row.add_child(cl)
	var cg := ButtonGroup.new()
	for c in [30, 60, 90, 120]:
		var cb := Button.new()
		cb.text = "%d" % c
		cb.toggle_mode = true
		cb.button_group = cg
		cb.button_pressed = Settings.fps_cap == c
		cb.custom_minimum_size = Vector2(110, 56)
		cb.add_theme_font_size_override("font_size", 20)
		var cv: int = c
		cb.pressed.connect(func():
			Settings.fps_cap = cv
			Engine.max_fps = cv)
		cap_row.add_child(cb)
	v.add_child(cap_row)
	# Resolution: 3D render scale (lower = faster, softer image).
	var rs_row := HBoxContainer.new()
	var rl := Label.new()
	rl.custom_minimum_size = Vector2(330, 0)
	rl.add_theme_font_size_override("font_size", 22)
	rs_row.add_child(rl)
	var rsl := HSlider.new()
	rsl.min_value = 0.5
	rsl.max_value = 1.0
	rsl.step = 0.05
	rsl.value = Settings.base_render_scale()
	rsl.custom_minimum_size = Vector2(420, 48)
	rl.text = "Resolution  %d%%" % int(round(rsl.value * 100))
	rsl.value_changed.connect(func(val):
		Settings.render_scale = val
		rl.text = "Resolution  %d%%" % int(round(val * 100))
		var vp := get_viewport()
		if vp:
			vp.scaling_3d_scale = val)
	rs_row.add_child(rsl)
	v.add_child(rs_row)
	# Enemy outline: a thin bright rim so far-off enemies don't blend into the walls.
	var ol_row := HBoxContainer.new()
	ol_row.add_theme_constant_override("separation", 10)
	var ol := Label.new()
	ol.text = "Enemy colour (outline + map)"
	ol.custom_minimum_size = Vector2(330, 0)
	ol.add_theme_font_size_override("font_size", 22)
	ol_row.add_child(ol)
	var og := ButtonGroup.new()
	for i in AgentVisuals.OUTLINE_NAMES.size():
		var ob := Button.new()
		ob.text = AgentVisuals.OUTLINE_NAMES[i]
		ob.toggle_mode = true
		ob.button_group = og
		ob.button_pressed = Settings.enemy_outline == i
		ob.custom_minimum_size = Vector2(110, 56)
		ob.add_theme_font_size_override("font_size", 20)
		if i > 0:
			ob.add_theme_color_override("font_color", AgentVisuals.OUTLINE_COLORS[i].lightened(0.25))
		var ov: int = i
		ob.pressed.connect(func(): Settings.enemy_outline = ov)
		ol_row.add_child(ob)
	v.add_child(ol_row)
	if not get_tree() or get_tree().current_scene == null or get_tree().current_scene.scene_file_path == PrepareGame.MENU:
		var prep := _btn("PREPARE GAME  (loads both maps and all effects once: faster, smoother first matches)", Color(0.25, 0.45, 0.7))
		prep.name = "PrepareGame"
		prep.pressed.connect(func():
			Settings.save_settings()
			PrepareGame.start(get_tree()))
		v.add_child(prep)
	var aq := CheckButton.new()
	aq.text = "Auto quality: lower resolution/shadows if the game slows down (heat, big fights)"
	aq.button_pressed = Settings.auto_quality
	aq.add_theme_font_size_override("font_size", 20)
	aq.toggled.connect(func(on): Settings.auto_quality = on)
	v.add_child(aq)
	var oc := CheckButton.new()
	oc.text = "Test: occlusion culling (skips what walls hide; costs CPU)"
	oc.button_pressed = Settings.occlusion_culling
	oc.add_theme_font_size_override("font_size", 20)
	oc.toggled.connect(func(on):
		Settings.occlusion_culling = on
		get_viewport().use_occlusion_culling = on)
	v.add_child(oc)
	var mb := CheckButton.new()
	mb.text = "Test: map batching (fewer draw calls; from the next match)"
	mb.button_pressed = Settings.map_batching
	mb.add_theme_font_size_override("font_size", 20)
	mb.toggled.connect(func(on): Settings.map_batching = on)
	v.add_child(mb)
	if Efk.available():
		var fw := CheckButton.new()
		fw.name = "NewEffects"
		fw.text = "New ability effects (turn off if fights slow down)"
		fw.button_pressed = Settings.new_fx
		fw.add_theme_font_size_override("font_size", 20)
		fw.toggled.connect(func(on): Settings.new_fx = on)
		v.add_child(fw)
	var fps := CheckButton.new()
	fps.text = "Show FPS counter (move it in Edit button layout)"
	fps.button_pressed = Settings.show_fps
	fps.add_theme_font_size_override("font_size", 22)
	fps.toggled.connect(func(on): Settings.show_fps = on)
	v.add_child(fps)
	return v.get_parent()


const GUN_LABELS := {"": "No gun", "hornet": "Hornet", "boar": "Boar", "heron": "Heron", "wasp": "Wasp", "falcon": "Falcon",
	"kestrel": "Kestrel", "raptor": "Raptor", "rhino": "Rhino", "longbow": "Longbow"}
const SIDE_LABELS := {"": "Keep mine", "hush": "Hush", "hammer": "Hammer"}
const SHIELD_LABELS := {"none": "None", "light": "Light", "heavy": "Heavy"}


## Buy presets: what SAVE / HALF / FULL buy in the quick-buy row of the buy menu.
func _presets_tab() -> Control:
	var v := _page("Buy presets")
	_presets_page = v
	_fill_presets()
	return v.get_parent()


func _fill_presets() -> void:
	var v := _presets_page
	for c in v.get_children():
		c.queue_free()
	var intro := Label.new()
	intro.text = "Choose what each quick-buy button buys. It only buys what you can afford, in this order: gun, pistol, shield, abilities."
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.add_theme_font_size_override("font_size", 18)
	intro.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	v.add_child(intro)
	for tier in BuyPresets.TIERS:
		var t: String = tier
		var set_ := BuyPresets.is_set(t)
		var p := BuyPresets.get_preset(t)
		var head := HBoxContainer.new()
		head.add_theme_constant_override("separation", 12)
		var hl := Label.new()
		hl.text = "%s BUY" % BuyPresets.NAMES[t]
		hl.add_theme_font_size_override("font_size", 28)
		hl.add_theme_color_override("font_color", [Color(0.6, 0.85, 0.7), Color(0.95, 0.85, 0.5), Color(1.0, 0.6, 0.5)][BuyPresets.TIERS.find(t)])
		head.add_child(hl)
		var stl := Label.new()
		stl.text = "saved" if set_ else "not set yet"
		stl.add_theme_font_size_override("font_size", 18)
		stl.add_theme_color_override("font_color", Color(0.5, 1, 0.65) if set_ else Color(1, 0.7, 0.4))
		stl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(stl)
		var sug := _btn("USE SUGGESTED", Color(0.28, 0.5, 0.7))
		sug.custom_minimum_size = Vector2(220, 48)
		sug.pressed.connect(func():
			BuyPresets.save(t, BuyPresets.suggested(t))
			_fill_presets())
		head.add_child(sug)
		var clr := _btn("CLEAR", Color(0.5, 0.3, 0.3))
		clr.custom_minimum_size = Vector2(130, 48)
		clr.pressed.connect(func():
			BuyPresets.clear(t)
			_fill_presets())
		head.add_child(clr)
		v.add_child(head)
		v.add_child(_choice_row("Gun", BuyPresets.GUNS, GUN_LABELS, str(p.gun), func(x): BuyPresets.set_field(t, "gun", x); _fill_presets()))
		v.add_child(_choice_row("Pistol", BuyPresets.SIDES, SIDE_LABELS, str(p.side), func(x): BuyPresets.set_field(t, "side", x); _fill_presets()))
		v.add_child(_choice_row("Shield", BuyPresets.SHIELDS, SHIELD_LABELS, str(p.shield), func(x): BuyPresets.set_field(t, "shield", x); _fill_presets()))
		var ar := HBoxContainer.new()
		ar.add_theme_constant_override("separation", 10)
		var al := Label.new()
		al.text = "Abilities"
		al.custom_minimum_size = Vector2(110, 0)
		al.add_theme_font_size_override("font_size", 20)
		ar.add_child(al)
		for slot in BuyPresets.ABIL_SLOTS:
			var sl: String = slot
			var n := int(p.abil[sl])
			var minus := _btn("-", Color(0.25, 0.27, 0.32))
			minus.custom_minimum_size = Vector2(56, 48)
			minus.pressed.connect(func():
				BuyPresets.set_field(t, "abil", int(BuyPresets.get_preset(t).abil[sl]) - 1, sl)
				_fill_presets())
			var lab := Label.new()
			lab.text = "%s  x%d" % [sl, n]
			lab.custom_minimum_size = Vector2(86, 0)
			lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lab.add_theme_font_size_override("font_size", 22)
			var plus := _btn("+", Color(0.25, 0.27, 0.32))
			plus.custom_minimum_size = Vector2(56, 48)
			plus.pressed.connect(func():
				BuyPresets.set_field(t, "abil", int(BuyPresets.get_preset(t).abil[sl]) + 1, sl)
				_fill_presets())
			ar.add_child(minus)
			ar.add_child(lab)
			ar.add_child(plus)
		v.add_child(ar)
		v.add_child(HSeparator.new())
	var note := Label.new()
	note.text = "Abilities are capped by what your agent can hold (e.g. Highglide can't go past its max). Ultimates can't be bought."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 16)
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	v.add_child(note)


func _choice_row(title: String, ids: Array, labels: Dictionary, current: String, cb: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(110, 0)
	l.add_theme_font_size_override("font_size", 20)
	row.add_child(l)
	var group := ButtonGroup.new()
	var holder: Container = row
	if ids.size() > 6:
		# Many choices (guns): they wrap onto a second line instead of squeezing.
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 8)
		flow.add_theme_constant_override("v_separation", 8)
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(flow)
		holder = flow
	for id in ids:
		var b := Button.new()
		b.text = str(labels.get(id, id))
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = current == id
		b.custom_minimum_size = Vector2(0 if holder == row else 120, 48)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 18)
		var v: String = id
		b.pressed.connect(func(): cb.call(v))
		holder.add_child(b)
	return row


## Guest or saved to Google, and the way from one to the other.
func _account_box() -> Control:
	var box := VBoxContainer.new()
	box.name = "Account"
	box.add_theme_constant_override("separation", 10)
	var head := Label.new()
	head.text = "Your progress (CB and skins)"
	head.add_theme_font_size_override("font_size", 22)
	box.add_child(head)
	var state := Label.new()
	state.name = "State"
	state.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state.add_theme_font_size_override("font_size", 18)
	state.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	box.add_child(state)
	var save := _btn("SAVE WITH GOOGLE", Color(0.26, 0.52, 0.96))
	save.name = "Google"
	save.custom_minimum_size = Vector2(420, 56)
	save.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_child(save)
	var row := HBoxContainer.new()
	row.name = "Ask"
	row.visible = false
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	var yes := _btn("LOAD IT", Color(0.25, 0.7, 0.45))
	yes.name = "Load"
	var no := _btn("KEEP THIS PHONE'S", Color(0.3, 0.32, 0.38))
	no.name = "Keep"
	for b in [yes, no]:
		b.custom_minimum_size = Vector2(230, 56)
		row.add_child(b)
	var show_state := func():
		var mail := Online.email()
		save.visible = mail == ""
		save.text = "SAVE WITH GOOGLE"
		row.visible = false
		state.text = "Saved to %s. On another phone, tap SAVE WITH GOOGLE and pick this account." % mail if mail != "" else \
			"You are a guest: your CB and skins are lost if you uninstall IRONX or change phones. Save them to your Google account."
	show_state.call()
	# (the screen can be closed while the browser is open: Online finishes by itself, only the texts are skipped)
	var finish := func(r: Dictionary):
		if not is_instance_valid(box):
			return
		show_state.call()
		if r.has("error"):
			state.text = str(r.error)
		elif r.get("exists", false):
			save.visible = false
			row.visible = true
			state.text = "That Google account already has IRONX progress. Load it here? This phone's own %s CB and skins will be left behind." % ShopPanel.number(Crates.coins())
	save.pressed.connect(func():
		if Online.linking:
			Online.cancel_link()
			return
		save.text = "CANCEL"
		state.text = "Finish in your browser, then come back here."
		var r: Dictionary = await Online.link_google()
		finish.call(r))
	yes.pressed.connect(func():
		row.visible = false
		save.visible = true
		save.text = "CANCEL"
		state.text = "Pick the same Google account in your browser, then come back here."
		var r: Dictionary = await Online.load_google()
		finish.call(r))
	no.pressed.connect(show_state)
	return box


func _profile_tab() -> Control:
	var v := _page("Profile")
	var l := Label.new()
	l.text = "Your name (shown to friends)"
	l.add_theme_font_size_override("font_size", 22)
	v.add_child(l)
	var name_edit := LineEdit.new()
	name_edit.text = Settings.player_name
	name_edit.max_length = 16
	name_edit.custom_minimum_size = Vector2(420, 56)
	name_edit.add_theme_font_size_override("font_size", 22)
	name_edit.text_changed.connect(func(t): if t.strip_edges() != "": Settings.player_name = t.strip_edges())
	v.add_child(name_edit)
	v.add_child(_account_box())
	var ver := Label.new()
	ver.text = "IRONX version %s" % ProjectSettings.get_setting("application/config/version", "?")
	ver.add_theme_font_size_override("font_size", 18)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.6))
	v.add_child(ver)
	var log_btn := Button.new()
	log_btn.text = "COPY ERROR LOG"
	log_btn.custom_minimum_size = Vector2(0, 56)
	log_btn.add_theme_font_size_override("font_size", 18)
	log_btn.pressed.connect(func():
		var txt := Settings.read_log_tail()
		DisplayServer.clipboard_set("IRONX %s\n%s" % [ProjectSettings.get_setting("application/config/version", "?"), txt])
		log_btn.text = "Copied %d lines to the clipboard" % txt.count("\n") if txt != "" else "No log yet")
	v.add_child(log_btn)
	var wipe := Button.new()
	wipe.name = "ResetCareer"
	wipe.text = "RESET CAREER STATS (level, history, achievements)"
	wipe.custom_minimum_size = Vector2(0, 56)
	wipe.add_theme_font_size_override("font_size", 18)
	var armed := [false]
	wipe.pressed.connect(func():
		if not armed[0]:
			armed[0] = true
			wipe.text = "TAP AGAIN TO WIPE YOUR CAREER FOR GOOD"
			return
		Career.reset()
		wipe.text = "Career reset"
		wipe.disabled = true)
	v.add_child(wipe)
	var tut := Button.new()
	tut.text = "REPLAY THE BASICS"
	tut.custom_minimum_size = Vector2(0, 56)
	tut.add_theme_font_size_override("font_size", 18)
	tut.pressed.connect(func():
		GameData.start_tutorial = true
		Net.leave()
		LoadingScreen.go(get_tree(), "res://scenes/range.tscn"))
	v.add_child(tut)
	return v.get_parent()


func _credits_tab() -> Control:
	var v := _page("Credits")
	var info: Dictionary = {}
	var f := FileAccess.open("res://data/credits.json", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			info = parsed
	var head := Label.new()
	head.text = str(info.get("note", ""))
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_theme_font_size_override("font_size", 16)
	head.add_theme_color_override("font_color", Color(1, 1, 1, 0.7))
	v.add_child(head)
	for m in info.get("models", []):
		var l := Label.new()
		l.text = "%s  —  \"%s\" by %s (%s)\n%s" % [str(m.weapon).to_upper(), m.title, m.author, m.license, m.url]
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.add_theme_font_size_override("font_size", 16)
		v.add_child(l)
	return v.get_parent()


## Crosshair look: style, colour, size, thickness, gap, outline and centre dot, with a live preview that
## breathes open and closed so you can see how the dynamic styles follow the gun's spread.
class CrosshairPreview extends Control:
	func _ready() -> void:
		custom_minimum_size = Vector2(320, 170)
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.32, 0.36, 0.4))
		draw_rect(Rect2(0, size.y * 0.62, size.x, size.y * 0.38), Color(0.22, 0.24, 0.26))
		draw_rect(Rect2(size.x * 0.68, size.y * 0.2, size.x * 0.14, size.y * 0.45), Color(0.55, 0.5, 0.42))
		var t := Time.get_ticks_msec() / 1000.0
		var spread := 4.0 + 18.0 * (0.5 + 0.5 * sin(t * 2.2))
		Crosshair.draw(self, size * 0.5, 1.4, spread * 1.4)


func _crosshair_tab() -> Control:
	var v := _page("Crosshair")
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	var prev := CrosshairPreview.new()
	prev.name = "CrosshairPreview"
	top.add_child(prev)
	var note := Label.new()
	note.text = "Preview: it opens and closes like it does while you move and spray.\nDot and Fixed cross stay the same size."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	note.add_theme_font_size_override("font_size", 18)
	note.add_theme_color_override("font_color", Color(1, 1, 1, 0.65))
	top.add_child(note)
	v.add_child(top)
	v.add_child(_pick_row("Style", Crosshair.STYLE_NAMES, Settings.crosshair_style, [], func(i): Settings.crosshair_style = i))
	v.add_child(_pick_row("Colour", Crosshair.COLOR_NAMES, Settings.crosshair_color, Crosshair.COLORS, func(i): Settings.crosshair_color = i))
	v.add_child(_slider("Length", 0.4, 2.5, 0.1, Settings.crosshair_size, "%.1fx", func(x): Settings.crosshair_size = x))
	v.add_child(_slider("Thickness", 1.0, 5.0, 0.5, Settings.crosshair_thickness, "%.1f", func(x): Settings.crosshair_thickness = x))
	v.add_child(_slider("Centre gap", 0.0, 14.0, 1.0, Settings.crosshair_gap, "%.0f", func(x): Settings.crosshair_gap = x))
	for t in [["Black outline", "crosshair_outline"], ["Centre dot", "crosshair_dot"]]:
		var cb := CheckButton.new()
		cb.name = "Crosshair_" + t[1]
		cb.text = t[0]
		cb.button_pressed = Settings.get(t[1])
		cb.add_theme_font_size_override("font_size", 22)
		var key: String = t[1]
		cb.toggled.connect(func(on): Settings.set(key, on))
		v.add_child(cb)
	var reset := _btn("RESET CROSSHAIR", Color(0.55, 0.3, 0.3))
	reset.pressed.connect(func():
		Settings.crosshair_style = 0
		Settings.crosshair_color = 0
		Settings.crosshair_size = 1.0
		Settings.crosshair_thickness = 2.0
		Settings.crosshair_gap = 4.0
		Settings.crosshair_outline = true
		Settings.crosshair_dot = true
		Settings.save_settings()
		var at := _tabs.current_tab
		var page := _crosshair_tab()
		var old := _tabs.get_child(at)
		_tabs.remove_child(old)
		old.queue_free()
		_tabs.add_child(page)
		_tabs.move_child(page, at)
		_tabs.current_tab = at)
	v.add_child(reset)
	return v.get_parent()


func _pick_row(title: String, names: Array, current: int, colors: Array, cb: Callable) -> Control:
	var row := HBoxContainer.new()
	row.name = title + "Row"
	row.add_theme_constant_override("separation", 10)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(160, 0)
	l.add_theme_font_size_override("font_size", 22)
	row.add_child(l)
	var g := ButtonGroup.new()
	for i in names.size():
		var b := Button.new()
		b.name = title + "_" + str(i)
		b.text = names[i]
		b.toggle_mode = true
		b.button_group = g
		b.button_pressed = current == i
		b.custom_minimum_size = Vector2(96, 52)
		b.add_theme_font_size_override("font_size", 18)
		if i < colors.size():
			b.add_theme_color_override("font_color", colors[i])
			b.add_theme_color_override("font_pressed_color", colors[i])
		var idx: int = i
		b.pressed.connect(func(): cb.call(idx))
		row.add_child(b)
	return row


func _slider(label: String, lo: float, hi: float, step: float, value: float, fmt: String, cb: Callable) -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(330, 0)
	l.add_theme_font_size_override("font_size", 22)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(380, 48)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(s)
	var val := Label.new()
	val.text = fmt % value
	val.custom_minimum_size = Vector2(90, 0)
	val.add_theme_font_size_override("font_size", 22)
	h.add_child(val)
	s.value_changed.connect(func(x):
		cb.call(x)
		val.text = fmt % x)
	return h


func _btn(t: String, col: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(240, 60)
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	return b


func _close() -> void:
	Settings.save_settings()
	closed.emit()
	queue_free()
