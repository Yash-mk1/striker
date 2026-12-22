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
			if f.ends_with(".import") and f != "ao_edge.png.import" and dir != "light":   # baked light: smooth gradients, blocks would show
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
	for id in ["vatic", "tremor", "blaze", "shifa", "major", "scout", "deon", "aria"]:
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

	var small := true
	for f in DirAccess.get_files_at("res://models/characters/agents"):
		if f.contains("_nrm") and f.ends_with(".import"):
			small = small and FileAccess.get_file_as_string("res://models/characters/agents/" + f).contains("process/size_limit=512")
	check(small, "agent normal maps are capped at 512 px")
	var rifle: Node = load("res://models/weapons/gun_raptor.glb").instantiate()
	var rifle_draws := 0
	for mi in rifle.find_children("*", "MeshInstance3D", true, false):
		rifle_draws += (mi as MeshInstance3D).mesh.get_surface_count()
	check(rifle_draws == 1, "Raptor is one draw call (%d)" % rifle_draws)
	rifle.free()

	print("-- quality settings")
	var vp := SubViewport.new()
	add_child(vp)
	for q in 4:
		Settings.quality = q
		Settings.apply_quality(vp, null)
		check(is_equal_approx(vp.mesh_lod_threshold, [4.0, 2.0, 1.0, 0.5][q]), "quality %d: mesh LOD threshold %.1f" % [q, vp.mesh_lod_threshold])
	Settings.quality = 2
	Settings.apply_quality(vp, null)
	check(vp.msaa_3d == Viewport.MSAA_4X, "High: 4x MSAA (cheap on tile-based phone GPUs)")
	Settings.quality = 1
	Settings.apply_quality(vp, null)
	check(vp.msaa_3d == Viewport.MSAA_2X, "Medium: 2x MSAA")

	print("-- graphics loop: first-person guns get the studio finish, third-person guns don't")
	var fp := ModelFactory.weapon_for(GameData.weapon("kestrel"))
	var tp := ModelFactory.weapon_for(GameData.weapon("kestrel"))
	add_child(fp)
	add_child(tp)
	ViewmodelLook.apply(fp, "kestrel")
	var fp_shader := 0
	var tp_shader := 0
	for mi in fp.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			if (mi as MeshInstance3D).get_surface_override_material(i) is ShaderMaterial:
				fp_shader += 1
	for mi in tp.find_children("*", "MeshInstance3D", true, false):
		for i in (mi as MeshInstance3D).mesh.get_surface_count():
			if (mi as MeshInstance3D).get_active_material(i) is ShaderMaterial:
				tp_shader += 1
	check(fp_shader > 0 and tp_shader == 0, "viewmodel: %d studio surfaces; the same gun in third person: %d" % [fp_shader, tp_shader])
	var rh := ModelFactory.weapon_for(GameData.weapon("rhino"))
	add_child(rh)
	ViewmodelLook.apply(rh, "rhino")
	var skinned := false
	for mi in rh.find_children("*", "MeshInstance3D", true, false):
		var sm = (mi as MeshInstance3D).get_surface_override_material(0)
		if sm is ShaderMaterial and float(sm.get_shader_parameter("skin_mix")) > 0.5:
			skinned = true
	check(skinned, "the Rhino's flat grey paint gets the graphite finish")
	Settings.quality = 0
	var low := ModelFactory.weapon_for(GameData.weapon("raptor"))
	add_child(low)
	ViewmodelLook.apply(low, "raptor")
	var low_shader := false
	for mi in low.find_children("*", "MeshInstance3D", true, false):
		low_shader = low_shader or (mi as MeshInstance3D).get_surface_override_material(0) is ShaderMaterial
	check(not low_shader, "Low quality keeps the plain material")
	for n in [fp, tp, rh, low]:
		n.queue_free()
	Settings.quality = 1
	check(Settings.menu_fps() == Settings.fps_cap, "desktop: menus keep the normal frame cap")
	check(ProjectSettings.get_setting("rendering/occlusion_culling/use_occlusion_culling"), "occlusion culling is on")

	print("-- merged meshes get LODs back")
	var sph := SphereMesh.new()
	sph.radial_segments = 64
	sph.rings = 32
	var sam := ArrayMesh.new()
	sam.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sph.get_mesh_arrays())
	var lod_mesh := MeshMerge.with_lods(sam)
	check(lod_mesh != sam and int(lod_mesh.get_meta("lods", 0)) > 0, "a 4k-triangle merged mesh gets %d LOD levels" % int(lod_mesh.get_meta("lods", 0)))
	var tiny := ArrayMesh.new()
	tiny.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	check(MeshMerge.with_lods(tiny) == tiny, "small meshes are left alone")

	print("-- static batching")
	var broot := Node3D.new()
	add_child(broot)
	var mat := StandardMaterial3D.new()
	var tris_in := 0
	for i in 5:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1, 2, 1)
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
		mi.mesh = am
		mi.material_override = mat
		mi.position = Vector3(i * 2.0, 0, 0) if i < 4 else Vector3(100, 0, 0)
		broot.add_child(mi)
		tris_in += (bm.get_mesh_arrays()[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var keep := MeshInstance3D.new()
	keep.mesh = BoxMesh.new()
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	keep.material_override = glass
	broot.add_child(keep)
	var res := StaticBatch.batch(broot)
	var meshes := broot.find_children("*", "MeshInstance3D", true, false)
	var tris_out := 0
	var aabb := AABB()
	for m in meshes:
		if m != keep:
			var a := (m as MeshInstance3D).mesh.surface_get_arrays(0)
			tris_out += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	check(res.before == 5 and res.after == 2, "5 boxes in two chunks -> 2 draw calls (%s)" % [res])
	check(tris_out == tris_in, "same triangles (%d)" % tris_out)
	check(is_instance_valid(keep) and keep.get_parent() == broot, "transparent meshes are left alone")
	var far_ok := false
	for m in meshes:
		if m != keep and ((m as MeshInstance3D).transform * (m as MeshInstance3D).get_aabb()).position.x > 90.0:
			far_ok = true
	check(far_ok, "a far box stays in its own chunk")
	broot.queue_free()

	print("-- in a match")
	get_tree().root.get_node("Settings").force_touch_ui = true
	check(not Settings.occlusion_culling and not Settings.map_batching, "occlusion culling and map batching are off unless switched on")
	Settings.map_batching = true
	Settings.occlusion_culling = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 40:
		await get_tree().process_frame
	var m: MatchManager = scene.manager
	m.time_left = 9999.0
	check(get_viewport().use_occlusion_culling, "the occlusion switch reaches the viewport")
	var ds: Dictionary = m.map.dressing_stats
	check(int(ds.get("draws_after_batch", 999)) < int(ds.get("draws_before_batch", 0)), "map batching: %s -> %s draw calls" % [ds.get("draws_before_batch"), ds.get("draws_after_batch")])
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

	Settings.map_batching = false
	Settings.occlusion_culling = false
	print("-- the touch overlay only repaints when something on it changed")
	var tc := TouchControls.new()
	add_child(tc)
	for k in 20:
		await get_tree().process_frame
	tc._maybe_redraw(0.04)
	await get_tree().process_frame
	await get_tree().process_frame
	tc._refresh_acc = -100.0          # keep the half-second safety repaint out of the count
	tc._maybe_redraw(0.04)
	await get_tree().process_frame
	var idle := tc.draws
	for k in 10:
		tc._maybe_redraw(0.04)
		await get_tree().process_frame
	check(tc.draws == idle, "idle: no repaint in 10 checks")
	tc._joy_touch = 5
	tc._joy_origin = Vector2(200, 500)
	for k in 10:
		var d := InputEventScreenDrag.new()
		d.index = 5
		d.position = Vector2(200 + k * 5, 500)
		tc._on_drag(d)
		await get_tree().process_frame
	check(tc.draws == idle and PlayerInput.move.length() > 0.1, "moving the stick does not repaint the buttons")
	PlayerInput.ads_active = not PlayerInput.ads_active
	tc._maybe_redraw(0.04)
	await get_tree().process_frame
	await get_tree().process_frame
	check(tc.draws == idle + 1, "a changed button repaints once")
	PlayerInput.reset()
	tc.queue_free()
	print("-- first uses are paid behind the loading screen")
	var ls := LoadingScreen.new()
	LoadingScreen.warmed = false
	ls._status = Label.new()
	ls._root = Control.new()
	await ls._warm_first_uses(get_tree())
	var t0 := Time.get_ticks_usec()
	for kind in Vfx.KINDS:
		Vfx.tex(kind)
	for id in GameData.weapons:
		ModelFactory.weapon_for(GameData.weapon(id)).free()
	check(LoadingScreen.warmed and Time.get_ticks_usec() - t0 < 40000, "every gun and ability texture is ready (%.1f ms for all)" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var same := true
	var paint := true
	for id in GameData.weapons:
		var def: Dictionary = GameData.weapon(id)
		var g1 := ModelFactory.weapon_for(def)
		var g2 := ModelFactory.weapon_for(def)
		var m1 := g1.find_children("*", "MeshInstance3D", true, false)
		var m2 := g2.find_children("*", "MeshInstance3D", true, false)
		same = same and not m1.is_empty() and m1.size() == m2.size() and (m1[0] as MeshInstance3D).mesh == (m2[0] as MeshInstance3D).mesh
		var gmat := (m2[0] as MeshInstance3D).mesh.surface_get_material(0) as StandardMaterial3D
		if gmat and gmat.has_meta("tamed") and gmat.albedo_texture:
			paint = paint and is_equal_approx(gmat.albedo_color.r, ModelFactory.GUN_ALBEDO)
		g1.free()
		g2.free()
	check(same, "copies of a gun share one mesh")
	check(paint, "building a gun again does not darken its paint")
	ls._status.free()
	ls._root.free()
	ls.free()

	print("==== %d passed, %d failed ====" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
