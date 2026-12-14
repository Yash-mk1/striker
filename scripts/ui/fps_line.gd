class_name FpsLine
extends RefCounted
## The FPS counter line (Settings > Show FPS counter). Not a button, but listed in the button layout
## editor so it can be dragged anywhere and resized, like the kill banner. The HUD draws it.

const ID := "fps_line"
const DEFAULT_ANCHOR := Vector2(0.5, 0.972)   # bottom centre, under the weapon slots: clear of the camera cutout, minimap and banners
const RADIUS := 15.0                          # reference pixels at 720p: the text size
const WIDE := 44.0                            # editor grab box, in radii
const SAMPLE := "60 FPS  16.7 ms  worst 18  hitches 0  •  300 draws  160k tris  •  Q1 L0 80%  OC0 MB0"


static func placement() -> Array:
	var o: Array = Settings.button_layout.get(ID, [])
	if o.size() == 3:
		return [Vector2(float(o[0]), float(o[1])), float(o[2])]
	return [DEFAULT_ANCHOR, 1.0]


## Box the line takes up, centred on `c`, for text size `r`.
static func rect(font: Font, c: Vector2, r: float, text: String) -> Rect2:
	var fs := int(maxf(r, 9.0))
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return Rect2(c - Vector2(w * 0.5 + fs * 0.5, fs * 0.8), Vector2(w + fs, fs * 1.6))


## Draws the line centred on `c` on a dark strip, so it reads over a bright sky.
static func draw(ci: CanvasItem, font: Font, c: Vector2, r: float, text: String) -> void:
	var fs := int(maxf(r, 9.0))
	var box := rect(font, c, r, text)
	ci.draw_rect(box, Color(0, 0, 0, 0.55))
	ci.draw_string(font, Vector2(box.position.x + fs * 0.5, c.y + fs * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
		Color(0.6, 1, 0.6, 0.95))
