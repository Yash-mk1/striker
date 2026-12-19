extends SceneTree
## Step 1 of the floor ambient-occlusion bake: writes a top-down mask of Foundry (white = open floor,
## black = wall or cover). tools/art/bake_floor_ao.py turns it into assets/textures/ao/foundry_floor_ao.png.
## Run: godot --headless --script tools/art/bake_floor_mask.gd -- /tmp/foundry_mask.png [map id]
## (map id = foundry or monsoon; then bake_floor_ao.py /tmp/monsoon_mask.png assets/textures/ao/monsoon_floor_ao.png)
const RES := 1024

func _init() -> void:
	var out := "/tmp/foundry_mask.png"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out = args[0]
	if args.size() > 1:   # (only the tables this needs: FoundryMap.use() also touches the dressing, which needs autoloads)
		var L := MapLayouts.get_layout(args[1])
		FoundryMap.BOUNDS = L.bounds
		FoundryMap.AREAS = L.areas
		FoundryMap.COVER = L.cover
		FoundryMap.PERCHES = L.perches
	var b := FoundryMap.BOUNDS
	var img := Image.create(RES, RES, false, Image.FORMAT_L8)
	for py in RES:
		var z := b.position.y + (py + 0.5) * b.size.y / RES
		for px in RES:
			var x := b.position.x + (px + 0.5) * b.size.x / RES
			var open := FoundryMap.is_walkable_point(x, z)
			if open:
				for c in FoundryMap.COVER + FoundryMap.PERCHES.map(func(p): return [p[0], p[1], 2.6, 2.8, 2.6]):
					if absf(x - float(c[0])) <= float(c[2]) * 0.5 and absf(z - float(c[1])) <= float(c[4]) * 0.5:
						open = false
						break
			img.set_pixel(px, py, Color.WHITE if open else Color.BLACK)
	img.save_png(out)
	print("mask written ", out)
	quit()
