class_name Tutorial
extends CanvasLayer
## Two-minute guided tutorial in Training: one step at a time with a checklist, each step ticks
## itself off when you do it. Ends with a short card on how a match works. SKIP leaves at any time.

signal finished

const STEPS := [
	{"id": "move", "text": "MOVE  —  drag the left stick (WASD on a keyboard)"},
	{"id": "look", "text": "LOOK  —  drag anywhere on the right half of the screen and turn around"},
	{"id": "shoot", "text": "SHOOT  —  aim at a target and tap FIRE"},
	{"id": "aim", "text": "AIM DOWN SIGHTS  —  tap AIM for a precise shot (tap again to leave)"},
	{"id": "reload", "text": "RELOAD  —  your magazine isn't full any more: tap R"},
	{"id": "jump", "text": "JUMP  —  tap JUMP"},
	{"id": "ability", "text": "USE AN ABILITY  —  tap one of the round ability icons (in Training they refill)"},
]
const BASICS := """HOW A MATCH WORKS

- Two teams of 5. Attackers carry the CORE to site A or B and hold USE to plant it.
  Defenders stop them, or defuse a planted Core. Kill the whole other team to win the round too.
- BUY PHASE at the start of every round: guns, shields and ability charges (tap BUY).
  Set SAVE / HALF / FULL presets in Settings for one-tap buying.
- Credits come from kills, planting and every round (more when you lose a few in a row).
- Your ultimate (the gold icon) charges from kills, deaths and the gold Ult Cells on the map.
- First to 5 rounds wins Swiftplay, 13 wins Standard. Deathmatch: just get kills.

Next: open AGENTS in the lobby to read every agent's abilities, then press PLAY."""

var player: Player
var world: AbilityWorld
var step := 0
var _start_pos := Vector3.ZERO
var _yaw_turned := 0.0
var _last_yaw := 0.0
var _hit := false
var _ability := false
var _panel: PanelContainer
var _title: Label
var _list: VBoxContainer
var _basics: Label
var _next_btn: Button


func _ready() -> void:
	layer = 35
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.04, 0.06, 0.82)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 0.27
	_panel.anchor_right = 0.73
	_panel.anchor_top = 0.0
	_panel.offset_top = 70
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_panel.add_child(v)
	var top := HBoxContainer.new()
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_title)
	var skip := Button.new()
	skip.text = "SKIP"
	skip.add_theme_font_size_override("font_size", 16)
	skip.pressed.connect(finish)
	top.add_child(skip)
	v.add_child(top)
	_list = VBoxContainer.new()
	v.add_child(_list)
	_basics = Label.new()
	_basics.text = BASICS
	_basics.visible = false
	_basics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_basics.add_theme_font_size_override("font_size", 17)
	v.add_child(_basics)
	_next_btn = Button.new()
	_next_btn.text = "DONE"
	_next_btn.visible = false
	_next_btn.custom_minimum_size = Vector2(0, 52)
	_next_btn.add_theme_font_size_override("font_size", 22)
	_next_btn.pressed.connect(finish)
	v.add_child(_next_btn)
	Events.player_hit_confirmed.connect(_on_hit)
	if world:
		world.effect_spawned.connect(_on_effect)
	if player:
		player.weapons.real_ammo = true        # bullets run out here, or there would be nothing to reload
	_begin_step()


func _exit_tree() -> void:
	if Events.player_hit_confirmed.is_connected(_on_hit):
		Events.player_hit_confirmed.disconnect(_on_hit)


func _on_hit(_info: Dictionary) -> void:
	_hit = true


func _on_effect(_spec: Dictionary) -> void:
	_ability = true


func _begin_step() -> void:
	if player:
		_start_pos = player.global_position
		_last_yaw = player.global_rotation.y
	_yaw_turned = 0.0
	_hit = false
	_ability = false
	if player and step < STEPS.size() and str(STEPS[step].id) == "reload":
		# Still full (it reloaded by itself, or a new gun)? Take some bullets out, so R has something to do.
		var s: WeaponState = player.weapons.state()
		if s and s.is_melee():
			player.weapons.equip(0 if player.weapons.slots[0] else 1)
			s = player.weapons.state()
		if s and not s.is_melee() and s.ammo >= int(s.def.get("mag", 0)):
			s.ammo = maxi(int(s.def.get("mag", 0)) / 2, 1)
	_refresh()


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	if step >= STEPS.size():
		_title.text = "BASICS COMPLETE"
		_basics.visible = true
		_next_btn.visible = true
		_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		return
	_title.text = "BASICS  %d / %d" % [step + 1, STEPS.size()]
	for i in STEPS.size():
		var l := Label.new()
		var done := i < step
		l.text = ("DONE   " if done else (">>  " if i == step else "     ")) + str(STEPS[i].text)
		l.add_theme_font_size_override("font_size", 18 if i == step else 15)
		l.add_theme_color_override("font_color", Color(0.5, 1, 0.6) if done else (Color.WHITE if i == step else Color(1, 1, 1, 0.45)))
		_list.add_child(l)


func _process(_dt: float) -> void:
	if player == null or step >= STEPS.size():
		return
	var y := player.global_rotation.y
	_yaw_turned += absf(wrapf(y - _last_yaw, -PI, PI))
	_last_yaw = y
	if is_done(str(STEPS[step].id)):
		Sfx.play("buy", -6.0)
		step += 1
		_begin_step()


## True once the current step's action has happened.
func is_done(id: String) -> bool:
	match id:
		"move":
			return Vector2(player.global_position.x - _start_pos.x, player.global_position.z - _start_pos.z).length() > 3.0
		"look":
			return _yaw_turned > deg_to_rad(120.0)
		"shoot":
			return _hit
		"aim":
			return player.weapons.ads
		"reload":
			var s: WeaponState = player.weapons.state()
			return s != null and s.reloading
		"jump":
			return not player.is_on_floor() and player.velocity.y > 1.0
		"ability":
			return _ability
	return false


func finish() -> void:
	if player:
		player.weapons.real_ammo = false
		player.weapons.refill_mags()
	Settings.tutorial_done = true
	Settings.save_settings()
	finished.emit()
	queue_free()
