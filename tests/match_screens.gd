extends Node
## Renders match screenshots (needs a display or xvfb).

const OUT := "user://shots_m2/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	await get_tree().process_frame
	await _frames(30)
	var m: MatchManager = scene.manager
	await _shot("01_buy_menu")
	m.human_buy("weapon", "spectre")
	m.human_buy("armor", "light")
	scene.buy_menu.refresh()
	await _frames(5)
	await _shot("02_buy_menu_after_purchase")
	scene.buy_menu.visible = false
	await _frames(10)
	await _shot("03_spawn_buy_phase")
	m.time_left = 0.05
	await _frames(400)
	await _shot("04_combat_6s")
	get_tree().root.get_node("PlayerInput").scoreboard_held = true
	await _frames(3)
	await _shot("05_scoreboard")
	get_tree().root.get_node("PlayerInput").scoreboard_held = false
	# Watch the round play out for a while (spectate if dead).
	m.human.global_position = Vector3(-31, 0.05, 10)
	await _frames(900)
	await _shot("06_mid_round")
	m.human.health.take_hit({"amount": 999, "zone": "body", "attacker": "Test", "weapon": "Test"})
	await _frames(200)
	await _shot("07_spectating")
	# Overview shot of the map from above
	scene.buy_menu.visible = false
	scene.hud.visible = false
	scene.match_hud.visible = false
	scene.touch.visible = false
	scene.set_process(false)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.global_position = Vector3(0, 95, 18)
	cam.look_at(Vector3(0, 0, -2), Vector3.FORWARD)
	cam.current = true
	await _frames(5)
	await _shot("08_map_overview")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("shot ", name)
