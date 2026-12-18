class_name FoundryMap
extends Node3D
## "Foundry": an original two-site competitive map.
## The layout is defined as walkable rectangles; walls are generated as the
## complement on a 2 m grid, so geometry, bot waypoints and the minimap all
## come from the same data.
##
##          Defender spawn (north, -Z)
##     def_w ──┘   mid_n   └── def_e
##   SITE A ── A link ─ courtyard ─ B link ── SITE B
##     A main      mid_s       B main
##     lobby_w ── Attacker spawn ── lobby_e   (south, +Z)
##
## Every way onto a site (main choke, link, heaven path) is exactly SITE_ENTRY_WIDTH wide:
## the diameter of a controller smoke, so one smoke fully blocks an entry.

const SITE_ENTRY_WIDTH := 8.0   # = 2 x controller smoke radius (Smokes / Veil, 4 m)

const BOUNDS := Rect2(-50, -50, 100, 100)
const CELL := 2.0
const WALL_HEIGHT := 5.0

# name: [x0, x1, z0, z1]
const AREAS := {
	"atk_spawn": [-10, 10, 36, 48],
	"lobby_w": [-36, -10, 34, 44],
	"a_main": [-36, -26, 2, 44],
	"a_choke": [-34, -26, -6, 2],
	"lobby_e": [10, 36, 34, 44],
	"b_main": [26, 36, 2, 44],
	"b_choke": [26, 34, -6, 2],
	"mid_s": [-4, 4, 10, 36],
	"courtyard": [-10, 10, -10, 10],
	"mid_n": [-4, 4, -36, -10],
	# Links are bent twice: from the courtyard you step into a small arch hall, turn north up a narrow covered
	# passage, then turn west into the site. No sightline runs from mid into a site (or from site to site).
	"a_link": [-22, -16, -24, -16],
	"a_link3": [-16, -12, -24, -10],
	"a_link2": [-16, -10, -10, -4],
	"b_link": [16, 22, -24, -16],
	"b_link3": [12, 16, -24, -10],
	"b_link2": [10, 16, -10, -4],
	"site_a": [-42, -22, -28, -6],
	"site_b": [22, 42, -28, -6],
	"def_spawn": [-10, 10, -48, -30],
	"def_w": [-30, -10, -38, -28],
	"def_e": [10, 30, -38, -28],
}

const CALLOUTS := {
	"atk_spawn": "Attacker Spawn", "lobby_w": "A Lobby", "a_main": "A Main", "lobby_e": "B Lobby",
	"b_main": "B Main", "mid_s": "Mid Bottom", "courtyard": "Courtyard", "mid_n": "Mid Top",
	"a_link": "A Link", "b_link": "B Link", "a_link2": "A Arch", "b_link2": "B Arch", "a_link3": "A Passage", "b_link3": "B Passage", "site_a": "A Site", "site_b": "B Site",
	"def_spawn": "Defender Spawn", "def_w": "A Heaven Path", "def_e": "B Heaven Path",
	"a_choke": "A Main Choke", "b_choke": "B Main Choke",
}

# [center x, center z, size x, height, size z]
const COVER := [
	[-29, -18, 2.4, 1.3, 2.4], [-38, -10, 2.0, 2.0, 2.0], [-26, -24, 3.0, 1.2, 1.5],
	[-38, -24, 1.5, 2.6, 1.5], [-27, -10, 1.2, 1.2, 1.2],
	[29, -18, 2.4, 1.3, 2.4], [38, -10, 2.0, 2.0, 2.0], [26, -24, 3.0, 1.2, 1.5],
	[38, -24, 1.5, 2.6, 1.5], [27, -10, 1.2, 1.2, 1.2],
	# Library centre: tiger statue = marble plinth + the tiger's body (same 3x3 m footprint as before).
	[0, 0, 3.0, 1.4, 3.0], [0, 0.1, 1.6, 3.95, 2.2], [-7, 1, 1.5, 1.5, 1.5], [7, -1, 1.5, 1.5, 1.5],
	[-33, 22, 1.6, 1.6, 1.6], [-29, 6, 2.0, 1.2, 1.2],
	[33, 22, 1.6, 1.6, 1.6], [29, 6, 2.0, 1.2, 1.2],
	[2.3, -22, 3.0, 1.2, 0.6], [-2.4, 22, 3.0, 1.2, 0.6],
	[-20, 35.5, 1.4, 1.4, 1.4], [20, 35.5, 1.4, 1.4, 1.4],
]

# Plant zones in XZ: [x0, x1, z0, z1]
const PERCHES := [[-37.0, -21.0], [37.0, -21.0], [-27.0, -26.5], [27.0, -26.5]]

const PLANT_ZONES := {"A": [-40, -24, -26, -8], "B": [24, 40, -26, -8]}

const WAYPOINTS := {
	"atk_spawn": [0, 42], "lobby_w": [-22, 39], "a_main_s": [-31, 39], "a_main_mid": [-31, 20],
	"a_main_n": [-31, 2], "a_site_entry": [-31, -8], "a_site": [-32, -14], "a_plant": [-33, -17],
	"a_site_back": [-30, -25], "a_site_w": [-40, -16], "a_site_e": [-25, -15],
	"a_link_g": [-22, -20], "a_link_w": [-18, -20], "a_link_m": [-14, -20], "a_link_e": [-13, -7],
	"courtyard": [0, 6], "court_w": [-7, -7], "court_e": [7, -7], "court_n": [0, -8],
	"mid_s_low": [0, 15], "mid_s_high": [0, 30], "mid_n_low": [0, -15], "mid_n_high": [0, -26],
	"def_spawn": [0, -40], "def_w_e": [-14, -33], "def_w_w": [-28, -33],
	"lobby_e": [22, 39], "b_main_s": [31, 39], "b_main_mid": [31, 20],
	"b_main_n": [31, 2], "b_site_entry": [31, -8], "b_site": [32, -14], "b_plant": [33, -17],
	"b_site_back": [30, -25], "b_site_e": [40, -16], "b_site_w": [25, -15],
	"b_link_g": [22, -20], "b_link_e": [18, -20], "b_link_m": [14, -20], "b_link_w": [13, -7],
	"def_e_w": [14, -33], "def_e_e": [28, -33],
}

const EDGES := [
	["atk_spawn", "lobby_w"], ["lobby_w", "a_main_s"], ["a_main_s", "a_main_mid"], ["a_main_mid", "a_main_n"],
	["a_main_n", "a_site_entry"], ["a_site_entry", "a_site"], ["a_site", "a_plant"], ["a_site", "a_site_back"],
	["a_site", "a_site_w"], ["a_site", "a_site_e"], ["a_plant", "a_site_back"], ["a_plant", "a_site_w"],
	["a_site_e", "a_link_g"], ["a_link_g", "a_link_w"], ["a_link_w", "a_link_m"], ["a_link_m", "a_link_e"], ["a_link_e", "court_w"], ["court_w", "courtyard"],
	["courtyard", "mid_s_low"], ["mid_s_low", "mid_s_high"], ["mid_s_high", "atk_spawn"],
	["court_w", "court_n"], ["court_n", "mid_n_low"], ["mid_n_low", "mid_n_high"], ["mid_n_high", "def_spawn"],
	["def_spawn", "def_w_e"], ["def_w_e", "def_w_w"], ["def_w_w", "a_site_back"],
	["atk_spawn", "lobby_e"], ["lobby_e", "b_main_s"], ["b_main_s", "b_main_mid"], ["b_main_mid", "b_main_n"],
	["b_main_n", "b_site_entry"], ["b_site_entry", "b_site"], ["b_site", "b_plant"], ["b_site", "b_site_back"],
	["b_site", "b_site_e"], ["b_site", "b_site_w"], ["b_plant", "b_site_back"], ["b_plant", "b_site_e"],
	["b_site_w", "b_link_g"], ["b_link_g", "b_link_e"], ["b_link_e", "b_link_m"], ["b_link_m", "b_link_w"], ["b_link_w", "court_e"], ["court_e", "courtyard"],
	["court_e", "court_n"], ["def_spawn", "def_e_w"], ["def_e_w", "def_e_e"], ["def_e_e", "b_site_back"],
]

# Hold spots: [waypoint, look-at x, look-at z]
const DEFENSE_HOLDS := {
	"A": [["a_site_back", -31, -6], ["a_site_w", -31, -4], ["a_site_e", -19, -20]],
	"B": [["b_site_back", 31, -6], ["b_site_e", 31, -4], ["b_site_w", 19, -20]],
	"mid": [["mid_n_low", 0, 12]],
}
const POST_PLANT_HOLDS := {
	"A": [["a_site_entry", -33, -17], ["a_link_w", -33, -17], ["a_site_w", -24, -24], ["a_main_n", -31, -14]],
	"B": [["b_site_entry", 33, -17], ["b_link_e", 33, -17], ["b_site_e", 24, -24], ["b_main_n", 31, -14]],
}
const STAGING := {"A": "a_main_n", "B": "b_main_n"}
const SITE_WAYPOINT := {"A": "a_site", "B": "b_site"}
const PLANT_WAYPOINT := {"A": "a_plant", "B": "b_plant"}

# Everyone starts in their own spawn room. Defenders mirror the attackers at the north end.
const SPAWNS := {
	"attack": [[-6, 43], [-3, 41], [0, 43], [3, 41], [6, 43]],
	"defend": [[-6, -43], [-3, -41], [0, -43], [3, -41], [6, -43]],
}
# Every way into a site or the courtyard, where a smoke or Shifa wall should sit flush:
# [centre x, centre z, wall yaw (0 = wall runs along X, PI/2 = along Z), opening width].
const ENTRANCES := [
	[-30, 1.5, 0.0, 8.0], [30, 1.5, 0.0, 8.0],            # A / B main choke (where attackers come out of main)
	[-30, -6.0, 0.0, 8.0], [30, -6.0, 0.0, 8.0],          # main choke -> site
	[-22, -20.0, PI * 0.5, 8.0], [22, -20.0, PI * 0.5, 8.0],  # link -> site
	[-10, -7.0, PI * 0.5, 6.0], [10, -7.0, PI * 0.5, 6.0],    # link -> courtyard
	[0, -10.0, 0.0, 8.0], [0, 10.0, 0.0, 8.0],            # mid top / mid bottom -> courtyard
	[-26, -28.0, 0.0, 8.0], [26, -28.0, 0.0, 8.0],        # heaven path -> site
]
const SNAP_RADIUS := 4.5
## What each doorway in ENTRANCES is called (same order).
const ENTRANCE_NAMES := [
	"A Main Choke", "B Main Choke", "A Site: Main Door", "B Site: Main Door",
	"A Site: Link Door", "B Site: Link Door", "Courtyard: A Door", "Courtyard: B Door",
	"Courtyard: Top Door", "Courtyard: Bottom Door", "A Site: Heaven Door", "B Site: Heaven Door",
]

# Rooms with a ceiling (drawn by FoundryDressing: wooden underside + tiled roof): Haven-style covered passages,
# spawns and lobbies. Sites, the courtyard and the long mains stay open to the sky.
const ROOFED := ["a_link", "a_link2", "a_link3", "b_link", "b_link2", "b_link3", "def_w", "def_e", "a_choke", "b_choke",
	"atk_spawn", "def_spawn", "lobby_w", "lobby_e"]

# Buy-phase barriers: [center x, center z, size x, size z]. Each team waits in its own spawn
# behind its own barriers (red for attackers, blue for defenders) until the round starts.
const BARRIERS := {
	"attack": [[-10.25, 40, 0.5, 8], [10.25, 40, 0.5, 8], [0, 35.75, 8, 0.5]],
	# The defenders' barrier is pushed out to where the attackers enter: across both
	# main chokes, both links and mid top, so defenders can hold sites and heaven paths in the
	# buy phase but never reach the courtyard. Each span is one 8 m entrance (links are 6 m).
	"defend": [[-30, 1.5, 8, 0.5], [30, 1.5, 8, 0.5], [0, -10.25, 8, 0.5],
			[-10.25, -7, 0.5, 6], [10.25, -7, 0.5, 6]],
}

var sun: DirectionalLight3D
var graph := AStar3D.new()
var wp_ids: Dictionary = {}       # name -> id
var wp_names: Dictionary = {}     # id -> name
var barrier_bodies: Array[StaticBody3D] = []
var wall_rects: Array[Rect2] = []  # for the minimap

var _mats: Dictionary = {}
var proto_visuals: Array = []       # grey prototype meshes, replaced by FoundryDressing
var dressing_stats: Dictionary = {}
static var plain := false           # true = keep the grey prototype look (debug)


static func is_statue_cover(c: Array) -> bool:
	return absf(float(c[0])) < 0.01 and absf(float(c[1])) < 0.5


func build() -> void:
	Footsteps.on_foundry = true
	tree_exiting.connect(func(): Footsteps.on_foundry = false)
	sun = WorldStyle.environment(self, Vector3(-55, -30, 0))
	_mats["floor"] = WorldStyle.surface(Color(0.42, 0.44, 0.47), 1.0, 0.25)
	_mats["wall"] = WorldStyle.surface(Color(0.74, 0.7, 0.64), 2.0, 0.14)
	_mats["wall_dark"] = WorldStyle.surface(Color(0.36, 0.38, 0.42), 2.0, 0.14)
	_mats["crate"] = WorldStyle.surface(Color(0.36, 0.42, 0.33), 0.6, 0.3)
	_mats["metal"] = WorldStyle.surface(Color(0.5, 0.55, 0.6), 0.5, 0.2, 0.35, 0.6)
	_mats["site_a"] = WorldStyle.surface(Color(0.5, 0.38, 0.32), 1.0, 0.22)
	_mats["site_b"] = WorldStyle.surface(Color(0.3, 0.4, 0.5), 1.0, 0.22)
	_mats["spawn_atk"] = WorldStyle.surface(Color(0.46, 0.38, 0.38), 1.0, 0.2)
	_mats["spawn_def"] = WorldStyle.surface(Color(0.34, 0.42, 0.44), 1.0, 0.2)
	_mats["plant"] = WorldStyle.emissive(Color(1.0, 0.75, 0.2), 0.6, 0.18)
	_mats["barrier_atk"] = WorldStyle.emissive(Color(1.0, 0.35, 0.3), 1.0, 0.22)
	_mats["barrier_def"] = WorldStyle.emissive(Color(0.3, 0.85, 1.0), 1.0, 0.22)

	proto_visuals.append(WorldStyle.static_box(self, Vector3(0, -0.5, 0), Vector3(BOUNDS.size.x, 1, BOUNDS.size.y), _mats["floor"]))
	_build_walls()
	_tint("site_a", "site_a")
	_tint("site_b", "site_b")
	_tint("atk_spawn", "spawn_atk")
	_tint("def_spawn", "spawn_def")
	for site in PLANT_ZONES:
		var r: Array = PLANT_ZONES[site]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(r[1] - r[0], 0.02, r[3] - r[2])
		mi.mesh = bm
		mi.material_override = _mats["plant"]
		mi.position = Vector3((r[0] + r[1]) * 0.5, 0.03, (r[2] + r[3]) * 0.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		proto_visuals.append(mi)
	for c in COVER:
		var mat: Material = _mats["crate"] if c[3] < 2.5 else _mats["wall_dark"]
		proto_visuals.append(WorldStyle.static_box(self, Vector3(c[0], c[3] * 0.5, c[1]), Vector3(c[2], c[3], c[4]), mat))
	# Ledges Vatic and Deon can teleport onto (one on each site's outer edge, one in each heaven path).
	for pr in PERCHES:
		Perch.make(self, Vector2(pr[0], pr[1]), Vector3(2.6, 2.8, 2.6))
	_labels()
	_build_graph()
	set_barriers(true)
	_build_occluders()
	if not plain:
		dressing_stats = FoundryDressing.apply(self)


## Occlusion culling: an invisible box inside every wall block (and every tall cover box), so the
## renderer skips whatever is completely hidden behind them (bots, props, effects, whole rooms).
## The Mobile renderer has no depth prepass, so anything not culled is fully shaded even when a
## wall is in front of it. Things that must show through walls (reveal arrows, ally pins) set
## ignore_occlusion_culling. Boxes are shrunk a little so a wall never hides what touches it.
const OCCLUDER_INSET := 0.06


func _build_occluders() -> void:
	var root := Node3D.new()
	root.name = "Occluders"
	add_child(root)
	for r in wall_rects:
		var rr: Rect2 = r
		_occluder_box(root, Vector3(rr.position.x + rr.size.x * 0.5, WALL_HEIGHT * 0.5, rr.position.y + rr.size.y * 0.5),
			Vector3(rr.size.x, WALL_HEIGHT, rr.size.y))
	for c in COVER:
		if float(c[3]) >= 2.5 and not is_statue_cover(c):
			_occluder_box(root, Vector3(c[0], float(c[3]) * 0.5, c[1]), Vector3(c[2], c[3], c[4]))


func _occluder_box(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var s := size - Vector3.ONE * OCCLUDER_INSET * 2.0
	if s.x <= 0.2 or s.y <= 0.2 or s.z <= 0.2:
		return
	var occ := OccluderInstance3D.new()
	var box := BoxOccluder3D.new()
	box.size = s
	occ.occluder = box
	occ.position = center
	parent.add_child(occ)


func _tint(area: String, mat_key: String) -> void:
	var r: Array = AREAS[area]
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(r[1] - r[0], 0.02, r[3] - r[2])
	mi.mesh = bm
	mi.material_override = _mats[mat_key]
	mi.position = Vector3((r[0] + r[1]) * 0.5, 0.01, (r[2] + r[3]) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	proto_visuals.append(mi)


static func is_walkable_point(x: float, z: float) -> bool:
	for k in AREAS:
		var r: Array = AREAS[k]
		if x >= r[0] and x <= r[1] and z >= r[2] and z <= r[3]:
			return true
	return false


static func area_at(pos: Vector3) -> String:
	for k in ["site_a", "site_b", "atk_spawn", "def_spawn", "courtyard", "a_link", "b_link", "a_link2", "b_link2", "a_link3", "b_link3",
			"a_main", "b_main", "mid_s", "mid_n", "lobby_w", "lobby_e", "def_w", "def_e"]:
		var r: Array = AREAS[k]
		if pos.x >= r[0] and pos.x <= r[1] and pos.z >= r[2] and pos.z <= r[3]:
			return k
	return ""


static func plant_site_at(pos: Vector3) -> String:
	for site in PLANT_ZONES:
		var r: Array = PLANT_ZONES[site]
		if pos.x >= r[0] and pos.x <= r[1] and pos.z >= r[2] and pos.z <= r[3]:
			return site
	return ""


## Walls = grid cells not covered by any walkable area, merged into rectangles.
func _build_walls() -> void:
	var nx := int(BOUNDS.size.x / CELL)
	var nz := int(BOUNDS.size.y / CELL)
	var solid := []
	for j in nz:
		var row := []
		for i in nx:
			var cx := BOUNDS.position.x + (i + 0.5) * CELL
			var cz := BOUNDS.position.y + (j + 0.5) * CELL
			row.append(not is_walkable_point(cx, cz))
		solid.append(row)
	# Row runs, then merge identical runs downward.
	var used := []
	for j in nz:
		used.append([])
		for i in nx:
			used[j].append(false)
	for j in nz:
		var i := 0
		while i < nx:
			if not solid[j][i] or used[j][i]:
				i += 1
				continue
			var i2 := i
			while i2 + 1 < nx and solid[j][i2 + 1] and not used[j][i2 + 1]:
				i2 += 1
			var j2 := j
			var can := true
			while can and j2 + 1 < nz:
				for k in range(i, i2 + 1):
					if not solid[j2 + 1][k] or used[j2 + 1][k]:
						can = false
						break
				if can:
					j2 += 1
			for jj in range(j, j2 + 1):
				for ii in range(i, i2 + 1):
					used[jj][ii] = true
			var x0 := BOUNDS.position.x + i * CELL
			var z0 := BOUNDS.position.y + j * CELL
			var sx := (i2 - i + 1) * CELL
			var sz := (j2 - j + 1) * CELL
			wall_rects.append(Rect2(x0, z0, sx, sz))
			var mat: Material = _mats["wall"] if (i + j) % 3 != 0 else _mats["wall_dark"]
			proto_visuals.append(WorldStyle.static_box(self, Vector3(x0 + sx * 0.5, WALL_HEIGHT * 0.5, z0 + sz * 0.5),
				Vector3(sx, WALL_HEIGHT, sz), mat))
			i = i2 + 1


func _labels() -> void:
	for spec in [["A", Vector3(-42.0, 3.2, -17), 90], ["B", Vector3(42.0, 3.2, -17), -90]]:
		var l := Label3D.new()
		l.text = spec[0]
		l.font_size = 420
		l.outline_size = 24
		l.pixel_size = 0.01
		l.modulate = Color(1, 0.85, 0.4)
		l.position = spec[1] + Vector3(0.05 if spec[0] == "A" else -0.05, 0, 0)
		l.rotation_degrees.y = spec[2]
		add_child(l)
	for k in CALLOUTS:
		var r: Array = AREAS[k]
		var l2 := Label3D.new()
		l2.text = CALLOUTS[k].to_upper()
		l2.font_size = 64
		l2.outline_size = 8
		l2.pixel_size = 0.01
		l2.modulate = Color(1, 1, 1, 0.35)
		l2.rotation_degrees.x = -90
		l2.position = Vector3((r[0] + r[1]) * 0.5, 0.04, (r[2] + r[3]) * 0.5 + 2.0)
		l2.visibility_range_end = 22.0      # floor text is unreadable further away: don't draw it
		add_child(l2)


func _build_graph() -> void:
	var id := 0
	for n in WAYPOINTS:
		var p: Array = WAYPOINTS[n]
		graph.add_point(id, Vector3(p[0], 0, p[1]))
		wp_ids[n] = id
		wp_names[id] = n
		id += 1
	for e in EDGES:
		graph.connect_points(wp_ids[e[0]], wp_ids[e[1]])


## Snaps a smoke / wall spot to the nearest entrance so it sits flush across the opening.
## `fwd` (flat facing) is only used for walls: the wall must face the opening (across it, not along it).
## A readable name for a spot on the map: the doorway it sits in, or the area around it.
static func place_name(pos: Vector3) -> String:
	for i in ENTRANCES.size():
		var e: Array = ENTRANCES[i]
		if Vector2(pos.x - float(e[0]), pos.z - float(e[1])).length() < 1.0:
			return ENTRANCE_NAMES[i]
	var best := ""
	var best_d := INF
	for k in CALLOUTS:
		var r: Array = AREAS[k]
		var dx := maxf(maxf(float(r[0]) - pos.x, pos.x - float(r[1])), 0.0)
		var dz := maxf(maxf(float(r[2]) - pos.z, pos.z - float(r[3])), 0.0)
		var d := Vector2(dx, dz).length()
		if d < best_d:
			best_d = d
			best = CALLOUTS[k]
	return best if best_d < 0.5 else ("Near " + best)


## Returns {pos, yaw, snapped, width}; unchanged pos/yaw when nothing is close enough.
static func snap_to_entrance(pos: Vector3, fwd: Vector3 = Vector3.ZERO, need_facing: bool = false) -> Dictionary:
	var best := -1
	var best_d := SNAP_RADIUS
	for i in ENTRANCES.size():
		var e: Array = ENTRANCES[i]
		var d := Vector2(pos.x - float(e[0]), pos.z - float(e[1])).length()
		if d >= best_d:
			continue
		if need_facing and fwd.length() > 0.01:
			var yaw := float(e[2])
			var normal := Vector2(sin(yaw), cos(yaw))
			if absf(normal.dot(Vector2(fwd.x, fwd.z).normalized())) < 0.5:
				continue
		best = i
		best_d = d
	if best < 0:
		return {"pos": pos, "yaw": atan2(fwd.x, fwd.z), "snapped": false, "width": 0.0}
	var en: Array = ENTRANCES[best]
	return {"pos": Vector3(float(en[0]), pos.y, float(en[1])), "yaw": float(en[2]), "snapped": true, "width": float(en[3])}


func set_barriers(on: bool) -> void:
	for b in barrier_bodies:
		b.queue_free()
	barrier_bodies.clear()
	if not on:
		return
	for side in BARRIERS:
		var mat: Material = _mats["barrier_atk"] if side == "attack" else _mats["barrier_def"]
		for spec in BARRIERS[side]:
			var b := WorldStyle.static_box(self, Vector3(spec[0], 2.0, spec[1]), Vector3(spec[2], 4.0, spec[3]), mat)
			barrier_bodies.append(b)


func wp(name: String) -> Vector3:
	var p: Array = WAYPOINTS[name]
	return Vector3(p[0], 0, p[1])


func nearest_wp(pos: Vector3) -> int:
	return graph.get_closest_point(Vector3(pos.x, 0, pos.z))


## Nearest waypoint that can actually be walked to in a straight line (the plain
## nearest one can be on the other side of a wall, which made bots run into walls).
func nearest_reachable_wp(pos: Vector3) -> int:
	var flat := Vector3(pos.x, 0, pos.z)
	var ids := Array(graph.get_point_ids())
	ids.sort_custom(func(a, b): return graph.get_point_position(a).distance_squared_to(flat) < graph.get_point_position(b).distance_squared_to(flat))
	for i in mini(ids.size(), 6):
		if clear_walk(flat, graph.get_point_position(ids[i])):
			return ids[i]
	return ids[0] if not ids.is_empty() else -1


## True if a bot can walk straight from a to b (no wall or cover at hip or knee height).
func clear_walk(a: Vector3, b: Vector3) -> bool:
	if not is_inside_tree():
		return true
	var space := get_world_3d().direct_space_state
	for h in [0.45, 1.0]:
		var q := PhysicsRayQueryParameters3D.create(Vector3(a.x, h, a.z), Vector3(b.x, h, b.z), Ballistics.MASK_WORLD)
		if not space.intersect_ray(q).is_empty():
			return false
	return true


## True if `p` is open floor (not inside a wall or crate).
func open_floor(p: Vector3) -> bool:
	if not is_walkable_point(p.x, p.z):
		return false
	if not is_inside_tree():
		return true
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 6.0, p.z), Vector3(p.x, -1.0, p.z), Ballistics.MASK_WORLD)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.position.y < 0.3


## Path of world points from `from` to a position, through the waypoint graph.
## A goal inside cover, or not reachable from the last waypoint, is replaced by that waypoint.
func path_to(from: Vector3, to: Vector3) -> PackedVector3Array:
	var a := nearest_reachable_wp(from)
	var b := nearest_reachable_wp(to)
	var out := PackedVector3Array()
	if a < 0 or b < 0:
		out.append(Vector3(to.x, 0, to.z))
		return out
	for p in graph.get_point_path(a, b):
		out.append(p)
	var goal := Vector3(to.x, 0, to.z)
	if open_floor(goal) and (out.is_empty() or clear_walk(out[out.size() - 1], goal)):
		out.append(goal)
	# Skip the first waypoint if we can already walk straight to the second (no back-tracking).
	if out.size() >= 2 and clear_walk(Vector3(from.x, 0, from.z), out[1]) \
			and Vector3(from.x, 0, from.z).distance_to(out[1]) < out[0].distance_to(out[1]):
		out.remove_at(0)
	return out


func spawn_transform(side: String, idx: int) -> Transform3D:
	var p: Array = SPAWNS[side][idx % 5]
	var pos := Vector3(p[0], 0.05, p[1])
	var look := Vector3(0, 0, -1) if side == "attack" else Vector3(0, 0, 1)
	return Transform3D(Basis.looking_at(look, Vector3.UP), pos)
