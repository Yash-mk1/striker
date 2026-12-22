extends SceneTree
## Step 1 of the light-volume bake (graphics loop: baked lighting). Writes the map's solid layout as JSON:
## a walkable grid every 0.5 m, which cells are roofed, every cover / ledge box.
## Run: godot --headless --script tools/art/export_light_grid.gd -- /tmp/foundry_grid.json foundry
## Then: tools/art/bake_bounce.py uses it (with export_map_tris.tscn) to make assets/textures/light/<map>_light.png.
const STEP := 0.5

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/foundry_grid.json"
	var id: String = args[1] if args.size() > 1 else "foundry"
	var L := MapLayouts.get_layout(id)
	FoundryMap.BOUNDS = L.bounds
	FoundryMap.AREAS = L.areas
	FoundryMap.COVER = L.cover
	FoundryMap.PERCHES = L.perches
	FoundryMap.ROOFED = L.roofed
	FoundryMap.LAYOUT = L
	var b: Rect2 = L.bounds
	var nx := int(b.size.x / STEP)
	var nz := int(b.size.y / STEP)
	var walk := PackedByteArray()
	var roof := PackedByteArray()
	walk.resize(nx * nz)
	roof.resize(nx * nz)
	for j in nz:
		var z := b.position.y + (j + 0.5) * STEP
		for i in nx:
			var x := b.position.x + (i + 0.5) * STEP
			var w := FoundryMap.is_walkable_point(x, z)
			walk[j * nx + i] = 1 if w else 0
			var r := 0
			if w:
				for k in L.roofed:
					if not L.areas.has(k):
						continue
					var a: Array = L.areas[k]
					if x >= float(a[0]) and x <= float(a[1]) and z >= float(a[2]) and z <= float(a[3]):
						r = 1
						break
			roof[j * nx + i] = r
	var boxes := []
	for c in L.cover:
		boxes.append([float(c[0]), float(c[1]), float(c[2]), float(c[3]), float(c[4])])
	for p in L.perches:
		boxes.append([float(p[0]), float(p[1]), 2.6, 2.8, 2.6])
	var data := {"id": id, "x0": b.position.x, "z0": b.position.y, "step": STEP, "nx": nx, "nz": nz,
		"wall_h": FoundryMap.WALL_HEIGHT, "walk": Array(walk), "roof": Array(roof), "boxes": boxes}
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()
	print("grid written ", out, " ", nx, "x", nz)
	quit()
