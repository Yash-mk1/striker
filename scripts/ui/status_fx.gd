class_name StatusFx
extends Control
## Screen filters for what is happening to you: frost creeping in from the edges while slowed, a pulsing
## red-orange glow while burning, a soft green glow while healing or boosted. Each is one edge-vignette
## texture whose strength eases in and out, so it costs almost nothing.

var player: Node
var _layers := {}     # name -> [TextureRect, strength 0..1]


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add("frost", Color(0.55, 0.82, 1.0), 0.72, 0.5)
	_add("burn", Color(1.0, 0.32, 0.08), 0.7, 0.45)
	_add("heal", Color(0.3, 1.0, 0.55), 0.45, 0.55)


func _add(key: String, col: Color, edge_alpha: float, inner: float) -> void:
	var g := Gradient.new()
	g.set_color(0, Color(col, 0.0))
	g.set_color(1, Color(col, edge_alpha))
	g.add_point(inner, Color(col, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var tr := TextureRect.new()
	tr.texture = gt
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.modulate.a = 0.0
	tr.visible = false
	add_child(tr)
	_layers[key] = [tr, 0.0]


func _want(key: String) -> float:
	if player == null or not is_instance_valid(player) or not ("status" in player) or player.status == null:
		return 0.0
	var st = player.status
	match key:
		"frost": return 1.0 if st.has("slow") else 0.0
		"burn": return 1.0 if st.has("burn") else 0.0
		"heal": return 0.8 if (st.has("heal") or st.has("stim")) else 0.0
	return 0.0


func _process(dt: float) -> void:
	var t := Time.get_ticks_msec() * 0.001
	for key in _layers:
		var e: Array = _layers[key]
		var tr: TextureRect = e[0]
		e[1] = move_toward(float(e[1]), _want(key), dt * 2.5)
		var a := float(e[1])
		if key == "burn":
			a *= 0.75 + 0.25 * sin(t * 9.0)
		tr.modulate.a = a
		tr.visible = a > 0.01
