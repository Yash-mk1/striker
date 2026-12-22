class_name MapLayouts
extends RefCounted
## Every competitive map's data: the walkable rectangles (walls are generated as their complement on a 2 m grid),
## callouts, cover, bot waypoints, holds, spawns, doorways, barriers, plus the look (floor / wall textures, light).
## FoundryMap builds whichever layout is in use (FoundryMap.use); the minimap, bots, callouts and Deathmatch all
## read the same data, so a new map is one more dictionary here.

const IDS := ["foundry", "monsoon"]

const FOUNDRY := {
	"id": "foundry",
	"name": "Foundry",
	"blurb": "Sunny old town: two sites, a library courtyard in the middle, bent covered links.",
	"bounds": Rect2(-50, -50, 100, 100),
	"areas": {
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
	},
	"callouts": {
		"atk_spawn": "Attacker Spawn", "lobby_w": "A Lobby", "a_main": "A Main", "lobby_e": "B Lobby",
		"b_main": "B Main", "mid_s": "Mid Bottom", "courtyard": "Courtyard", "mid_n": "Mid Top",
		"a_link": "A Link", "b_link": "B Link", "a_link2": "A Arch", "b_link2": "B Arch", "a_link3": "A Passage", "b_link3": "B Passage", "site_a": "A Site", "site_b": "B Site",
		"def_spawn": "Defender Spawn", "def_w": "A Heaven Path", "def_e": "B Heaven Path",
		"a_choke": "A Main Choke", "b_choke": "B Main Choke",
	},
	"cover": [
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
	],
	"perches": [[-37.0, -21.0], [37.0, -21.0], [-27.0, -26.5], [27.0, -26.5]],
	"plant_zones": {"A": [-40, -24, -26, -8], "B": [24, 40, -26, -8]},
	"waypoints": {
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
	},
	"edges": [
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
	],
	"defense_holds": {
		"A": [["a_site_back", -31, -6], ["a_site_w", -31, -4], ["a_site_e", -19, -20]],
		"B": [["b_site_back", 31, -6], ["b_site_e", 31, -4], ["b_site_w", 19, -20]],
		"mid": [["mid_n_low", 0, 12]],
	},
	"post_plant_holds": {
		"A": [["a_site_entry", -33, -17], ["a_link_w", -33, -17], ["a_site_w", -24, -24], ["a_main_n", -31, -14]],
		"B": [["b_site_entry", 33, -17], ["b_link_e", 33, -17], ["b_site_e", 24, -24], ["b_main_n", 31, -14]],
	},
	"staging": {"A": "a_main_n", "B": "b_main_n"},
	"site_waypoint": {"A": "a_site", "B": "b_site"},
	"plant_waypoint": {"A": "a_plant", "B": "b_plant"},
	"spawns": {
		"attack": [[-6, 43], [-3, 41], [0, 43], [3, 41], [6, 43]],
		"defend": [[-6, -43], [-3, -41], [0, -43], [3, -41], [6, -43]],
	},
	"entrances": [
		[-30, 1.5, 0.0, 8.0], [30, 1.5, 0.0, 8.0],            # A / B main choke (where attackers come out of main)
		[-30, -6.0, 0.0, 8.0], [30, -6.0, 0.0, 8.0],          # main choke -> site
		[-22, -20.0, PI * 0.5, 8.0], [22, -20.0, PI * 0.5, 8.0],  # link -> site
		[-10, -7.0, PI * 0.5, 6.0], [10, -7.0, PI * 0.5, 6.0],    # link -> courtyard
		[0, -10.0, 0.0, 8.0], [0, 10.0, 0.0, 8.0],            # mid top / mid bottom -> courtyard
		[-26, -28.0, 0.0, 8.0], [26, -28.0, 0.0, 8.0],        # heaven path -> site
	],
	"entrance_names": [
		"A Main Choke", "B Main Choke", "A Site: Main Door", "B Site: Main Door",
		"A Site: Link Door", "B Site: Link Door", "Courtyard: A Door", "Courtyard: B Door",
		"Courtyard: Top Door", "Courtyard: Bottom Door", "A Site: Heaven Door", "B Site: Heaven Door",
	],
	"roofed": ["a_link", "a_link2", "a_link3", "b_link", "b_link2", "b_link3", "def_w", "def_e", "a_choke", "b_choke",
		"atk_spawn", "def_spawn", "lobby_w", "lobby_e"],
	"barriers": {
		"attack": [[-10.25, 40, 0.5, 8], [10.25, 40, 0.5, 8], [0, 35.75, 8, 0.5]],
		# The defenders' barrier is pushed out to where the attackers enter: across both
		# main chokes, both links and mid top, so defenders can hold sites and heaven paths in the
		# buy phase but never reach the courtyard. Each span is one 8 m entrance (links are 6 m).
		"defend": [[-30, 1.5, 8, 0.5], [30, 1.5, 8, 0.5], [0, -10.25, 8, 0.5],
				[-10.25, -7, 0.5, 6], [10.25, -7, 0.5, 6]],
	},
	"statue": true,
	"area_order": ["site_a", "site_b", "atk_spawn", "def_spawn", "courtyard", "a_link", "b_link", "a_link2", "b_link2", "a_link3",
		"b_link3", "a_main", "b_main", "mid_s", "mid_n", "lobby_w", "lobby_e", "def_w", "def_e"],
	"site_labels": [["A", Vector3(-41.95, 3.2, -17), 90], ["B", Vector3(41.95, 3.2, -17), -90]],
	"dress_order": ["site_a", "site_b", "atk_spawn", "def_spawn", "courtyard", "a_link", "b_link", "a_link2", "b_link2", "a_link3", "b_link3",
		"a_choke", "b_choke", "a_main", "b_main", "mid_s", "mid_n", "lobby_w", "lobby_e", "def_w", "def_e"],
	"floor": {
		"site_a": "terracotta_tiles", "site_b": "sandstone_tiles", "courtyard": "wood_floor",
		"mid_s": "terracotta_tiles", "mid_n": "terracotta_tiles", "atk_spawn": "sandstone_tiles", "lobby_w": "sandstone_tiles",
		"lobby_e": "sandstone_tiles", "a_main": "sandstone_tiles", "b_main": "sandstone_tiles", "a_choke": "sandstone_tiles",
		"b_choke": "sandstone_tiles", "a_link": "wood_planks", "b_link": "wood_planks", "a_link2": "terracotta_tiles", "b_link2": "terracotta_tiles", "a_link3": "terracotta_tiles", "b_link3": "terracotta_tiles",
		"def_spawn": "terracotta_tiles", "def_w": "sandstone_tiles", "def_e": "sandstone_tiles",
	},
	"wall": {
		"site_a": "stucco_terracotta", "site_b": "stucco_lavender", "courtyard": "stucco_cream",
		"mid_s": "stucco_cream", "mid_n": "stucco_cream", "atk_spawn": "stucco_cream",
		"lobby_w": "stucco_terracotta", "lobby_e": "stucco_lavender", "a_main": "stucco_terracotta",
		"a_choke": "stucco_terracotta", "b_main": "stucco_lavender", "b_choke": "stucco_lavender", "a_link": "stucco_cream",
		"b_link": "stucco_cream", "a_link2": "stucco_cream", "b_link2": "stucco_cream", "a_link3": "stucco_cream", "b_link3": "stucco_cream", "def_spawn": "painted_plaster_wall", "def_w": "stucco_terracotta", "def_e": "stucco_lavender",
	},
	"wainscot": {
		"courtyard": [3.4, "_bookshelf"], "mid_s": [1.2, "dark_wood"], "mid_n": [1.2, "dark_wood"],
		"a_main": [1.0, "stone_blocks"], "b_main": [1.0, "stone_blocks"], "site_a": [1.0, "stone_blocks"],
		"site_b": [1.0, "stone_blocks"], "def_spawn": [1.0, "stone_blocks"], "atk_spawn": [1.0, "stone_blocks"],
		"a_choke": [1.0, "stone_blocks"], "b_choke": [1.0, "stone_blocks"], "lobby_w": [1.0, "stone_blocks"],
		"lobby_e": [1.0, "stone_blocks"], "def_w": [1.0, "stone_blocks"], "def_e": [1.0, "stone_blocks"],
		"a_link": [1.0, "stone_blocks"], "b_link": [1.0, "stone_blocks"], "a_link2": [1.0, "stone_blocks"], "b_link2": [1.0, "stone_blocks"], "a_link3": [1.0, "stone_blocks"], "b_link3": [1.0, "stone_blocks"],
	},
	"cover_tex": {"site_a": "stone_blocks", "a_link": "stone_blocks", "a_link2": "stone_blocks", "a_link3": "stone_blocks",
		"def_w": "stone_blocks", "site_b": "wood_planks", "b_link": "wood_planks", "b_link2": "wood_planks",
		"b_link3": "wood_planks", "def_e": "wood_planks", "courtyard": "dark_wood", "mid_s": "dark_wood", "mid_n": "dark_wood"},
	"haven": ["site_a", "a_main", "site_b", "b_main", "mid_s", "mid_n"],
	"haven_doors": ["lobby_w", "lobby_e", "atk_spawn", "def_spawn", "def_w", "def_e"],
	"plain_floor": ["courtyard", "atk_spawn", "def_spawn"],
	"lanes": ["a_main", "b_main", "mid_s", "mid_n"],
	"manholes": [[0, 28], [0, -28], [-31, 14], [31, 14], [-8, 40], [8, 40], [-14, -33], [14, -33]],
	"mosaics": [[-32.5, -17.0], [32.5, -17.0]],
	"motes": [[-32, -17, 9, 8], [32, -17, 9, 8], [0, 0, 8, 8]],
	"bunting": [
		[-36, 14, -26, 14], [26, 14, 36, 14], [-36, 24, -26, 24], [26, 24, 36, 24], [-36, 30, -26, 30], [26, 30, 36, 30],
		[-4, 16, 4, 16], [-4, 26, 4, 26], [-4, -16, 4, -16], [-4, -24, 4, -24],
		[-42, -14, -22, -14], [22, -14, 42, -14], [-42, -22, -22, -22], [22, -22, 42, -22]],
	"floor_ao": "res://assets/textures/ao/foundry_floor_ao.png",
	"props": "foundry",
	# --- bots and abilities
	"side_areas": {"A": ["site_a", "a_main", "a_link", "a_link2", "a_link3", "lobby_w"],
		"B": ["site_b", "b_main", "b_link", "b_link2", "b_link3", "lobby_e"]},
	"lurk": {"A": "a_link_e", "B": "b_link_w"},
	"recon": ["a_main_mid", "b_main_mid"],
	"lock_centres": {"A": Vector3(-32, 0, -16), "B": Vector3(32, 0, -16), "Mid": Vector3(0, 0, 0)},
	"lock_entrances": {"A": [1, 4, 10], "B": [3, 5, 11], "Mid": [6, 7, 8, 9]},
	"light": {"sky": "res://assets/sky/sky_foundry.jpg", "skyline": "res://assets/sky/skyline_foundry.png", "bounce": 1.25, "sun_az": 58.7, "sun_el": 42.0, "sun_color": Color(1.0, 0.88, 0.7), "sun_energy": 1.42,
		"ambient": Color(0.6, 0.62, 0.9), "ambient_energy": 0.52, "fog": Color(0.95, 0.82, 0.76), "fog_density": 0.0024,
		"exposure": 0.92, "saturation": 1.1, "contrast": 1.1, "sky_energy": 1.0, "ground": Color(0.9, 0.86, 0.84),
		"far": ["stucco_terracotta", "stucco_lavender", "stucco_cream", "stucco_terracotta", "stucco_lavender"]},
}

const MONSOON := {
	"id": "monsoon",
	"name": "Monsoon",
	"blurb": "Rain-washed brick quarter, late afternoon: a long lane to A, a tea-house short, a garage into B.",
	"bounds": Rect2(-50, -50, 100, 100),
	#            Defender spawn (north, -Z)
	#   A backstreet ──┘  canal walk  └── B backstreet
	#   SITE A ── A short ─ tea house ─ MARKET ─ spice arcade ─ B window ── SITE B
	#   A long                          market lane            garage ─ B gate
	#   A lobby ─────── station yard ── Attacker spawn ── B lobby ── B main   (south, +Z)
	"areas": {
		"atk_spawn": [-8, 8, 36, 48],
		"atk_yard": [-24, 24, 28, 36],
		"a_lobby": [-46, -24, 28, 36],
		"a_long": [-46, -38, -14, 28],
		"site_a": [-46, -22, -34, -14],
		# A short bends twice: market -> tea house (west) -> short (north) -> site. No sightline from the market.
		"a_hall": [-22, -12, 0, 6],
		"a_short": [-30, -22, -14, 6],
		"market": [-12, 12, -6, 14],
		"mid_s": [4, 12, 14, 28],
		"mid_n": [-4, 4, -36, -6],
		# B window: market -> spice arcade (east) -> arcade (north) -> a 2 m window into the site's west wall.
		"b_link": [12, 20, -4, 2],
		"b_link2": [14, 20, -20, -4],
		"b_link3": [20, 22, -20, -14],
		"site_b": [22, 44, -32, -12],
		"b_lobby": [24, 42, 28, 36],
		"b_main": [34, 42, 4, 28],
		"b_elbow": [26, 42, -4, 4],
		"b_choke": [26, 34, -12, -4],
		"def_spawn": [-8, 8, -48, -36],
		"def_w": [-30, -8, -42, -34],
		"def_e": [8, 30, -42, -32],
	},
	"callouts": {
		"atk_spawn": "Attacker Spawn", "atk_yard": "Station Yard", "a_lobby": "A Lobby", "a_long": "A Long",
		"site_a": "A Site", "a_hall": "Tea House", "a_short": "A Short", "market": "Market", "mid_s": "Market Lane",
		"mid_n": "Canal Walk", "b_link": "Spice Arcade", "b_link2": "Arcade", "b_link3": "B Window", "site_b": "B Site",
		"b_lobby": "B Lobby", "b_main": "B Main", "b_elbow": "Garage", "b_choke": "B Gate", "def_spawn": "Defender Spawn",
		"def_w": "A Backstreet", "def_e": "B Backstreet",
	},
	"cover": [
		[-33, -26, 3.0, 1.3, 2.0], [-29, -18, 1.6, 2.0, 1.6], [-28, -28, 2.4, 1.2, 1.6], [-44, -18, 1.5, 1.5, 1.5],
		[33, -22, 3.0, 1.3, 2.0], [27, -26, 1.6, 1.6, 1.6], [40, -16, 1.4, 1.2, 2.4], [28, -16, 1.2, 1.2, 1.2],
		# Market: a tall shrine stops the long look from the canal down the market lane (spawn to spawn).
		[5, 4, 4.0, 3.4, 4.0], [-7, -2, 2.0, 1.2, 1.2], [-6, 10, 1.6, 1.6, 1.6], [9, -3, 1.4, 1.4, 1.4],
		[-42, 14, 1.6, 1.6, 1.6], [-40, 0, 2.0, 1.2, 1.2], [40, 20, 1.6, 1.6, 1.6], [36, 10, 1.2, 1.2, 2.0],
		[-16, 30, 1.4, 1.4, 1.4], [16, 30, 1.4, 1.4, 1.4], [2.3, -24, 3.0, 1.2, 0.6], [-24, -6, 1.2, 1.2, 1.2],
		[30, 0, 1.6, 1.4, 1.6],
	],
	"statue": false,
	"perches": [[-44.0, -32.0], [42.0, -30.0], [-20.0, -40.5], [20.0, -40.0]],
	"plant_zones": {"A": [-44, -26, -32, -18], "B": [26, 42, -30, -16]},
	"waypoints": {
		"atk_spawn": [0, 42], "atk_yard": [0, 32], "atk_yard_w": [-20, 32], "atk_yard_e": [20, 32], "a_lobby": [-34, 32],
		"a_long_s": [-44, 24], "a_long_mid": [-44, 6], "a_long_n": [-44, -10], "a_site_entry": [-42, -16],
		"a_site": [-36, -20], "a_plant": [-38, -27], "a_site_back": [-30, -32], "a_site_w": [-44, -24], "a_site_e": [-25, -22],
		"a_short_n": [-25, -10], "a_short_s": [-26, 3], "a_hall": [-17, 3], "market_w": [-9, 3], "market": [-2, 4],
		"market_n": [0, -3], "market_e": [9, 1], "market_s": [8, 12], "mid_s": [8, 21], "mid_s_s": [8, 26],
		"mid_n_low": [0, -14], "mid_n_high": [0, -28], "b_link": [16, -1], "b_link2": [17, -12], "b_link3": [21, -17],
		"b_site_w": [25, -18], "b_site": [37, -18], "b_plant": [34, -26], "b_site_back": [26, -30], "b_site_e": [42, -20],
		"b_site_entry": [30, -14], "b_choke": [30, -8], "b_elbow": [34, 0], "b_main_n": [38, 6], "b_main_mid": [38, 16],
		"b_main_s": [38, 26], "b_lobby": [32, 32], "def_spawn": [0, -42], "def_w_e": [-12, -38], "def_w_w": [-26, -38],
		"def_e_w": [12, -37], "def_e_e": [26, -36],
	},
	"edges": [
		["atk_spawn", "atk_yard"], ["atk_yard", "atk_yard_w"], ["atk_yard", "atk_yard_e"], ["atk_yard_w", "a_lobby"],
		["a_lobby", "a_long_s"], ["a_long_s", "a_long_mid"], ["a_long_mid", "a_long_n"], ["a_long_n", "a_site_entry"],
		["a_site_entry", "a_site"], ["a_site_entry", "a_site_w"], ["a_site", "a_plant"], ["a_site", "a_site_w"],
		["a_site", "a_site_e"], ["a_plant", "a_site_back"], ["a_plant", "a_site_w"],
		["a_site_e", "a_short_n"], ["a_site", "a_short_n"], ["a_short_n", "a_short_s"], ["a_short_s", "a_hall"],
		["a_hall", "market_w"], ["market_w", "market"], ["market", "market_n"], ["market", "market_s"],
		["market_n", "market_e"], ["market_s", "market_e"], ["market_s", "mid_s"], ["mid_s", "mid_s_s"], ["mid_s_s", "atk_yard"],
		["market_n", "mid_n_low"], ["mid_n_low", "mid_n_high"], ["mid_n_high", "def_spawn"],
		["market_e", "b_link"], ["b_link", "b_link2"], ["b_link2", "b_link3"], ["b_link3", "b_site_w"],
		["b_site_w", "b_site"], ["b_site", "b_plant"], ["b_site", "b_site_e"], ["b_site", "b_site_entry"],
		["b_plant", "b_site_back"], ["b_plant", "b_site_e"],
		["b_site_entry", "b_choke"], ["b_choke", "b_elbow"], ["b_elbow", "b_main_n"], ["b_main_n", "b_main_mid"],
		["b_main_mid", "b_main_s"], ["b_main_s", "b_lobby"], ["b_lobby", "atk_yard_e"],
		["def_spawn", "def_w_e"], ["def_w_e", "def_w_w"], ["def_w_w", "a_site_back"],
		["def_spawn", "def_e_w"], ["def_e_w", "def_e_e"], ["def_e_e", "b_site_back"],
	],
	"defense_holds": {
		"A": [["a_site_back", -26, -12], ["a_site_w", -42, -12], ["a_plant", -42, -14]],
		"B": [["b_site_back", 30, -12], ["b_site_e", 30, -12], ["b_site_w", 21, -17]],
		"mid": [["mid_n_low", 0, 4]],
	},
	"post_plant_holds": {
		"A": [["a_site_entry", -38, -27], ["a_short_n", -38, -27], ["a_site_w", -30, -30], ["a_long_n", -38, -24]],
		"B": [["b_site_entry", 34, -26], ["b_link3", 34, -26], ["b_site_e", 28, -28], ["b_choke", 34, -22]],
	},
	"staging": {"A": "a_long_n", "B": "b_choke"},
	"site_waypoint": {"A": "a_site", "B": "b_site"},
	"plant_waypoint": {"A": "a_plant", "B": "b_plant"},
	"spawns": {
		"attack": [[-6, 43], [-3, 41], [0, 43], [3, 41], [6, 43]],
		"defend": [[-6, -43], [-3, -41], [0, -43], [3, -41], [6, -43]],
	},
	"entrances": [
		[-42, -14.0, 0.0, 8.0], [-26, -14.0, 0.0, 8.0], [-26, -34.0, 0.0, 8.0],       # A long / A short / backstreet -> A
		[-22, 3.0, PI * 0.5, 6.0], [-12, 3.0, PI * 0.5, 6.0],                        # tea house doors
		[0, -6.0, 0.0, 8.0], [8, 14.0, 0.0, 8.0], [12, -1.0, PI * 0.5, 6.0],         # canal / lane / arcade -> market
		[21, -17.0, PI * 0.5, 6.0], [30, -12.0, 0.0, 8.0], [26, -32.0, 0.0, 8.0],    # window / gate / backstreet -> B
		[38, 4.0, 0.0, 8.0], [-42, 28.0, 0.0, 8.0],                                  # B main -> garage, A lobby -> long
	],
	"entrance_names": [
		"A Site: Long Door", "A Site: Short Door", "A Site: Backstreet Door", "Tea House: Short Door",
		"Tea House: Market Door", "Market: Canal Door", "Market: Lane Door", "Market: Arcade Door", "B Window",
		"B Site: Gate", "B Site: Backstreet Door", "Garage Door", "A Long: Lobby Door",
	],
	"roofed": ["a_hall", "b_link", "b_link2", "b_link3", "b_elbow", "def_w", "def_e", "atk_spawn", "def_spawn", "a_lobby", "b_lobby"],
	"barriers": {
		"attack": [[0, 35.75, 16, 0.5]],
		# Defenders may hold both sites, the canal walk and the arcade, but not reach the market or the lanes.
		"defend": [[-42, -12.25, 8, 0.5], [-26, -12.25, 8, 0.5], [0, -8.25, 8, 0.5], [17, -6.25, 6, 0.5], [30, -6.25, 8, 0.5]],
	},
	"area_order": ["site_a", "site_b", "atk_spawn", "def_spawn", "market", "a_hall", "a_short", "b_link", "b_link2", "b_link3",
		"b_elbow", "b_choke", "a_long", "b_main", "mid_s", "mid_n", "a_lobby", "b_lobby", "atk_yard", "def_w", "def_e"],
	"site_labels": [["A", Vector3(-45.95, 3.2, -24), 90], ["B", Vector3(43.95, 3.2, -22), -90]],
	# --- look: brick and plaster, asphalt streets, overcast dusk
	"dress_order": ["site_a", "site_b", "atk_spawn", "def_spawn", "market", "a_hall", "a_short", "b_link", "b_link2", "b_link3",
		"b_elbow", "b_choke", "a_long", "b_main", "mid_s", "mid_n", "a_lobby", "b_lobby", "atk_yard", "def_w", "def_e"],
	"floor": {
		"site_a": "sandstone_tiles", "site_b": "stone_blocks", "market": "sandstone_tiles", "mid_s": "asphalt_02",
		"mid_n": "sandstone_tiles", "atk_spawn": "concrete_floor_worn_001", "atk_yard": "asphalt_02", "a_lobby": "asphalt_02",
		"b_lobby": "asphalt_02", "a_long": "asphalt_02", "b_main": "asphalt_02", "a_short": "terracotta_tiles",
		"a_hall": "wood_floor", "b_link": "wood_planks", "b_link2": "terracotta_tiles", "b_link3": "terracotta_tiles",
		"b_elbow": "concrete_floor_worn_001", "b_choke": "asphalt_02", "def_spawn": "concrete_floor_worn_001",
		"def_w": "stone_blocks", "def_e": "concrete_floor_painted",
	},
	"wall": {
		"site_a": "red_brick_03", "site_b": "painted_plaster_wall", "market": "stucco_cream", "mid_s": "red_brick_03",
		"mid_n": "concrete_wall_003", "atk_spawn": "concrete_wall_003", "atk_yard": "red_brick_03", "a_lobby": "red_brick_03",
		"b_lobby": "painted_plaster_wall", "a_long": "red_brick_03", "b_main": "painted_plaster_wall", "a_short": "stucco_terracotta",
		"a_hall": "stucco_cream", "b_link": "stucco_lavender", "b_link2": "stucco_lavender", "b_link3": "stucco_lavender",
		"b_elbow": "corrugated_iron", "b_choke": "painted_plaster_wall", "def_spawn": "concrete_wall_003",
		"def_w": "red_brick_03", "def_e": "painted_plaster_wall",
	},
	"wainscot": {
		"market": [1.2, "dark_wood"], "a_hall": [1.2, "dark_wood"], "site_a": [1.0, "stone_blocks"],
		"site_b": [1.0, "concrete_wall_003"], "a_long": [0.8, "stone_blocks"], "b_main": [0.8, "concrete_wall_003"],
		"mid_s": [0.8, "stone_blocks"], "mid_n": [1.0, "stone_blocks"], "atk_yard": [0.8, "stone_blocks"],
		"a_lobby": [0.8, "stone_blocks"], "b_lobby": [0.8, "concrete_wall_003"], "b_link": [1.0, "dark_wood"],
		"b_link2": [1.0, "stone_blocks"], "b_link3": [1.0, "stone_blocks"], "a_short": [1.0, "stone_blocks"],
		"def_w": [1.0, "stone_blocks"], "def_e": [1.0, "concrete_wall_003"], "b_choke": [1.0, "concrete_wall_003"],
		"atk_spawn": [1.0, "stone_blocks"], "def_spawn": [1.0, "stone_blocks"],
	},
	"cover_tex": {"site_a": "stone_blocks", "a_short": "stone_blocks", "a_long": "wood_planks", "def_w": "stone_blocks",
		"site_b": "rusty_metal_sheet", "b_link": "wood_planks", "b_link2": "wood_planks", "b_main": "rusty_metal_sheet",
		"b_elbow": "rusty_metal_sheet", "def_e": "rusty_metal_sheet", "market": "dark_wood", "mid_s": "wood_planks",
		"mid_n": "stone_blocks", "atk_yard": "wood_planks"},
	"haven": ["site_a", "a_long", "site_b", "b_main", "mid_s", "mid_n", "market", "a_short", "atk_yard"],
	"haven_doors": ["a_lobby", "b_lobby", "atk_spawn", "def_spawn", "def_w", "def_e"],
	"plain_floor": ["market", "atk_spawn", "def_spawn"],
	"lanes": ["a_long", "b_main", "mid_s", "mid_n", "a_short"],
	"manholes": [[0, -20], [8, 20], [-42, 8], [38, 14], [-20, 32], [20, 32], [-20, -38], [18, -36]],
	"mosaics": [[-35.0, -25.0], [34.0, -23.0]],
	"motes": [[-34, -24, 10, 8], [33, -22, 9, 8], [0, 4, 10, 8]],
	"bunting": [
		[-46, 20, -38, 20], [-46, 8, -38, 8], [-46, -4, -38, -4], [34, 22, 42, 22], [34, 12, 42, 12],
		[-12, 10, 12, 10], [-12, -2, 12, -2], [4, 18, 12, 18], [4, 24, 12, 24], [-4, -16, 4, -16], [-4, -28, 4, -28],
		[-46, -20, -22, -20], [22, -24, 44, -24], [-24, 31, 24, 31]],
	"floor_ao": "res://assets/textures/ao/monsoon_floor_ao.png",
	"props": "monsoon",
	# --- bots and abilities
	"side_areas": {"A": ["site_a", "a_long", "a_short", "a_hall", "a_lobby"],
		"B": ["site_b", "b_main", "b_elbow", "b_choke", "b_link", "b_link2", "b_link3", "b_lobby"]},
	"lurk": {"A": "a_short_s", "B": "b_link"},
	"recon": ["a_long_mid", "b_main_mid"],
	"lock_centres": {"A": Vector3(-34, 0, -24), "B": Vector3(33, 0, -22), "Mid": Vector3(0, 0, 4)},
	"lock_entrances": {"A": [0, 1, 2], "B": [8, 9, 10], "Mid": [4, 5, 6, 7]},
	"puddles": true,
	"light": {"sky": "res://assets/sky/sky_monsoon.jpg", "skyline": "res://assets/sky/skyline_monsoon.png", "bounce": 2.6, "sun_az": 236.0, "sun_el": 33.0, "sun_color": Color(1.0, 0.74, 0.54), "sun_energy": 1.3,
		"ambient": Color(0.55, 0.62, 0.82), "ambient_energy": 0.72, "baked_sky_floor": 0.56, "fog": Color(0.62, 0.66, 0.76), "fog_density": 0.0042,
		"exposure": 0.95, "saturation": 1.05, "contrast": 1.08, "sky_energy": 0.95, "ground": Color(0.6, 0.62, 0.66),
		"far": ["red_brick_03", "painted_plaster_wall", "concrete_wall_003", "red_brick_03", "stucco_cream"]},

}


static func get_layout(id: String) -> Dictionary:
	match id:
		"monsoon": return MONSOON
	return FOUNDRY


static func map_name(id: String) -> String:
	return str(get_layout(id).get("name", "Foundry"))


## "random" (or anything unknown) -> one real map id.
static func resolve(id: String, rng: RandomNumberGenerator = null) -> String:
	if id in IDS:
		return id
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	return IDS[rng.randi() % IDS.size()]
