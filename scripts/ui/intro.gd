class_name Intro
extends Control
## Opening screen: the IRONX artwork while the theme starts. Tap to skip.
## It hands over to the main menu on its own; the theme keeps playing there
## and fades out when you leave the menu.

const ART := preload("res://assets/brand/intro_art.png")
const BG := Color(6.0 / 255.0, 3.0 / 255.0, 12.0 / 255.0)   # the artwork's edge colour
const SHOW_SECONDS := 6.5    # long enough for the theme to hit its stride (about 4 s in)
const MENU := "res://scenes/main.tscn"

var _t := 0.0
var _press_seen := false
var _leaving := false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var art := TextureRect.new()
	art.texture = ART
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.set_anchors_preset(Control.PRESET_FULL_RECT)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art)
	var hint := Label.new()
	hint.text = "TAP TO SKIP"
	hint.add_theme_font_size_override("font_size", 18)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hint.offset_right = -36
	hint.offset_bottom = -26
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	Sfx.play_theme()


func _process(dt: float) -> void:
	# Clamped so a long first frame (the app still loading) doesn't eat the screen time.
	_t += minf(dt, 0.1)
	if _t >= SHOW_SECONDS:
		skip()


func _input(event: InputEvent) -> void:
	if not (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey):
		return
	# Skip on release, so the same tap can't also press something in the menu.
	if event.is_pressed():
		_press_seen = true
	elif _press_seen:
		skip()


func skip() -> void:
	if _leaving:
		return
	_leaving = true
	get_tree().change_scene_to_file.call_deferred(MENU)
