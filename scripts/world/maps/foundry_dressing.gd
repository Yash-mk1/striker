class_name FoundryDressing
extends RefCounted
## Visual pass for Foundry. Gameplay (collision, paths, entries) is untouched: the plain
## collision boxes stay, their grey meshes are removed and replaced by textured, merged meshes.
##  - walls/floors: one mesh per (area, texture), built from the same 2 m grid the collision uses,
##    with world-scaled UVs (one texture lookup per map, no triplanar cost)
##  - per-area looks: A = furnace hall (brick), B = loading dock (corrugated iron),
##    mid = library (bookshelves, wood floor, tiger statue), spawns = concrete
## Textures: Poly Haven (CC0). Quality 0 drops normal/ORM maps.

const TEX_DIR := "res://assets/textures/%s/%s_%s.jpg"
const TILE := {   # metres per texture repeat
	"red_brick_03": 2.6, "rusty_metal_02": 2.5, "metal_plate": 1.6, "concrete_floor_worn_001": 3.2,
	"corrugated_iron": 2.2, "painted_metal_shutter": 2.4, "green_metal_rust": 3.0, "concrete_floor_painted": 3.2,
	"dark_wood": 1.6, "wood_floor": 2.2, "painted_plaster_wall": 3.0, "marble_01": 2.4,
	"concrete_wall_003": 4.5, "asphalt_02": 4.0, "metal_grate_rusty": 1.6, "rusty_metal_sheet": 2.6,
	# sunny-town set (procedural, tools/art/make_town_assets.py)
	"stucco_terracotta": 3.0, "stucco_lavender": 3.0, "stucco_cream": 3.0, "sandstone_tiles": 2.4,
	"terracotta_tiles": 2.2, "stone_blocks": 2.0, "roof_tiles": 2.4, "wood_planks": 1.6,
}
# Lookup order matters where areas overlap (e.g. mid top runs into defender spawn).
const AREA_ORDER := ["site_a", "site_b", "atk_spawn", "def_spawn", "courtyard", "a_link", "b_link", "a_link2", "b_link2", "a_link3", "b_link3",
	"a_choke", "b_choke", "a_main", "b_main", "mid_s", "mid_n", "lobby_w", "lobby_e", "def_w", "def_e"]
# Colour identity: A side = terracotta, B side = lavender, middle + links = cream.
const FLOOR := {
	"site_a": "terracotta_tiles", "site_b": "sandstone_tiles", "courtyard": "wood_floor",
	"mid_s": "terracotta_tiles", "mid_n": "terracotta_tiles", "atk_spawn": "sandstone_tiles", "lobby_w": "sandstone_tiles",
	"lobby_e": "sandstone_tiles", "a_main": "sandstone_tiles", "b_main": "sandstone_tiles", "a_choke": "sandstone_tiles",
	"b_choke": "sandstone_tiles", "a_link": "wood_planks", "b_link": "wood_planks", "a_link2": "terracotta_tiles", "b_link2": "terracotta_tiles", "a_link3": "terracotta_tiles", "b_link3": "terracotta_tiles",
	"def_spawn": "terracotta_tiles", "def_w": "sandstone_tiles", "def_e": "sandstone_tiles",
}
const WALL := {
	"site_a": "stucco_terracotta", "site_b": "stucco_lavender", "courtyard": "stucco_cream",
	"mid_s": "stucco_cream", "mid_n": "stucco_cream", "atk_spawn": "stucco_cream",
	"lobby_w": "stucco_terracotta", "lobby_e": "stucco_lavender", "a_main": "stucco_terracotta",
	"a_choke": "stucco_terracotta", "b_main": "stucco_lavender", "b_choke": "stucco_lavender", "a_link": "stucco_cream",
	"b_link": "stucco_cream", "a_link2": "stucco_cream", "b_link2": "stucco_cream", "a_link3": "stucco_cream", "b_link3": "stucco_cream", "def_spawn": "stucco_lavender", "def_w": "stucco_terracotta", "def_e": "stucco_lavender",
}
# Lower band of the wall (height m, texture): bookshelves in the library, wood panelling in the mid halls,
# sandstone blocks everywhere else.
const WAINSCOT := {
	"courtyard": [3.4, "_bookshelf"], "mid_s": [1.2, "dark_wood"], "mid_n": [1.2, "dark_wood"],
	"a_main": [1.0, "stone_blocks"], "b_main": [1.0, "stone_blocks"], "site_a": [1.0, "stone_blocks"],
	"site_b": [1.0, "stone_blocks"], "def_spawn": [1.0, "stone_blocks"], "atk_spawn": [1.0, "stone_blocks"],
	"a_choke": [1.0, "stone_blocks"], "b_choke": [1.0, "stone_blocks"], "lobby_w": [1.0, "stone_blocks"],
	"lobby_e": [1.0, "stone_blocks"], "def_w": [1.0, "stone_blocks"], "def_e": [1.0, "stone_blocks"],
	"a_link": [1.0, "stone_blocks"], "b_link": [1.0, "stone_blocks"], "a_link2": [1.0, "stone_blocks"], "b_link2": [1.0, "stone_blocks"], "a_link3": [1.0, "stone_blocks"], "b_link3": [1.0, "stone_blocks"],
}
const TRIM_H := 0.45        # cream cornice band under the roof line
const TRIM_OUT := 0.07
const WINDOW_ATLAS := "res://assets/textures/window_atlas/window_atlas.png"

# Albedo multipliers: tames the bright / very orange scans so players stay the brightest thing.
const TINT := {
	"rusty_metal_02": Color(0.62, 0.6, 0.58), "rusty_metal_sheet": Color(0.6, 0.56, 0.54),
	"concrete_wall_003": Color(0.68, 0.66, 0.64), "painted_plaster_wall": Color(0.86, 0.84, 0.8),
	"concrete_floor_worn_001": Color(0.78, 0.76, 0.74), "red_brick_03": Color(0.9, 0.86, 0.84),
	"marble_01": Color(0.92, 0.9, 0.86), "corrugated_iron": Color(0.82, 0.84, 0.86),
	"stucco_terracotta": Color(0.97, 0.95, 0.94), "stucco_lavender": Color(0.97, 0.97, 1.0),
	"stone_blocks": Color(0.88, 0.86, 0.83), "sandstone_tiles": Color(0.84, 0.82, 0.79),
	"stucco_cream": Color(0.9, 0.86, 0.8), "terracotta_tiles": Color(0.92, 0.9, 0.88), "wood_floor": Color(0.9, 0.88, 0.85),
}

static var _mat_cache: Dictionary = {}

## Baked contact shadow for the floor (tools/art/bake_floor_mask.gd + bake_floor_ao.py): floors darken into every
## wall base and crate. Sampled through UV2, so it costs one extra texture read and no extra draw call.
const FLOOR_AO := "res://assets/textures/ao/foundry_floor_ao.png"
const AO_SHADE := Color(0.42, 0.35, 0.55)   # wall / crate base tint (multiplies the albedo): cool and dark, not grey


static func _ao_uv(x: float, z: float) -> Vector2:
	var b := FoundryMap.BOUNDS
	return Vector2((x - b.position.x) / b.size.x, (z - b.position.y) / b.size.y)


## Vertex colours for a quad whose corners 0,1 sit at the bottom: darker at the base, clear by `reach` metres up.
static func _base_shade(h0: float, h1: float, reach: float) -> Array:
	var c0 := AO_SHADE.lerp(Color.WHITE, clampf(h0 / reach, 0.0, 1.0))
	var c1 := AO_SHADE.lerp(Color.WHITE, clampf(h1 / reach, 0.0, 1.0))
	return [c0, c0, c1, c1]


static func area_of(x: float, z: float) -> String:
	for k in AREA_ORDER:
		var r: Array = FoundryMap.AREAS[k]
		if x >= r[0] and x <= r[1] and z >= r[2] and z <= r[3]:
			return k
	return ""


static func material(id: String) -> BaseMaterial3D:
	var key := "%s@%d" % [id, Settings.quality]
	if _mat_cache.has(key):
		return _mat_cache[key]
	if id.begins_with("ao:"):   # floor material + the baked contact-shadow layer (UV2 = position on the map)
		var fm2: BaseMaterial3D = material(id.substr(3)).duplicate()
		if Settings.quality >= 1 and ResourceLoader.exists(FLOOR_AO):
			fm2.detail_enabled = true
			fm2.detail_albedo = load(FLOOR_AO)
			fm2.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			fm2.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
		_mat_cache[key] = fm2
		return fm2
	if id == "_tops":   # wall tops: terracotta roof tiles
		return material("roof_tiles")
	if id == "_lantern":
		var lm := WorldStyle.emissive(Color(1.0, 0.78, 0.45), 2.6)
		_mat_cache[key] = lm
		return lm
	if id == "_foliage":
		var fm := StandardMaterial3D.new()
		fm.vertex_color_use_as_albedo = true
		fm.roughness = 0.9
		_mat_cache[key] = fm
		return fm
	if id == "_paint":
		var pm := StandardMaterial3D.new()
		pm.vertex_color_use_as_albedo = true
		pm.roughness = 0.78
		pm.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mat_cache[key] = pm
		return pm
	if id == "_window":
		var wm := StandardMaterial3D.new()
		wm.albedo_texture = load(WINDOW_ATLAS)
		wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		wm.alpha_scissor_threshold = 0.5
		wm.roughness = 0.8
		wm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_mat_cache[key] = wm
		return wm
	var m: BaseMaterial3D
	if id == "_bookshelf":
		m = StandardMaterial3D.new()
		m.albedo_texture = bookshelf_texture()
		m.roughness = 0.85
	elif Settings.quality >= 1:
		var o := ORMMaterial3D.new()
		o.albedo_texture = load(TEX_DIR % [id, id, "diff"])
		o.normal_enabled = true
		o.normal_texture = load(TEX_DIR % [id, id, "nor_gl"])
		o.orm_texture = load(TEX_DIR % [id, id, "arm"])
		m = o
	else:
		m = StandardMaterial3D.new()
		m.albedo_texture = load(TEX_DIR % [id, id, "diff"])
		m.roughness = 0.85
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_color = TINT.get(id, Color.WHITE)
	m.vertex_color_use_as_albedo = true   # walls and crates carry a darker base (baked AO)
	_mat_cache[key] = m
	return m


## Procedural library shelves: dark wood frame, rows of book spines (no texture file needed).
static func bookshelf_texture() -> ImageTexture:
	var key := "_bookshelf_tex"
	if _mat_cache.has(key):
		return _mat_cache[key]
	var w := 512
	var h := 512
	var img := Image.create(w, h, true, Image.FORMAT_RGB8)
	var wood := Color(0.22, 0.13, 0.08)
	img.fill(wood)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spines := [Color(0.45, 0.12, 0.1), Color(0.12, 0.25, 0.18), Color(0.13, 0.17, 0.32), Color(0.5, 0.36, 0.16),
		Color(0.32, 0.2, 0.12), Color(0.55, 0.5, 0.4), Color(0.25, 0.08, 0.12), Color(0.18, 0.18, 0.2)]
	var rows := 4
	var row_h := h / rows
	for r in rows:
		var y0 := r * row_h + 10
		var y1 := (r + 1) * row_h - 14
		var x := 14
		while x < w - 14:
			var bw := rng.randi_range(9, 22)
			var top := y0 + rng.randi_range(0, 22)
			var c: Color = spines[rng.randi() % spines.size()] * rng.randf_range(0.8, 1.15)
			if rng.randf() < 0.08:     # gap / leaning book
				x += bw
				continue
			for yy in range(top, y1):
				for xx in range(x, mini(x + bw - 1, w - 14)):
					var shade := 1.0 - 0.25 * absf(float(xx - x) / bw - 0.5) * 2.0
					img.set_pixel(xx, yy, c * shade)
			# gold bands on the spine
			for band_y in [top + 8, y1 - 10]:
				for xx in range(x + 1, mini(x + bw - 2, w - 14)):
					img.set_pixel(xx, band_y, Color(0.7, 0.55, 0.25))
			x += bw
		# shelf board
		for yy in range(y1, y1 + 14):
			for xx in w:
				img.set_pixel(xx, yy, wood * (1.25 if yy < y1 + 3 else 0.9))
	# side posts
	for yy in h:
		for xx in 14:
			img.set_pixel(xx, yy, wood * 1.1)
			img.set_pixel(w - 1 - xx, yy, wood * 1.1)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_mat_cache[key] = tex
	return tex


# ---------------------------------------------------------------- mesh building

class Batch:
	var st := SurfaceTool.new()
	var count := 0
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)


static func _batch(batches: Dictionary, key: String) -> Batch:
	if not batches.has(key):
		batches[key] = Batch.new()
	return batches[key]


## Adds a quad; corners in any consistent order, oriented to face `n` (Godot front = clockwise).
static func quad(b: Batch, p: Array, uv: Array, n: Vector3, col: Array = [], uv2: Array = []) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		b.st.set_normal(n)
		b.st.set_uv(uv[i])
		if not col.is_empty():
			b.st.set_color(col[i])
		if not uv2.is_empty():
			b.st.set_uv2(uv2[i])
		b.st.add_vertex(p[i])
	b.count += 1


static func _wall_face(batches: Dictionary, area: String, a: Vector3, c: Vector3, n: Vector3) -> void:
	# a/c: bottom corners of the face (y = 0); builds the main band and the optional lower band.
	var top := FoundryMap.WALL_HEIGHT
	var along := (c - a).normalized()
	var u0 := (a.x * along.x + a.z * along.z)
	var u1 := (c.x * along.x + c.z * along.z)
	var split := 0.0
	if WAINSCOT.has(area):
		var w: Array = WAINSCOT[area]
		split = float(w[0])
		var tex: String = w[1]
		var b0 := _batch(batches, area + "|" + tex)
		if tex == "_bookshelf":
			# one shelf unit per 2 m, full height of the band
			quad(b0, [a, c, c + Vector3(0, split, 0), a + Vector3(0, split, 0)],
				[Vector2(u0 / 2.0, 1), Vector2(u1 / 2.0, 1), Vector2(u1 / 2.0, 0), Vector2(u0 / 2.0, 0)], n,
				_base_shade(0.0, split, 1.4))
		else:
			var t0: float = TILE[tex]
			quad(b0, [a, c, c + Vector3(0, split, 0), a + Vector3(0, split, 0)],
				[Vector2(u0 / t0, split / t0), Vector2(u1 / t0, split / t0), Vector2(u1 / t0, 0), Vector2(u0 / t0, 0)], n,
				_base_shade(0.0, split, 1.1))
	var tex2: String = WALL[area]
	var t: float = TILE[tex2]
	var b := _batch(batches, area + "|" + tex2)
	var lo := Vector3(0, split, 0)
	var body_top := top - TRIM_H
	var hi := Vector3(0, body_top, 0)
	quad(b, [a + lo, c + lo, c + hi, a + hi],
		[Vector2(u0 / t, (body_top - split) / t), Vector2(u1 / t, (body_top - split) / t), Vector2(u1 / t, 0), Vector2(u0 / t, 0)], n,
		_base_shade(split, body_top, 1.1))
	# Cream cornice band that sticks out a little: a shadow line along every roof edge.
	var tb := _batch(batches, "trim|stucco_cream")
	var tt: float = TILE["stucco_cream"]
	var out := n * TRIM_OUT
	var ty := Vector3(0, top, 0)
	quad(tb, [a + hi + out, c + hi + out, c + ty + out, a + ty + out],
		[Vector2(u0 / tt, TRIM_H / tt), Vector2(u1 / tt, TRIM_H / tt), Vector2(u1 / tt, 0), Vector2(u0 / tt, 0)], n)
	quad(tb, [a + hi, c + hi, c + hi + out, a + hi + out],
		[Vector2(u0 / tt, 0), Vector2(u1 / tt, 0), Vector2(u1 / tt, TRIM_OUT / tt), Vector2(u0 / tt, TRIM_OUT / tt)], Vector3.DOWN)
	_decorate_face(batches, area, a, c, n, split)


static func _hash01(a: Vector3, n: Vector3, salt: int) -> float:
	var h := (int(a.x * 7.0 + 2000.0) * 73856093) ^ (int(a.z * 7.0 + 2000.0) * 19349663) \
		^ (int(n.x * 3.0 + n.z * 5.0 + 11.0) * 83492791) ^ (salt * 2654435761)
	h = (h >> 5) & 0xFFFFF
	return float(h % 10007) / 10007.0


static func _sz(n: Vector3, along: float, up: float, depth: float) -> Vector3:
	return Vector3(depth, up, along) if absf(n.x) > 0.5 else Vector3(along, up, depth)


static func _window_quad(batches: Dictionary, mid: Vector3, left: Vector3, n: Vector3, cell: int, w: float, y0: float, h: float) -> void:
	var wb := _batch(batches, "windows|_window")
	var p := mid + n * 0.025
	var hw := w * 0.5
	# stone sill under every window, painted shutters on about half of them
	uv_box(_batch(batches, "sills|stone_blocks"), p + Vector3(0, y0 - 0.05, 0), _sz(n, w + 0.34, 0.1, 0.22), 1.2)
	if _hash01(mid, n, 60 + cell) < 0.5:
		var pb := _batch(batches, "shutters|_paint")
		var pal: Array = FoundryDetail.PAINT
		pb.st.set_color(pal[int(_hash01(mid, n, 61 + cell) * pal.size()) % pal.size()])
		for sgn in [-1.0, 1.0]:
			uv_box(pb, p + left * ((hw + 0.2) * sgn) + Vector3(0, y0 + h * 0.5, 0), _sz(n, 0.36, h, 0.05), 1.0)
	var u0 := cell * 0.25 + 0.004
	var u1 := (cell + 1) * 0.25 - 0.004
	quad(wb, [p - left * hw + Vector3(0, y0, 0), p + left * hw + Vector3(0, y0, 0),
		p + left * hw + Vector3(0, y0 + h, 0), p - left * hw + Vector3(0, y0 + h, 0)],
		[Vector2(u0, 1), Vector2(u1, 1), Vector2(u1, 0), Vector2(u0, 0)], n)


## Arched windows, doors, wooden balconies, potted plants and lanterns on a wall face. Deterministic per
## face; everything merges into a handful of shared batches (windows, balconies, pots, foliage, lanterns).
static func _decorate_face(batches: Dictionary, area: String, a: Vector3, c: Vector3, n: Vector3, split: float) -> void:
	if area == "courtyard":      # the library keeps its bookshelf walls
		return
	var mid := (a + c) * 0.5
	var left := n.cross(Vector3.UP)
	if FoundryHaven.applies(area):
		FoundryHaven.eave(batches, a, c, n)
		var hv := _hash01(a, n, 21)
		if hv < 0.2:
			FoundryHaven.arched_door(batches, mid, left, n)
			return
		if hv < 0.42:
			_window_quad(batches, mid, left, n, int(_hash01(a, n, 3) * 3.0), 1.3, 1.75, 1.95)
			FoundryHaven.awning(batches, mid, left, n, 3.95, _hash01(a, n, 22))
			return
	elif FoundryHaven.doors_only(area) and _hash01(a, n, 21) < 0.14:
		FoundryHaven.arched_door(batches, mid, left, n)
		return
	var r := _hash01(a, n, 1)
	var balcony := false
	if r < 0.07:
		balcony = true
		_window_quad(batches, mid, left, n, int(_hash01(a, n, 2) * 3.0), 0.95, 3.05, 1.42)
		var wood := _batch(batches, "balcony|dark_wood")
		var wt: float = TILE["dark_wood"]
		uv_box(wood, mid + n * 0.32 + Vector3(0, 2.95, 0), _sz(n, 1.5, 0.12, 0.64), wt)
		uv_box(wood, mid + n * 0.62 + Vector3(0, 3.85, 0), _sz(n, 1.5, 0.07, 0.07), wt)             # front rail
		for sgn in [-1.0, 1.0]:
			uv_box(wood, mid + n * 0.32 + left * (0.72 * sgn) + Vector3(0, 3.85, 0), _sz(n, 0.07, 0.07, 0.64), wt)  # side rails
			for k in 3:
				uv_box(wood, mid + n * 0.62 + left * (0.72 * sgn * (1.0 - k * 0.5)) + Vector3(0, 3.38, 0), _sz(n, 0.06, 0.86, 0.06), wt)
			uv_box(wood, mid + n * 0.12 + left * (0.5 * sgn) + Vector3(0, 2.7, 0), _sz(n, 0.08, 0.3, 0.2), wt)   # brackets
	elif r < 0.34:
		_window_quad(batches, mid, left, n, int(_hash01(a, n, 3) * 3.0), 1.3, 1.75, 1.95)
	elif r < 0.39 and split <= 1.3:
		_window_quad(batches, mid, left, n, 3, 1.3, 0.0, 1.95)
	var rp := _hash01(a, n, 4)
	if rp < 0.11 and not balcony:   # potted plant against the wall
		var pb := _batch(batches, "pots|terracotta_tiles")
		var pc := mid + n * 0.36 + left * (_hash01(a, n, 5) - 0.5) * 1.0
		uv_box(pb, pc + Vector3(0, 0.24, 0), _sz(n, 0.5, 0.48, 0.5), 0.5)
		var fb := _batch(batches, "foliage|_foliage")
		var g := 0.5 + 0.3 * _hash01(a, n, 6)
		_ico(fb, pc + Vector3(0, 0.78, 0), 0.42, Color(0.1, g * 0.55, 0.14))
		_ico(fb, pc + Vector3(0.1, 1.15, 0.05), 0.28, Color(0.16, g * 0.68, 0.16))
	var rl := _hash01(a, n, 7)
	if rl < (0.24 if FoundryMap.ROOFED.has(area) else 0.1):     # wall lantern (more in covered rooms)
		var lb := _batch(batches, "lantern|_lantern")
		uv_box(lb, mid + n * 0.14 + left * 0.5 + Vector3(0, 2.7, 0), _sz(n, 0.2, 0.38, 0.2), 1.0)
		var arm := _batch(batches, "lantern_arm|dark_wood")
		uv_box(arm, mid + n * 0.07 + left * 0.5 + Vector3(0, 2.95, 0), _sz(n, 0.05, 0.05, 0.14), 1.0)


## Low-poly blob (icosahedron) in one colour, for foliage.
static func _ico(b: Batch, centre: Vector3, radius: float, col: Color) -> void:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v := [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	for tri in f:
		var p0: Vector3 = (v[tri[0]] as Vector3).normalized() * radius + centre
		var p1: Vector3 = (v[tri[1]] as Vector3).normalized() * radius + centre
		var p2: Vector3 = (v[tri[2]] as Vector3).normalized() * radius + centre
		var nn := (p1 - p0).cross(p2 - p0).normalized()
		if nn.dot((p0 + p1 + p2) / 3.0 - centre) > 0.0:
			var tmp := p1
			p1 = p2
			p2 = tmp
			nn = -nn
		for p in [p0, p1, p2]:
			b.st.set_color(col * (0.85 + 0.3 * (((p as Vector3).y - centre.y) / radius * 0.5 + 0.5)))
			b.st.set_normal(((p as Vector3) - centre).normalized())
			b.st.set_uv(Vector2.ZERO)
			b.st.add_vertex(p)
	b.count += 20


## Box with world-scaled UVs on every face (no bottom).
static func uv_box(b: Batch, center: Vector3, size: Vector3, tile: float, ao_reach := 0.0) -> void:
	var h := size * 0.5
	var c := center
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 0, -1)],
		[Vector3(0, 0, 1), Vector3(-1, 0, 0)], [Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v := n.cross(u) if n.y == 0.0 else Vector3(0, 0, 1)
		if n.y == 0.0:
			v = Vector3.UP
		var hu := absf(u.dot(h))
		var hv := absf(v.dot(h))
		var o := c + n * absf(n.dot(h))
		var pts := [o - u * hu - v * hv, o + u * hu - v * hv, o + u * hu + v * hv, o - u * hu + v * hv]
		var uvs := []
		var cols := []
		for p in pts:
			var pp: Vector3 = p
			uvs.append(Vector2(pp.dot(u) / tile, -pp.dot(v) / tile))
			if ao_reach > 0.0:
				cols.append(AO_SHADE.lerp(Color.WHITE, clampf((pp.y - (c.y - h.y)) / ao_reach, 0.0, 1.0)))
		quad(b, pts, uvs, n, cols)


static func cover_texture(c: Array) -> String:
	var x := float(c[0])
	var z := float(c[1])
	var area := area_of(x, z)
	var tall := float(c[3]) >= 2.5
	match area:
		"site_a", "a_link", "a_link2", "a_link3", "def_w": return "stone_blocks"
		"site_b", "b_link", "b_link2", "b_link3", "def_e": return "wood_planks"
		"courtyard", "mid_s", "mid_n": return "dark_wood"
	if x < -8.0:
		return "stone_blocks"
	if x > 8.0:
		return "wood_planks"
	return "stucco_cream" if tall else "wood_planks"


## Build the dressing under `map`. Returns stats for the perf readout / tests.
static func apply(map: FoundryMap) -> Dictionary:
	# Remove the grey prototype meshes (collision stays).
	for n in map.proto_visuals:
		if is_instance_valid(n):
			for c in (n as Node).get_children():
				if c is MeshInstance3D:
					c.queue_free()
			if n is MeshInstance3D:
				(n as Node).queue_free()
	var batches := {}
	var cell := FoundryMap.CELL
	var b0 := FoundryMap.BOUNDS
	var nx := int(b0.size.x / cell)
	var nz := int(b0.size.y / cell)
	var walk := func(i: int, j: int) -> bool:
		if i < 0 or j < 0 or i >= nx or j >= nz:
			return false
		return FoundryMap.is_walkable_point(b0.position.x + (i + 0.5) * cell, b0.position.y + (j + 0.5) * cell)
	var tops := _batch(batches, "tops|_tops")
	for j in nz:
		for i in nx:
			var x0 := b0.position.x + i * cell
			var z0 := b0.position.y + j * cell
			var x1 := x0 + cell
			var z1 := z0 + cell
			if not walk.call(i, j):
				var y := FoundryMap.WALL_HEIGHT
				var t: float = TILE["roof_tiles"]
				quad(tops, [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)],
					[Vector2(x0 / t, z0 / t), Vector2(x1 / t, z0 / t), Vector2(x1 / t, z1 / t), Vector2(x0 / t, z1 / t)], Vector3.UP)
				continue
			var area := area_of(x0 + cell * 0.5, z0 + cell * 0.5)
			if area == "":
				continue
			if FoundryMap.ROOFED.has(area):   # covered room: wooden underside + tiled roof (the roof also shadows the sun out)
				var yc := FoundryMap.WALL_HEIGHT
				var cb2 := _batch(batches, "ceil|wood_planks")
				var tw: float = TILE["wood_planks"]
				quad(cb2, [Vector3(x0, yc, z0), Vector3(x1, yc, z0), Vector3(x1, yc, z1), Vector3(x0, yc, z1)],
					[Vector2(x0 / tw, z0 / tw), Vector2(x1 / tw, z0 / tw), Vector2(x1 / tw, z1 / tw), Vector2(x0 / tw, z1 / tw)], Vector3.DOWN)
				var rb := _batch(batches, "roof|_tops")
				var tr: float = TILE["roof_tiles"]
				quad(rb, [Vector3(x0, yc + 0.02, z0), Vector3(x1, yc + 0.02, z0), Vector3(x1, yc + 0.02, z1), Vector3(x0, yc + 0.02, z1)],
					[Vector2(x0 / tr, z0 / tr), Vector2(x1 / tr, z0 / tr), Vector2(x1 / tr, z1 / tr), Vector2(x0 / tr, z1 / tr)], Vector3.UP)
			var ft: String = FLOOR[area]
			var tile: float = TILE[ft]
			var fb := _batch(batches, "floor_" + area + "|" + ft)
			quad(fb, [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)],
				[Vector2(x0 / tile, z0 / tile), Vector2(x1 / tile, z0 / tile), Vector2(x1 / tile, z1 / tile), Vector2(x0 / tile, z1 / tile)], Vector3.UP,
				[], [_ao_uv(x0, z0), _ao_uv(x1, z0), _ao_uv(x1, z1), _ao_uv(x0, z1)])
			if not walk.call(i - 1, j):
				_wall_face(batches, area, Vector3(x0, 0, z1), Vector3(x0, 0, z0), Vector3(1, 0, 0))
			if not walk.call(i + 1, j):
				_wall_face(batches, area, Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(-1, 0, 0))
			if not walk.call(i, j - 1):
				_wall_face(batches, area, Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(0, 0, 1))
			if not walk.call(i, j + 1):
				_wall_face(batches, area, Vector3(x1, 0, z1), Vector3(x0, 0, z1), Vector3(0, 0, -1))
	# Cover boxes
	for c in FoundryMap.COVER:
		if FoundryMap.is_statue_cover(c):
			continue
		var tex := cover_texture(c)
		var cb := _batch(batches, "cover_%s|%s" % [area_of(float(c[0]), float(c[1])), tex])
		uv_box(cb, Vector3(c[0], float(c[3]) * 0.5, c[1]), Vector3(c[2], c[3], c[4]), TILE[tex], 1.0)
	var root := Node3D.new()
	root.name = "Dressing"
	map.add_child(root)
	var stats := {"meshes": 0, "quads": 0}
	for key in batches:
		var b: Batch = batches[key]
		if b.count == 0:
			continue
		b.st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.name = (key as String).replace("|", "__")
		mi.mesh = b.st.commit()
		var mat_id: String = (key as String).split("|")[1]
		mi.material_override = material(("ao:" + mat_id) if (key as String).begins_with("floor_") else mat_id)
		# Floors and wall tops never shadow anything the player sees: skip the shadow pass.
		if (key as String).begins_with("floor_") or (key as String).begins_with("tops") or (key as String).begins_with("ceil") \
				or (key as String).begins_with("windows") or (key as String).begins_with("lantern|"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		stats.meshes += 1
		stats.quads += b.count
	FoundryProps.build(map, root)
	var det := FoundryDetail.build(map, root)
	stats["detail_quads"] = det.quads
	FoundryProps.lighting(map)
	# Same material, same part of the map -> one mesh (fewer draw calls, same picture).
	var sb := StaticBatch.batch(root) if Settings.map_batching else {"before": 0, "after": 0}
	stats["draws_before_batch"] = sb.before
	stats["draws_after_batch"] = sb.after
	return stats
