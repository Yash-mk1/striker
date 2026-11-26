extends Node
## Agent screenshots (needs xvfb).
const OUT := "user://shots_agents/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	get_tree().change_scene_to_file("res://scenes/range.tscn")
	await get_tree().create_timer(1.2).timeout
	var r = get_tree().current_scene
	var p: Player = r.player
	r.set_duel_bot(false)
	r.set_bots_strafe(false)
	await _f(30)
	await _shot("01_fp_arms_rifle")
	PlayerInput.ads_active = true
	await _f(25)
	await _shot("02_fp_arms_ads")
	PlayerInput.ads_active = false
	p.weapons.equip(1, true)
	await _f(20)
	await _shot("03_fp_arms_pistol")
	p.weapons.equip(0, true)
	PlayerInput.reload_requested = true
	await _f(55)
	await _shot("04_fp_arms_reload")
	await _f(120)
	# Abilities in front of the player
	r.set_agent("brimstone")
	var w: AbilityWorld = r.world
	var ahead := p.global_position + Vector3(0, 0, -9)
	w.activate(p, "E", {"targets": [ahead + Vector3(-4, 0, -2), ahead + Vector3(4, 0, -4)]})
	w.spawn({"kind": "area", "style": "fire", "pos": ahead + Vector3(0, 0, 3), "radius": 3.0, "duration": 8.0, "dps": 0.0, "team": -1, "caster": -1})
	r.set_agent("sage")
	await _f(5)
	p.rotation = Vector3.ZERO
	w.activate(p, "C", {"origin": p.eye_position(), "dir": Vector3(0.35, 0, -1).normalized()})
	await _f(60)
	await _shot("05_abilities_smoke_fire_wall")
	r.set_agent("sova")
	w.activate(p, "X", {})
	await _f(4)
	await _shot("06_hunters_fury")
	# Third-person agents in a match
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett"}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	ms.buy_menu.visible = false
	var m: MatchManager = ms.manager
	await _f(10)
	var cam := Camera3D.new()
	ms.add_child(cam)
	var mates := m.team_bodies(0).filter(func(b): return b is BotCombatant)
	var c: Vector3 = mates[0].global_position
	cam.global_position = c + Vector3(0, 2.2, -5.5)
	cam.look_at(c + Vector3(0, 1.1, 2.0), Vector3.UP)
	cam.current = true
	ms.hud.visible = false
	ms.match_hud.visible = false
	ms.touch.visible = false
	ms.set_process(false)
	await _f(10)
	await _shot("07_agents_third_person")
	get_tree().quit()

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
