class_name Intro
extends Control
## Opening screen: the IRONX artwork (the same picture as the boot splash, so there is no jump) with a
## loading bar. While it is up the main menu, the agent models and the guns load on a background thread,
## and it stays until the menu has drawn a few frames, so the menu opens without a freeze. The theme
## starts here and keeps playing in the menu. There is nothing to tap: it moves on when loading is done.

const ART := preload("res://assets/brand/intro_art.png")
const BG := Color(6.0 / 255.0, 3.0 / 255.0, 12.0 / 255.0)   # the artwork's edge colour
const MENU := "res://scenes/main.tscn"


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
	Sfx.play_theme()
	LoadingScreen.go(get_tree(), MENU, true)
