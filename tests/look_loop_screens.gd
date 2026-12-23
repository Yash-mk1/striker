extends Node
## Graphics loop harness: the same views every time so each pass can be compared with the last.
## Run with the Mobile renderer (what phones use):  VK lavapipe + xvfb, see README "Graphics loop".
## Env: LOOK_OUT (folder name under user://), LOOK_ONLY (comma list of view names to shoot).
const MAP_VIEWS := {
	"foundry": [
		["f_a_site", Vector3(-20, 1.7, -18), Vector3(-35, 1.6, -17)],
		["f_library", Vector3(0, 1.7, 9.5), Vector3(0, 2.6, 0)],
		["f_tiger", Vector3(2.6, 1.9, 6.2), Vector3(0, 2.6, 0)],
		["f_tiger_face", Vector3(-1.2, 2.9, 4.0), Vector3(0, 3.35, 0.4)],
		["f_mid_hall", Vector3(0, 1.7, 33), Vector3(0, 1.5, 10)],
		["f_def_spawn", Vector3(0, 1.7, -32), Vector3(0, 2.0, -48)],
		["f_amain_wall", Vector3(-29.0, 1.7, 26.0), Vector3(-35.0, 1.5, 18.0)],
		["f_bmain_wall", Vector3(29.0, 1.7, 26.0), Vector3(35.0, 1.5, 18.0)],
		["f_cover_stone", Vector3(-25.2, 1.7, -14.6), Vector3(-29.5, 0.7, -18.4)],
		["f_cover_crate", Vector3(34.6, 1.7, -6.8), Vector3(38, 0.9, -10)],
		["f_window", Vector3(-31.0, 1.9, 14.0), Vector3(-35.2, 2.6, 11.0)],
		["f_kit_door", Vector3(1.2, 1.7, 26.5), Vector3(4.2, 1.6, 23.5)],
		["f_kit_balcony", Vector3(-32.2, 1.7, 13.4), Vector3(-34.2, 3.3, 15.6)],
		["f_kit_stall", Vector3(-1.0, 1.7, 22.5), Vector3(-3.4, 1.1, 18.6)],
		["f_kit_arch", Vector3(-30, 1.7, 8.0), Vector3(-30, 3.2, 1.5)],
		["f_overview", Vector3(0, 55, 48), Vector3(0, 0, -6)],
	],
	"monsoon": [
		["m_a_site", Vector3(-24, 1.7, -16), Vector3(-40, 1.4, -28)],
		["m_mid", Vector3(0, 1.7, 12), Vector3(0, 1.4, -4)],
		["m_b_site", Vector3(24, 1.7, -14), Vector3(38, 1.4, -26)],
		["m_lane_wall", Vector3(-42, 1.7, 26), Vector3(-42, 1.4, -10)],
		["m_cover_stall", Vector3(-4.2, 1.7, 1.0), Vector3(-7, 0.7, -2)],
		["m_cover_shrine", Vector3(-0.5, 1.7, 9.0), Vector3(5, 1.7, 4)],
		["m_cover_box", Vector3(29.6, 1.7, -18.6), Vector3(33, 0.6, -22)],
		["m_overview", Vector3(0, 55, 48), Vector3(0, 0, -6)],
	],
}
const GUNS := ["kestrel", "raptor", "rhino", "sidekick"]

var _only: PackedStringArray = []
var _out := "user://look/"


func _ready() -> void:
	if OS.get_environment("LOOK_OUT") != "":
		_out = "user://%s/" % OS.get_environment("LOOK_OUT")
	if OS.get_environment("LOOK_ONLY") != "":
		_only = OS.get_environment("LOOK_ONLY").split(",")
	DirAccess.make_dir_recursive_absolute(_out)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = false
	Settings.auto_quality = false     # the governor would lower quality on a slow software renderer
	Settings.quality = int(OS.get_environment("LOOK_QUALITY")) if OS.get_environment("LOOK_QUALITY") != "" else 2
	# One map per run (LOOK_MAP=foundry|monsoon; default foundry): a second match scene in the same
	# process stalls on the software Vulkan renderer.
	if OS.get_environment("LOOK_SKIN") != "":      # before the match: viewmodels are built at spawn
		for g in GUNS:
			Crates.path = "user://crates_look.json"
			Crates.grant(g, OS.get_environment("LOOK_SKIN"))
			Settings.gun_skins[g] = OS.get_environment("LOOK_SKIN")
	var map_id := OS.get_environment("LOOK_MAP") if OS.get_environment("LOOK_MAP") != "" else "foundry"
	if map_id == "range":
		await _range()
	else:
		await _map(map_id)
	get_tree().quit()


## Training range: the player's own view and two overviews.
func _range() -> void:
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(3.0).timeout
	var rm = get_tree().current_scene
	await _shot("r_player_view")
	rm.hud.visible = false
	rm.touch.visible = false
	var cam := Camera3D.new()
	cam.fov = 75
	rm.add_child(cam)
	cam.current = true
	var p: Vector3 = rm.player.global_position
	var near: TrainingBot = null
	for n in get_tree().get_nodes_in_group("assist_targets"):
		if n is TrainingBot and (near == null or n.global_position.distance_to(rm.player.global_position) < near.global_position.distance_to(rm.player.global_position)):
			near = n
	near.active = false
	var bp := near.global_position
	for v in [["r_bot", bp + near.global_basis * Vector3(0.9, 1.45, 2.3), bp + Vector3(0, 0.95, 0)],
			["r_overview", p + Vector3(0, 9, 14), p + Vector3(0, 0, -12)], ["r_lanes", p + Vector3(-6, 2.2, 4), p + Vector3(4, 1.2, -20)]]:
		cam.global_position = v[1]
		cam.look_at(v[2], Vector3.UP)
		await _shot(v[0])


func _want(n: String) -> bool:
	if _only.is_empty():
		return true
	for o in _only:
		if n.begins_with(o):
			return true
	return false


func _map(map_id: String) -> void:
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "vatic",
		"map": map_id, "overrides": {"buy_time": 300.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	var ms = get_tree().current_scene
	var m: MatchManager = ms.manager
	ms.buy_menu.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	m.map.set_barriers(false)
	if OS.get_environment("LOOK_DEBUG_DECAL") != "":
		var dm := FoundryKitbash._decal_mat()
		for mi in m.map.find_children("*kbdec*", "MeshInstance3D", true, false):
			var mesh: ArrayMesh = (mi as MeshInstance3D).mesh
			print("KBDEC ", mi.name, " fmt=", mesh.surface_get_format(0), " mat=", (mi as MeshInstance3D).material_override)
			var arr := mesh.surface_get_arrays(0)
			print("  normal0=", (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array)[0], " uv0=", (arr[Mesh.ARRAY_TEX_UV] as PackedVector2Array)[0],
				" col=", arr[Mesh.ARRAY_COLOR] != null and (arr[Mesh.ARRAY_COLOR] as PackedColorArray).size() > 0)
	var keep_hud: bool = ms.hud.visible
	ms.hud.visible = false
	for b in m.bodies.values():
		if b != m.human:
			(b as Node).set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 75
	ms.add_child(cam)
	cam.current = true
	# LOOK_ENV_SWEEP="name:tm=agx,exp=1.0,fog=0.5,sky=0.4,sat=1.1,con=1.1,sun=1.1,amb=1.0|..." shoots
	# the map views once per lighting variant.
	var env: Environment = get_viewport().find_world_3d().environment
	var sun: DirectionalLight3D = m.map.sun
	var base := {"tm": env.tonemap_mode, "exp": env.tonemap_exposure, "fog": env.fog_density,
		"sky": env.ambient_light_sky_contribution, "src": env.ambient_light_source, "sat": env.adjustment_saturation,
		"con": env.adjustment_contrast, "sun": sun.light_energy, "amb": env.ambient_light_energy}
	var variants := [""]
	if OS.get_environment("LOOK_ENV_SWEEP") != "":
		variants = Array(OS.get_environment("LOOK_ENV_SWEEP").split("|"))
	# LOOK_MAP_SWEEP="off:use_volume=0|soft:sky_floor=0.5" shoots each view once per baked-light setting.
	if OS.get_environment("LOOK_MAP_SWEEP") != "":
		for mv in OS.get_environment("LOOK_MAP_SWEEP").split("|"):
			var parts := mv.split(":")
			var saved := {}
			for kv in parts[1].split(","):
				var k := kv.split("=")
				for mat in MapLook._cache.values():
					if mat is ShaderMaterial:
						saved[[mat, k[0]]] = mat.get_shader_parameter(k[0])
						mat.set_shader_parameter(k[0], float(k[1]))
			for v in MAP_VIEWS[map_id]:
				if _want(v[0]):
					cam.global_position = v[1]
					cam.look_at(v[2], Vector3.UP)
					await _shot(v[0] + "_" + parts[0])
			for key in saved:
				key[0].set_shader_parameter(key[1], saved[key])
	for variant in variants:
		var suffix := ""
		if variant != "":
			suffix = "_" + variant.split(":")[0]
			_apply_env(env, sun, base, variant.split(":")[1])
		for v in MAP_VIEWS[map_id]:
			if not _want(v[0]):
				continue
			cam.global_position = v[1]
			cam.look_at(v[2], Vector3.UP)
			await _shot(v[0] + suffix)
	if variants.size() > 1:
		_apply_env(env, sun, base, "")
	if map_id == "foundry":
		# Agents line-up in daylight on A site.
		if _want("agents"):
			var i := 0
			for b in m.bodies.values():
				if b == m.human or i >= 5:
					continue
				(b as Node3D).global_position = Vector3(-31 + i * 1.4, 0.05, -2)
				(b as Node3D).rotation.y = 0.0     # models face +Z: towards the camera
				i += 1
			cam.global_position = Vector3(-28.2, 1.5, 2.2)
			cam.look_at(Vector3(-28.2, 1.1, -2), Vector3.UP)
			await _shot("agents")
			# Close-ups: head and torso of each agent, 1.4 m away, slightly to the side.
			for k in i:
				var x := -31.0 + k * 1.4
				cam.global_position = Vector3(x + 0.45, 1.55, -0.6)
				cam.look_at(Vector3(x, 1.3, -2), Vector3.UP)
				await _shot("agents_close_%d" % k)
		# First-person guns, standing in A main facing the sun-lit wall.
		cam.current = false
		m.human.camera.current = true
		ms.hud.visible = keep_hud
		m.human.global_position = Vector3(-31, 0.05, 6)
		m.human.rotation.y = deg_to_rad(10)
		for g in GUNS:
			if not _want("gun_" + g):
				continue
			var st := m.human_stats
			if GameData.weapon(g).get("slot", "") == "sidearm":
				m.human.weapons.set_loadout("", g)
				m.human.weapons.equip(1, true)
			else:
				m.human.weapons.set_loadout(g, "sidekick")
				m.human.weapons.equip(0, true)
			await get_tree().create_timer(0.9).timeout
			await _shot("gun_" + g)
			# LOOK_VM_SWEEP="a:studio_strength=1.2,world_light=0.5|b:..." shoots the same gun with each set of
			# viewmodel shader values (one run compares several looks).
			if OS.get_environment("LOOK_VM_SWEEP") != "":
				for variant in OS.get_environment("LOOK_VM_SWEEP").split("|"):
					var parts := variant.split(":")
					var saved := {}
					for kv in parts[1].split(","):
						var k := kv.split("=")
						for mat in ViewmodelLook._cache.values():
							if mat is ShaderMaterial:
								saved[[mat, k[0]]] = mat.get_shader_parameter(k[0])
								var val: Variant = float(k[1])
								if k[1].contains(";"):
									var c := k[1].split(";")
									val = Color(float(c[0]), float(c[1]), float(c[2]))
								mat.set_shader_parameter(k[0], val)
					await _shot("gun_%s_%s" % [g, parts[0]])
					for key in saved:
						key[0].set_shader_parameter(key[1], saved[key])


func _apply_env(env: Environment, sun: DirectionalLight3D, base: Dictionary, spec: String) -> void:
	env.tonemap_mode = base.tm
	env.tonemap_exposure = base.exp
	env.fog_density = base.fog
	env.ambient_light_source = base.src
	env.ambient_light_sky_contribution = base.sky
	env.adjustment_saturation = base.sat
	env.adjustment_contrast = base.con
	sun.light_energy = base.sun
	env.ambient_light_energy = base.amb
	if spec == "":
		return
	for kv in spec.split(","):
		var k := kv.split("=")
		match k[0]:
			"tm": env.tonemap_mode = {"filmic": Environment.TONE_MAPPER_FILMIC, "aces": Environment.TONE_MAPPER_ACES,
				"agx": Environment.TONE_MAPPER_AGX, "linear": Environment.TONE_MAPPER_LINEAR}[k[1]]
			"exp": env.tonemap_exposure = float(k[1])
			"fog": env.fog_density = base.fog * float(k[1])
			"sky":
				env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
				env.ambient_light_sky_contribution = float(k[1])
			"sat": env.adjustment_saturation = float(k[1])
			"con": env.adjustment_contrast = float(k[1])
			"sun": sun.light_energy = base.sun * float(k[1])
			"amb": env.ambient_light_energy = base.amb * float(k[1])


func _shot(n: String) -> void:
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out + n + ".png")
	print("VIEW %s draws=%d tris=%d objs=%d" % [n,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)])
