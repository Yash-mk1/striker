extends Node
## Batch 2 screenshots (needs xvfb): Phoenix, Omen, Breach, Chamber abilities and screen effects.
const OUT := "user://shots_batch2/"


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true

	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("00_menu_8_agents")

	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.2).timeout
	var r = get_tree().current_scene
	var p: Player = r.player
	var w: AbilityWorld = r.world
	r.set_duel_bot(false)
	r.set_bots_strafe(false)
	await _f(30)
	p.rotation = Vector3.ZERO
	var ahead := p.global_position + Vector3(0, 0, -8)

	# Phoenix: Blaze across the lane + Hot Hands
	r.set_agent("phoenix")
	w.spawn({"kind": "firewall", "pos": ahead + Vector3(-5, 0, 0), "yaw": PI * 0.5, "length": 10.0, "height": 3.0,
		"duration": 60.0, "dps": 0.0, "heal": 0.0, "team": -1, "caster": -1})
	w.spawn({"kind": "area", "style": "fire", "pos": ahead + Vector3(3, 0, 4), "radius": 3.0, "duration": 60.0, "dps": 0.0, "team": -1, "caster": -1})
	await _f(25)
	await _shot("01_phoenix_blaze_hot_hands")
	w.clear_all()

	# Flash white-out (half faded so the scene shows through)
	p.status.apply("blind", 30.3, 1.0)
	p.status.effects.blind.t = 0.45
	await _f(1)
	await _shot("02_flashed")
	p.status.clear()
	await _f(30)

	# Omen: teleport destination marker, then nearsight from Paranoia
	r.set_agent("omen")
	w.activate(p, "C", {"origin": p.eye_position(), "dir": Vector3(0.15, -0.12, -1).normalized()})
	await _f(2)
	await _shot("03_omen_shrouded_step_marker")
	await _f(80)
	p.status.apply("nearsight", 30.0, 1.0)
	await _f(3)
	await _shot("04_nearsighted")
	p.status.clear()
	w.clear_all()
	p.global_position = ahead + Vector3(0, 0, 8)
	p.rotation = Vector3.ZERO
	await _f(10)

	# Breach: Fault Line strip along the lane
	r.set_agent("breach")
	w.activate(p, "E", {"origin": p.eye_position(), "dir": Vector3(0, -0.1, -1).normalized()})
	await _f(2)
	await _shot("05_breach_fault_line")
	await _f(60)
	p.status.apply("concuss", 30.0, 1.0)
	await _f(10)
	await _shot("06_dazed")
	p.status.clear()
	w.clear_all()
	await _f(10)

	# Chamber: trap + anchor on the floor, then Headhunter and Tour De Force in hand
	r.set_agent("chamber")
	p.head.rotation_degrees.x = -28.0
	p.set("_pitch", -28.0)
	w.activate(p, "C", {"origin": p.eye_position(), "dir": Vector3(0, 0, -1)})
	p.global_position += Vector3(1.2, 0, 0)
	await _f(3)
	w.activate(p, "E", {})
	p.global_position += Vector3(-1.2, 0, 1.6)
	await _f(20)
	await _shot("07_chamber_trap_anchor")
	p.head.rotation_degrees.x = 0.0
	p.set("_pitch", 0.0)
	w.activate(p, "Q", {})
	await _f(50)
	await _shot("08_headhunter")
	w.activate(p, "Q", {})
	await _f(10)
	w.activate(p, "X", {})
	await _f(90)
	PlayerInput.ads_active = true
	await _f(30)
	await _shot("09_tour_de_force_scope")
	PlayerInput.ads_active = false
	await _f(10)

	# Third-person lineup of the batch 2 agents
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "phoenix"}
	MatchManager.agent_pool = ["omen", "breach", "chamber", "phoenix"]
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	MatchManager.agent_pool = []
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	await _f(10)
	var mates := m.team_bodies(0).filter(func(b): return b is BotCombatant)
	var base: Vector3 = mates[0].global_position
	for i in mates.size():
		mates[i].set_physics_process(false)
		mates[i].global_position = base + Vector3(i * 1.1 - 1.6, 0, 0)
		mates[i].rotation = Vector3.ZERO
	var cam := Camera3D.new()
	ms.add_child(cam)
	cam.global_position = base + Vector3(0, 1.7, 4.2)
	cam.look_at(base + Vector3(0, 1.0, 0), Vector3.UP)
	cam.current = true
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	ms.set_process(false)
	await _f(10)
	await _shot("10_batch2_agents")
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
