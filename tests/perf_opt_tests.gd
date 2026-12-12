extends Node
## Mobile performance pass: GPU-compressed textures, occlusion culling, LOD threshold per quality,
## particle shadows, staggered bot thinking, menu frame cap, light agent models.
var _passed := 0
var _failed := 0

func check(c: bool, what: String) -> void:
	if c:
		_passed += 1
		print("  PASS  %s" % what)
	else:
		_failed += 1
		print("  FAIL  %s" % what)

func _ready() -> void:
	print("-- textures: everything a 3D model or the map samples is VRAM-compressed (ASTC/ETC2 on phones)")
	var bad: Array = []
	var seen := 0
	for dir in ["res://models/characters/agents", "res://models/weapons"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import") and (f.ends_with(".png.import") or f.ends_with(".jpg.import")):
				seen += 1
				if not FileAccess.get_file_as_string(dir + "/" + f).contains("compress/mode=2"):
					bad.append(f)
	for dir in DirAccess.get_directories_at("res://assets/textures"):
		for f in DirAccess.get_files_at("res://assets/textures/" + dir):
			if f.ends_with(".import") and f != "ao_edge.png.import":
				seen += 1
				if not FileAccess.get_file_as_string("res://assets/textures/%s/%s" % [dir, f]).contains("compress/mode=2"):
					bad.append(f)
	check(seen > 80, "found the model and map textures (%d)" % seen)
	check(bad.is_empty(), "all of them GPU-compressed %s" % [bad])
	var nrm_ok := true
	for f in DirAccess.get_files_at("res://models/weapons"):
		if f.contains("_nrm") and f.ends_with(".import"):
			nrm_ok = nrm_ok and FileAccess.get_file_as_string("res://models/weapons/" + f).contains("compress/normal_map=1")
	check(nrm_ok, "normal maps are compressed as normal maps")

	print("-- agent models stay on the mobile budget")
	for id in ["vatic", "tremor", "blaze", "shifa"]:
		var inst: Node = load("res://models/characters/agents/agent_%s.glb" % id).instantiate()
		var tris := 0
		var draws := 0
		for mi in inst.find_children("*", "MeshInstance3D", true, false):
			var mesh: Mesh = (mi as MeshInstance3D).mesh
			for s in mesh.get_surface_count():
				draws += 1
				var a := mesh.surface_get_arrays(s)
				tris += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check(tris <= 11000, "%s: %d triangles" % [id, tris])
		check(draws <= 2, "%s: %d draw calls" % [id, draws])
		inst.free()

	print("-- quality settings")
	var vp := SubViewport.new()
	add_child(vp)
	for q in 3:
		Settings.quality = q
		Settings.apply_quality(vp, null)
		check(is_equal_approx(vp.mesh_lod_threshold, [4.0, 2.0, 1.0][q]), "quality %d: mesh LOD threshold %.0f" % [q, vp.mesh_lod_threshold])
	Settings.quality = 1
	check(Settings.menu_fps() == Settings.fps_cap, "desktop: menus keep the normal frame cap")
	check(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling"), "occlusion culling is on")

	print("-- in a match")
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	var m: MatchManager = scene.manager
	m.time_left = 9999.0
	var occ := m.map.find_children("*", "OccluderInstance3D", true, false)
	check(occ.size() > 20, "the map has wall occluders (%d)" % occ.size())
	var inside := true
	for o in occ:
		var b := (o as OccluderInstance3D).occluder as BoxOccluder3D
		inside = inside and b != null and b.size.y < FoundryMap.WALL_HEIGHT
	check(inside, "occluders sit just inside the walls")
	var parts := get_tree().root.find_children("*", "GPUParticles3D", true, false) + get_tree().root.find_children("*", "CPUParticles3D", true, false)
	var shadowed := parts.filter(func(p): return p.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	check(parts.size() > 0 and shadowed.is_empty(), "no particle effect casts a shadow (%d effects)" % parts.size())
	var phases := {}
	var pins_ok := true
	for s in m.stats:
		if s.is_bot:
			var b: BotCombatant = m.bodies[s.id]
			phases[snappedf(b._scan_t, 0.001)] = true
			pins_ok = pins_ok and b._reveal.ignore_occlusion_culling and b._ally_pin.ignore_occlusion_culling
	check(phases.size() >= 3, "bots look for enemies on different frames (%d phases)" % phases.size())
	check(pins_ok, "reveal arrows and ally pins still show through walls")

	print("==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
