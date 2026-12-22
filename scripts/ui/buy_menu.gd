class_name BuyMenu
extends Control
## Touch-friendly buy menu for the buy phase. Tap to buy; tap an item bought
## this round again to sell it back for a full refund.

var manager: MatchManager
var _quick_buttons := {}
var _quick_colors := {}
var _grid_box: VBoxContainer
var _credits: Label
var _timer: Label
var _buttons: Array = []   # [{button, kind, id}]
var _panel: PanelContainer
var _refresh_t := 0.0
var _ability_label: Label
var _title: Label
var _round_only: Array = []   # quick buy, shields and abilities: hidden in Deathmatch (guns only, free)
var _hint: Label


## Shop table: one column per weapon class, each with a heading, items listed top to bottom.
const COLUMNS := [
	["SIDEARMS", ["sidekick", "hush", "hammer"]],
	["SMGS & SHOTGUN", ["hornet", "wasp", "boar"]],
	["RIFLES", ["falcon", "kestrel", "raptor"]],
	["SNIPERS & HEAVY", ["heron", "longbow", "rhino"]],
]
const HEAD_COLOR := Color(1, 0.72, 0.45)
const ROW_H := 50.0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Tapping outside the shop closes it too.
	dim.gui_input.connect(func(ev):
		if (ev is InputEventMouseButton or ev is InputEventScreenTouch) and ev.pressed:
			visible = false)
	add_child(dim)

	_panel = PanelContainer.new()
	add_child(_panel)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.12, 0.97)
	sb.set_corner_radius_all(14)
	sb.set_content_margin_all(14)
	sb.border_color = Color(1, 0.8, 0.3, 0.7)
	sb.border_width_top = 3
	_panel.add_theme_stylebox_override("panel", sb)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	_panel.add_child(root)

	# Header: round, credits, time left and a big CLOSE button.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	root.add_child(header)
	_title = Label.new()
	_title.text = "BUY"
	_title.add_theme_font_size_override("font_size", 22)
	header.add_child(_title)
	_credits = Label.new()
	_credits.add_theme_font_size_override("font_size", 26)
	_credits.add_theme_color_override("font_color", Color(0.45, 1.0, 0.65))
	_credits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_credits)
	_timer = Label.new()
	_timer.add_theme_font_size_override("font_size", 22)
	header.add_child(_timer)
	var close := Button.new()
	close.name = "CloseShop"
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(150, 50)
	close.add_theme_font_size_override("font_size", 22)
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.85, 0.25, 0.28)
	csb.set_corner_radius_all(8)
	for st_name in ["normal", "hover", "pressed", "focus"]:
		close.add_theme_stylebox_override(st_name, csb)
	close.pressed.connect(func(): visible = false)
	close.add_to_group("go_back")
	header.add_child(close)
	_close_btn = close

	# Quick buy: three one-tap packs. Each buys what you can afford.
	var qrow := HBoxContainer.new()
	qrow.add_theme_constant_override("separation", 8)
	root.add_child(qrow)
	for qd in [["eco", Color(0.6, 0.85, 0.7)], ["half", Color(0.95, 0.85, 0.5)], ["full", Color(1.0, 0.6, 0.5)]]:
		var qb := Button.new()
		qb.custom_minimum_size = Vector2(200, 44)
		qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		qb.add_theme_font_size_override("font_size", 16)
		var tier: String = qd[0]
		qb.pressed.connect(func(): quick_buy(tier))
		_quick_buttons[tier] = qb
		_quick_colors[tier] = qd[1]
		qrow.add_child(qb)
	_round_only.append(qrow)
	_refresh_quick()

	# The gun table.
	_grid_box = VBoxContainer.new()
	_grid_box.add_theme_constant_override("separation", 8)
	root.add_child(_grid_box)
	var table := HBoxContainer.new()
	table.name = "GunTable"
	table.add_theme_constant_override("separation", 8)
	_grid_box.add_child(table)
	for c in COLUMNS:
		var col := _column(c[0])
		table.add_child(col.get_parent().get_parent())
		for id in c[1]:
			col.add_child(_item_button("weapon", id))

	# Shields and abilities share the bottom row.
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 8)
	_grid_box.add_child(bottom)
	var shields := _column("SHIELDS")
	var shields_box: Control = shields.get_parent().get_parent()
	shields_box.size_flags_stretch_ratio = 1.0
	bottom.add_child(shields_box)
	_round_only.append(shields_box)
	shields.add_child(_item_button("armor", "light"))
	shields.add_child(_item_button("armor", "heavy"))
	var abil := _column("ABILITIES")
	var abil_box: Control = abil.get_parent().get_parent()
	abil_box.size_flags_stretch_ratio = 3.0
	bottom.add_child(abil_box)
	_round_only.append(abil_box)
	var head_row: HBoxContainer = abil.get_parent().get_child(0)
	_ability_label = head_row.get_child(0)
	var info := Button.new()
	info.text = "WHAT DO THEY DO?"
	info.add_theme_font_size_override("font_size", 14)
	info.custom_minimum_size = Vector2(0, 30)
	info.pressed.connect(show_ability_info)
	head_row.add_child(info)
	var abrow := HBoxContainer.new()
	abrow.add_theme_constant_override("separation", 8)
	abil.add_child(abrow)
	for slot in ["C", "Q", "E"]:
		# Ability cell: the big button buys one more charge; "SELL" refunds one bought this round.
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 4)
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.add_child(_item_button("ability", slot))
		var sell := Button.new()
		sell.text = "SELL"
		sell.custom_minimum_size = Vector2(62, 0)
		sell.add_theme_font_size_override("font_size", 14)
		sell.modulate = Color(1.0, 0.6, 0.55)
		sell.pressed.connect(_on_sell_ability.bind(slot))
		cell.add_child(sell)
		_buttons[-1]["sell"] = sell
		abrow.add_child(cell)
	var hint := Label.new()
	hint.text = HINT_ROUNDS
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(1000, 0)
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.5))
	root.add_child(hint)
	_hint = hint
	resized.connect(_fit)
	_panel.minimum_size_changed.connect(_fit)


var _close_btn: Button


## A table column: a heading band on top, a list underneath. Returns the list (add rows to it);
## the column itself is the list's grandparent.
func _column(title: String) -> VBoxContainer:
	var box := PanelContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(1, 1, 1, 0.035)
	bsb.set_corner_radius_all(8)
	bsb.set_content_margin_all(6)
	box.add_theme_stylebox_override("panel", bsb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	box.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", HEAD_COLOR)
	head.add_child(lbl)
	var line := ColorRect.new()
	line.color = Color(HEAD_COLOR, 0.35)
	line.custom_minimum_size = Vector2(0, 2)
	v.add_child(line)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 5)
	v.add_child(list)
	# list -> v -> box: callers use list.get_parent().get_parent() for the column.
	return list


const HINT_ROUNDS := "Tap a gun or shield you bought this round again to sell it; buying another gun for the same slot swaps it and refunds the first. Tap a gun you already carry for a fresh one (the old one drops for a teammate). Abilities: tap to add a charge, SELL to refund one."
const HINT_DM := "Every gun is free. You keep your pick for each new life. The shop closes when you fire your first shot."


func _item_button(kind: String, id: String) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, ROW_H)
	b.add_theme_font_size_override("font_size", 16)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(_on_item.bind(kind, id))
	var entry := {"button": b, "kind": kind, "id": id}
	if kind == "weapon":
		# Gun rows: a small picture on the left, the name, and the price on the right.
		b.custom_minimum_size = Vector2(244, ROW_H)
		var pic := GunPicture.new()
		pic.def = GameData.weapon(id)
		pic.anchor_top = 0.0
		pic.anchor_bottom = 1.0
		pic.offset_left = 6
		pic.offset_right = 78
		pic.offset_top = 9
		pic.offset_bottom = -9
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(pic)
		var lbl := Label.new()
		lbl.anchor_bottom = 1.0
		lbl.anchor_right = 1.0
		lbl.offset_left = 86
		lbl.offset_right = -8
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lbl)
		var price := Label.new()
		price.anchor_bottom = 1.0
		price.anchor_right = 1.0
		price.offset_left = 86
		price.offset_right = -10
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		price.add_theme_font_size_override("font_size", 15)
		price.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
		price.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(price)
		entry["label"] = lbl
		entry["price"] = price
		entry["picture"] = pic
	_buttons.append(entry)
	return b


## The gun's outline drawn in a shop row (the same pictures as the weapon slots in the HUD).
class GunPicture extends Control:
	var def: Dictionary = {}
	var tint := Color.WHITE

	func _draw() -> void:
		WeaponIcons.draw(self, Rect2(Vector2.ZERO, size), WeaponIcons.kind_of(def), tint)


## Quick buy: runs the player's preset for this tier, or sends them to Settings to define it first.
func quick_buy(tier: String) -> Array:
	if not BuyPresets.is_set(tier):
		var st := SettingsScreen.open(get_tree().current_scene, "Buy presets")
		st.closed.connect(_refresh_quick)
		return []
	var bought := BuyPresets.run(manager, tier)
	Sfx.play("buy", -4.0)
	refresh()
	return bought


func _refresh_quick() -> void:
	for tier in _quick_buttons:
		var set_ := BuyPresets.is_set(tier)
		var b: Button = _quick_buttons[tier]
		b.text = ("QUICK: %s" % BuyPresets.NAMES[tier]) if set_ else ("SET %s PRESET FIRST" % BuyPresets.NAMES[tier])
		b.modulate = _quick_colors[tier] if set_ else Color(0.75, 0.75, 0.75, 0.8)


func _fit() -> void:
	if _panel == null:
		return
	var sz := get_viewport_rect().size
	var need := _panel.get_combined_minimum_size()
	_panel.size = need
	# Scale the whole shop to fit on screen (with a margin), never larger than 1:1 at 1280 x 720.
	var s := minf(minf(sz.x * 0.96 / need.x, sz.y * 0.94 / need.y), sz.y / 640.0)
	_panel.scale = Vector2.ONE * s
	_panel.position = (sz - need * s) * 0.5


func open() -> void:
	visible = true
	_refresh_quick()
	refresh()
	_fit.call_deferred()


func _on_item(kind: String, id: String) -> void:
	var st := manager.human_stats
	if kind == "ability":
		# Abilities stack: every tap buys another charge (up to the max).
		if not manager.human_buy(kind, id):
			Sfx.play("dry_fire", -6.0)
		refresh()
		return
	var owned_this_round := false
	for e in st.buy_refunds:
		if e.kind == kind and (e.id == id):
			owned_this_round = true
	if owned_this_round:
		# Tapping something bought this round sells it back (a free Sidekick is never "bought": tapping
		# it again gets you a fresh one, the old one drops at your feet).
		var slot := id if kind == "armor" else str(GameData.weapon(id).get("slot", ""))
		manager.human_sell(kind, slot)
	else:
		if not manager.human_buy(kind, id):
			Sfx.play("dry_fire", -6.0)
	refresh()


func _on_sell_ability(slot: String) -> void:
	if not manager.human_sell("ability", slot):
		Sfx.play("dry_fire", -6.0)
	refresh()


## Charges of `slot` bought this round (and so sellable).
func _bought_this_round(slot: String) -> int:
	var n := 0
	for e in manager.human_stats.buy_refunds:
		if e.kind == "ability" and e.id == slot:
			n += 1
	return n


func _process(dt: float) -> void:
	if not visible:
		return
	if not manager.human_can_buy():
		visible = false
		return
	_timer.text = "" if manager.is_ffa() else "%ds" % ceili(manager.time_left)
	_refresh_t -= dt
	if _refresh_t <= 0.0:
		_refresh_t = 0.25
		refresh()


func refresh() -> void:
	var st := manager.human_stats
	var dm := manager.is_ffa()
	for n in _round_only:
		(n as Control).visible = not dm
	_hint.text = HINT_DM if dm else HINT_ROUNDS
	_credits.text = "ANY GUN, FREE" if dm else "%d CREDITS" % st.credits
	var round_number := manager.round_no
	var note := ""
	if MatchRules.is_last_before_switch(manager.mode, round_number):
		note = "  •  LAST ROUND BEFORE SWITCH"
	elif MatchRules.is_switch_round(manager.mode, round_number):
		note = "  •  SIDES SWITCHED"
	_title.text = "DEATHMATCH" if dm else "ROUND %d%s" % [round_number, note]
	_title.add_theme_color_override("font_color", MatchHud.SWITCH_AMBER if note != "" else Color.WHITE)
	var kit := st.kit
	if kit:
		_ability_label.text = "ABILITIES  •  %s (%s)" % [kit.agent.get("name", ""), kit.agent.get("role", "")]
	for e in _buttons:
		var b: Button = e.button
		var price := 0
		var name := ""
		var owned := false
		if e.kind == "ability":
			if kit == null:
				b.visible = false
				continue
			var ab := kit.ability(e.id)
			price = kit.price(e.id)
			var n := int(kit.charges[e.id])
			var cap := kit.max_charges(e.id)
			b.text = "%s\n%s   %d/%d" % [ab.get("name", ""), "FREE" if price == 0 else str(price), n, cap]
			b.icon = GameData.ability_icon(str(kit.agent.get("id", "")), e.id)
			b.expand_icon = true
			b.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			b.add_theme_constant_override("icon_max_width", 34)
			b.add_theme_constant_override("h_separation", 8)
			b.disabled = not kit.can_buy(e.id) or price > st.credits
			b.modulate = Color(0.55, 1.0, 0.7) if n >= cap else Color.WHITE
			var sell: Button = e.get("sell")
			if sell:
				sell.disabled = _bought_this_round(e.id) == 0
				sell.modulate.a = 1.0 if not sell.disabled else 0.35
			continue
		if e.kind == "weapon":
			var def := GameData.weapon(e.id)
			price = int(def.get("price", 0))
			name = def.get("name", e.id)
			owned = st.primary == e.id or st.sidearm == e.id
		else:
			var a: Dictionary = GameData.armor.get("types", {}).get(e.id, {})
			price = int(a.get("price", 0))
			name = "%s Shield (%d)" % [e.id.capitalize(), int(a.get("value", 0))]
			# Only the shield you actually have shows OWNED (heavy doesn't mark light as owned).
			owned = st.armor == int(a.get("value", 0))
		var tag := "OWNED" if owned else ("FREE" if dm else str(price))
		var caption := "%s\n%s" % [name, tag]
		if e.has("label"):
			b.text = ""
			(e.label as Label).text = name
			(e.price as Label).text = tag
			(e.price as Label).add_theme_color_override("font_color", Color(0.55, 1.0, 0.7) if owned else Color(0.8, 0.85, 0.9))
			var pic: GunPicture = e.picture
			pic.tint = Color(0.55, 1.0, 0.7) if owned else Color.WHITE
			pic.queue_redraw()
		else:
			b.text = caption
		# A swap counts the refund of what you bought this round in the same slot.
		b.disabled = not owned and not (dm or BuyLogic.can_afford(st, e.kind, e.id))
		if e.kind == "armor" and not owned and st.armor >= int(GameData.armor.get("types", {}).get(e.id, {}).get("value", 0)):
			b.disabled = true   # already wearing a stronger shield
		b.modulate = Color(0.55, 1.0, 0.7) if owned else Color.WHITE
		if e.has("picture") and b.disabled and not owned:
			# Can't afford it: the picture and price fade like the name does.
			(e.picture as GunPicture).tint = Color(1, 1, 1, 0.3)
			(e.picture as GunPicture).queue_redraw()
			(e.price as Label).add_theme_color_override("font_color", Color(1, 0.5, 0.45, 0.6))


## Every ability of your agent with what it does (tap anywhere to close).
func show_ability_info() -> Control:
	var kit: AbilityKit = manager.human_stats.kit if manager.human_stats else null
	if kit == null:
		return null
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.03, 0.05, 0.95)
	sb.content_margin_left = 60
	sb.content_margin_right = 60
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var t := Label.new()
	t.text = "%s  •  %s" % [str(kit.agent.get("name", "")).to_upper(), kit.agent.get("role", "")]
	t.add_theme_font_size_override("font_size", 28)
	v.add_child(t)
	for slot in ["C", "Q", "E", "X"]:
		var ab := kit.ability(slot)
		var l := Label.new()
		var tag := "ULTIMATE" if slot == "X" else ("SIGNATURE" if ab.get("signature", false) else "%d credits" % int(ab.get("price", 0)))
		l.text = "%s   (%s)\n%s" % [str(ab.get("name", "")).to_upper(), tag, ab.get("description", "")]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 18)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var pic := TextureRect.new()
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.texture = GameData.ability_icon(str(kit.agent.get("id", "")), slot)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(60, 60)
		pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if slot == "X":
			pic.modulate = Color(1.0, 0.82, 0.35)
		row.add_child(pic)
		row.add_child(l)
		v.add_child(row)
	var close := Button.new()
	close.text = "CLOSE"
	close.custom_minimum_size = Vector2(0, 56)
	close.add_theme_font_size_override("font_size", 22)
	var layer := CanvasLayer.new()
	layer.layer = 55
	add_child(layer)
	close.pressed.connect(layer.queue_free)
	close.add_to_group("go_back")
	v.add_child(close)
	layer.add_child(panel)
	return panel
