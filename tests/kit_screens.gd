extends Node
## Screenshots of the IRONX kits (xvfb).
const OUT := "user://shots_kits/"
var m: MatchManager
var ms

func _shot(n: String) -> void:
	for i in 6:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	Settings.quality = 1
	get_tree().change_scene_to_file("res://scenes/main.tscn")
	await get_tree().create_timer(1.5).timeout
	await _shot("01_menu_ironx")
	var sel: AgentSelect = get_tree().current_scene.open_agent_select()
	await get_tree().create_timer(2.0).timeout
	sel.select("aria")
	sel._show_ability("X")
	await get_tree().create_timer(0.5).timeout
	await _shot("02_select_aria_gust")
	sel.select("deon")
	sel._show_ability("X")
	await get_tree().create_timer(0.5).timeout
	await _shot("03_select_deon_hunter")
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "scout",
		"overrides": {"buy_time": 300.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(2.5).timeout
	ms = get_tree().current_scene
	m = ms.manager
	m.human_stats.credits = 9000
	ms.buy_menu.open()
	await _shot("04_buy_menu_names")
	ms.buy_menu.visible = false
	m.map.set_barriers(false)
	m.phase = MatchManager.Phase.COMBAT
	m.time_left = 90.0
	var foes: Array = []
	for s in m.stats:
		var b = m.bodies[s.id]
		if b is BotCombatant:
			b.controller = "test"
			if s.team != m.human_stats.team:
				foes.append(b)
	var p: Player = m.human
	_place(p, Vector3(0, 0.05, 24), Vector3(0, 1.0, 10))
	_place_bot(foes[0], Vector3(-1.5, 0.05, 15))
	_place_bot(foes[1], Vector3(2.0, 0.05, 16))
	_place_bot(foes[2], Vector3(0.5, 0.05, 13))
	await get_tree().create_timer(0.5).timeout
	# Gust: bots really run their AI so the float physics applies; you can't be hurt for the shots.
	p.health.invulnerable = true
	for f in foes.slice(0, 3):
		f.controller = "ai"
		f.set_order({"type": "hold", "pos": f.global_position})
	m.world.spawn({"kind": "gust", "pos": Vector3(0.0, 0.05, 18.0), "dir": Vector3(0, 0, -1), "length": 22.0, "width": 5.0, "float": 4.0, "team": m.human_stats.team, "caster": m.human_stats.id})
	await get_tree().create_timer(1.1).timeout
	await _shot("05_enraged_gust")
	await get_tree().create_timer(4.0).timeout
	for f in foes.slice(0, 3):
		f.controller = "test"
		f.status.clear()
	m.world.spawn({"kind": "blight", "pos": Vector3(0, 0, 14), "radius": 12.0, "duration": 8.0, "slow": 0.35, "fire_slow": 0.3, "dps": 2.0, "team": m.human_stats.team, "caster": m.human_stats.id, "label": "Blight Field"})
	await get_tree().create_timer(0.9).timeout
	await _shot("06_blight_field")
	m.world.clear_all()
	m.world.spawn({"kind": "seeker", "pos": p.eye_position() + Vector3(0.4, -0.3, -2.0), "dir": Vector3(0, -0.02, -1), "speed": 15.0, "hp": 40, "damage": 30,
		"reveal": 2.0, "lock": 35.0, "turn": 140.0, "duration": 5.0, "team": m.human_stats.team, "caster": m.human_stats.id, "label": "Seeker"})
	await get_tree().create_timer(0.15).timeout
	await _shot("07_seeker")
	await get_tree().create_timer(1.5).timeout
	m.world.clear_all()
	m.world.spawn({"kind": "holyfire", "duration": 15.0, "team": foes[1].team, "caster": foes[1].stats.id})
	await get_tree().create_timer(0.8).timeout
	await _shot("08_holyfire_aura")
	m.world.clear_all()
	m.world.spawn({"kind": "cataclysm", "pos": Vector3(0, 0, 14), "radius": 10.0, "delay": 2.0, "concuss": 4.0, "team": m.human_stats.team, "caster": m.human_stats.id})
	await get_tree().create_timer(0.7).timeout
	await _shot("09_cataclysm_warning")
	await get_tree().create_timer(1.45).timeout
	await _shot("10_cataclysm_hit")
	await get_tree().create_timer(1.0).timeout
	m.world.clear_all()
	for f in foes.slice(0, 3):
		f.global_position += Vector3(30, 0, 0)
	m.world.spawn({"kind": "zombie", "pos": Vector3(0.0, 0.05, 15.0), "team": foes[0].team, "caster": foes[0].stats.id, "agent": "major", "hp": 80, "damage": 10, "duration": 9999.0})
	await get_tree().create_timer(1.8).timeout
	await _shot("11_zombie")
	m.world.clear_all()
	_place(p, Vector3(0, 0.05, 22), Vector3(0, 1.5, 6))
	p.kit = AbilityKit.new(GameData.agent("scout"))
	p.kit.ult_points = 99
	m.world.activate(p, "X", {"targets": [Vector3(0, 0, 0)]})
	await get_tree().create_timer(0.8).timeout
	await _shot("12_total_lock_mid")
	m.world.clear_all()
	m.world.spawn({"kind": "stun", "pos": Vector3(0, 0.1, 15), "radius": 6.0, "stun": 2.0, "team": foes[0].team, "caster": foes[0].stats.id})
	await get_tree().create_timer(0.08).timeout
	await _shot("13_stun_grenade")
	get_tree().quit()

func _place(p: Player, pos: Vector3, look: Vector3) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.look_at(Vector3(look.x, pos.y, look.z), Vector3.UP)
	var to := look - p.eye_position()
	var pitch := rad_to_deg(atan2(to.y, Vector2(to.x, to.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)

func _place_bot(b: BotCombatant, pos: Vector3) -> void:
	b.global_position = pos
	b.velocity = Vector3.ZERO
	b.look_at(pos + Vector3(0, 0, -1), Vector3.UP)
