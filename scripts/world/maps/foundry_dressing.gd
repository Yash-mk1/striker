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
}
# Lookup order matters where areas overlap (e.g. mid top runs into defender spawn).
const AREA_ORDER := ["site_a", "site_b", "atk_spawn", "def_spawn", "courtyard", "a_link", "b_link",
	"a_choke", "b_choke", "a_main", "b_main", "mid_s", "mid_n", "lobby_w", "lobby_e", "def_w", "def_e"]
const FLOOR := {
	"site_a": "concrete_floor_worn_001", "site_b": "concrete_floor_painted", "courtyard": "wood_floor",
	"mid_s": "wood_floor", "mid_n": "wood_floor", "atk_spawn": "asphalt_02", "lobby_w": "asphalt_02",
	"lobby_e": "asphalt_02", "a_main": "asphalt_02", "b_main": "asphalt_02", "a_choke": "concrete_floor_worn_001",
	"b_choke": "concrete_floor_painted", "a_link": "metal_grate_rusty", "b_link": "metal_grate_rusty",
	"def_spawn": "concrete_floor_painted", "def_w": "metal_plate", "def_e": "metal_plate",
}
const WALL := {
	"site_a": "red_brick_03", "site_b": "corrugated_iron", "courtyard": "painted_plaster_wall",
	"mid_s": "painted_plaster_wall", "mid_n": "painted_plaster_wall", "atk_spawn": "concrete_wall_003",
	"lobby_w": "concrete_wall_003", "lobby_e": "concrete_wall_003", "a_main": "red_brick_03",
	"a_choke": "red_brick_03", "b_main": "corrugated_iron", "b_choke": "corrugated_iron", "a_link": "red_brick_03",
	"b_link": "corrugated_iron", "def_spawn": "painted_plaster_wall", "def_w": "red_brick_03", "def_e": "corrugated_iron",
}
# Lower band of the wall (height m, texture): bookshelves in the library, wood panelling in the mid halls.
const WAINSCOT := {
	"courtyard": [3.4, "_bookshelf"], "mid_s": [1.2, "dark_wood"], "mid_n": [1.2, "dark_wood"],
	"a_main": [0.9, "rusty_metal_sheet"], "b_main": [0.8, "green_metal_rust"], "site_b": [1.0, "green_metal_rust"],
	"def_spawn": [1.3, "metal_plate"], "atk_spawn": [0.6, "rusty_metal_sheet"],
}

# Albedo multipliers: tames the bright / very orange scans so players stay the brightest thing.
const TINT := {
	"rusty_metal_02": Color(0.62, 0.6, 0.58), "rusty_metal_sheet": Color(0.6, 0.56, 0.54),
	"concrete_wall_003": Color(0.68, 0.66, 0.64), "painted_plaster_wall": Color(0.86, 0.84, 0.8),
	"concrete_floor_worn_001": Color(0.78, 0.76, 0.74), "red_brick_03": Color(0.9, 0.86, 0.84),
	"marble_01": Color(0.92, 0.9, 0.86), "corrugated_iron": Color(0.82, 0.84, 0.86),
	"_tops": Color(0.36, 0.35, 0.34),
}

static var _mat_cache: Dictionary = {}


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
	if id == "_tops":   # wall tops: dark roof concrete
		var t := material("concrete_wall_003").duplicate() as BaseMaterial3D
		t.albedo_color = TINT["_tops"]
		_mat_cache[key] = t
		return t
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
static func quad(b: Batch, p: Array, uv: Array, n: Vector3) -> void:
	var order := [0, 1, 2, 0, 2, 3]
	if ((p[1] as Vector3) - p[0]).cross((p[2] as Vector3) - p[0]).dot(n) > 0.0:
		order = [0, 2, 1, 0, 3, 2]
	for i in order:
		b.st.set_normal(n)
		b.st.set_uv(uv[i])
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
				[Vector2(u0 / 2.0, 1), Vector2(u1 / 2.0, 1), Vector2(u1 / 2.0, 0), Vector2(u0 / 2.0, 0)], n)
		else:
			var t0: float = TILE[tex]
			quad(b0, [a, c, c + Vector3(0, split, 0), a + Vector3(0, split, 0)],
				[Vector2(u0 / t0, split / t0), Vector2(u1 / t0, split / t0), Vector2(u1 / t0, 0), Vector2(u0 / t0, 0)], n)
	var tex2: String = WALL[area]
	var t: float = TILE[tex2]
	var b := _batch(batches, area + "|" + tex2)
	var lo := Vector3(0, split, 0)
	var hi := Vector3(0, top, 0)
	quad(b, [a + lo, c + lo, c + hi, a + hi],
		[Vector2(u0 / t, (top - split) / t), Vector2(u1 / t, (top - split) / t), Vector2(u1 / t, 0), Vector2(u0 / t, 0)], n)


## Box with world-scaled UVs on every face (no bottom).
static func uv_box(b: Batch, center: Vector3, size: Vector3, tile: float) -> void:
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
		for p in pts:
			var pp: Vector3 = p
			uvs.append(Vector2(pp.dot(u) / tile, -pp.dot(v) / tile))
		quad(b, pts, uvs, n)


static func cover_texture(c: Array) -> String:
	var x := float(c[0])
	var z := float(c[1])
	var area := area_of(x, z)
	var tall := float(c[3]) >= 2.5
	match area:
		"site_a", "a_link", "def_w": return "rusty_metal_02"
		"site_b", "b_link", "def_e": return "green_metal_rust"
		"courtyard", "mid_s", "mid_n": return "dark_wood"
	if x < -8.0:
		return "rusty_metal_sheet"
	if x > 8.0:
		return "green_metal_rust"
	return "concrete_wall_003" if tall else "rusty_metal_02"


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
				var t: float = TILE["concrete_wall_003"]
				quad(tops, [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)],
					[Vector2(x0 / t, z0 / t), Vector2(x1 / t, z0 / t), Vector2(x1 / t, z1 / t), Vector2(x0 / t, z1 / t)], Vector3.UP)
				continue
			var area := area_of(x0 + cell * 0.5, z0 + cell * 0.5)
			if area == "":
				continue
			var ft: String = FLOOR[area]
			var tile: float = TILE[ft]
			var fb := _batch(batches, "floor_" + area + "|" + ft)
			quad(fb, [Vector3(x0, 0, z0), Vector3(x1, 0, z0), Vector3(x1, 0, z1), Vector3(x0, 0, z1)],
				[Vector2(x0 / tile, z0 / tile), Vector2(x1 / tile, z0 / tile), Vector2(x1 / tile, z1 / tile), Vector2(x0 / tile, z1 / tile)], Vector3.UP)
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
		uv_box(cb, Vector3(c[0], float(c[3]) * 0.5, c[1]), Vector3(c[2], c[3], c[4]), TILE[tex])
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
		mi.material_override = material((key as String).split("|")[1])
		# Floors and wall tops never shadow anything the player sees: skip the shadow pass.
		if (key as String).begins_with("floor_") or (key as String).begins_with("tops"):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		stats.meshes += 1
		stats.quads += b.count
	FoundryProps.build(map, root)
	FoundryProps.lighting(map)
	return stats
