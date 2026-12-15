class_name WeaponIcons
extends RefCounted
## Gun pictures (barrel to the right) for the weapon slot buttons, the kill feed and the shop. Every gun
## has its own silhouette, rendered from its 3D model by tools/icons/render_gun_icons.gd into
## assets/icons/guns/<id>.png; the shapes drawn in code below are only a fallback for a gun without one.

const ICON_DIR := "res://assets/icons/guns/"
static var _tex_cache: Dictionary = {}


## The icon key for a weapon: its own id when it has a picture, else a generic shape.
static func kind_of(def: Dictionary) -> String:
	var id := str(def.get("id", ""))
	if id != "" and _texture(id) != null:
		return id
	return generic_kind(def)


static func _texture(id: String) -> Texture2D:
	if not _tex_cache.has(id):
		var path := ICON_DIR + id + ".png"
		_tex_cache[id] = load(path) if ResourceLoader.exists(path) else null
	return _tex_cache[id]


static func generic_kind(def: Dictionary) -> String:
	var cat := str(def.get("category", "")).to_lower()
	if def.get("slot", "") == "melee" or cat == "melee":
		return "knife"
	if def.get("slot", "") == "sidearm" or cat == "sidearm" or cat == "pistol":
		return "pistol"
	if cat == "sniper":
		return "sniper"
	if cat == "smg":
		return "smg"
	if cat == "shotgun":
		return "shotgun"
	if cat == "heavy":
		return "heavy"
	if def.get("id", "") == "leech":
		return "pistol"
	return "rifle"


## Draws the icon for `kind` inside rect `r`.
static func draw(ci: CanvasItem, r: Rect2, kind: String, col: Color) -> void:
	var tex := _texture(kind)
	if tex != null:
		# Fit the picture inside r, keeping its shape, centred.
		var ts := tex.get_size()
		var k := minf(r.size.x / ts.x, r.size.y / ts.y)
		var sz := ts * k
		ci.draw_texture_rect(tex, Rect2(r.position + (r.size - sz) * 0.5, sz), false, col)
		return
	var o := r.position
	var w := r.size.x
	var h := r.size.y
	var P := func(x: float, y: float) -> Vector2: return o + Vector2(x * w, y * h)
	var poly := func(pts: Array) -> void:
		var arr := PackedVector2Array()
		for p in pts:
			arr.append(P.call(p[0], p[1]))
		ci.draw_colored_polygon(arr, col)
	match kind:
		"rifle":
			poly.call([[0.0, 0.35], [0.22, 0.38], [0.22, 0.62], [0.04, 0.72], [0.0, 0.66]])        # stock
			poly.call([[0.22, 0.32], [0.68, 0.32], [0.68, 0.56], [0.22, 0.56]])                     # receiver
			poly.call([[0.68, 0.38], [1.0, 0.38], [1.0, 0.45], [0.68, 0.45]])                        # barrel
			poly.call([[0.48, 0.56], [0.58, 0.56], [0.62, 0.95], [0.5, 0.95]])                       # magazine
			poly.call([[0.3, 0.56], [0.38, 0.56], [0.34, 0.85], [0.26, 0.85]])                       # grip
			poly.call([[0.38, 0.2], [0.5, 0.2], [0.5, 0.32], [0.38, 0.32]])                          # sight
		"smg":
			poly.call([[0.05, 0.4], [0.25, 0.4], [0.25, 0.52], [0.05, 0.58]])
			poly.call([[0.25, 0.3], [0.75, 0.3], [0.75, 0.56], [0.25, 0.56]])
			poly.call([[0.75, 0.36], [0.92, 0.36], [0.92, 0.46], [0.75, 0.46]])
			poly.call([[0.52, 0.56], [0.62, 0.56], [0.62, 0.98], [0.52, 0.98]])
			poly.call([[0.32, 0.56], [0.42, 0.56], [0.38, 0.86], [0.28, 0.86]])
		"sniper":
			poly.call([[0.0, 0.42], [0.2, 0.42], [0.2, 0.62], [0.02, 0.74], [0.0, 0.68]])
			poly.call([[0.2, 0.4], [0.58, 0.4], [0.58, 0.6], [0.2, 0.6]])
			poly.call([[0.58, 0.45], [1.0, 0.45], [1.0, 0.51], [0.58, 0.51]])
			poly.call([[0.26, 0.18], [0.54, 0.18], [0.54, 0.32], [0.26, 0.32]])                      # scope
			poly.call([[0.34, 0.32], [0.38, 0.32], [0.38, 0.4], [0.34, 0.4]])
			poly.call([[0.46, 0.32], [0.5, 0.32], [0.5, 0.4], [0.46, 0.4]])
			poly.call([[0.28, 0.6], [0.36, 0.6], [0.32, 0.86], [0.24, 0.86]])
		"shotgun":
			poly.call([[0.0, 0.4], [0.22, 0.42], [0.22, 0.62], [0.03, 0.74], [0.0, 0.68]])
			poly.call([[0.22, 0.36], [0.52, 0.36], [0.52, 0.58], [0.22, 0.58]])
			poly.call([[0.52, 0.38], [1.0, 0.38], [1.0, 0.47], [0.52, 0.47]])
			poly.call([[0.6, 0.5], [0.86, 0.5], [0.86, 0.62], [0.6, 0.62]])                          # pump
			poly.call([[0.28, 0.58], [0.36, 0.58], [0.32, 0.86], [0.24, 0.86]])
		"heavy":
			poly.call([[0.0, 0.36], [0.2, 0.38], [0.2, 0.62], [0.03, 0.72], [0.0, 0.66]])
			poly.call([[0.2, 0.3], [0.66, 0.3], [0.66, 0.58], [0.2, 0.58]])
			poly.call([[0.66, 0.38], [1.0, 0.38], [1.0, 0.46], [0.66, 0.46]])
			poly.call([[0.38, 0.58], [0.6, 0.58], [0.6, 0.9], [0.38, 0.9]])                          # box mag
			ci.draw_line(P.call(0.84, 0.46), P.call(0.76, 0.86), col, maxf(h * 0.05, 1.5), true)       # bipod
			ci.draw_line(P.call(0.84, 0.46), P.call(0.94, 0.86), col, maxf(h * 0.05, 1.5), true)
		"pistol":
			poly.call([[0.18, 0.22], [0.86, 0.22], [0.86, 0.46], [0.18, 0.46]])                      # slide
			poly.call([[0.2, 0.46], [0.46, 0.46], [0.4, 0.95], [0.16, 0.95]])                        # grip
			poly.call([[0.46, 0.46], [0.62, 0.46], [0.62, 0.52], [0.5, 0.64], [0.46, 0.6]])          # trigger guard
		"knife":
			poly.call([[0.02, 0.44], [0.36, 0.42], [0.36, 0.62], [0.02, 0.6]])                       # handle
			poly.call([[0.36, 0.34], [0.42, 0.34], [0.42, 0.72], [0.36, 0.72]])                      # guard
			poly.call([[0.42, 0.42], [0.82, 0.42], [1.0, 0.52], [0.82, 0.62], [0.42, 0.62]])         # blade
