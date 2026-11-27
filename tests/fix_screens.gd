extends Node
## Screenshots of the fixed buy menu and the raised crosshair (needs xvfb).
const OUT := "user://shots_fixes/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	Settings.force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true, "agent": "jett",
		"overrides": {"buy_time": 60.0}}
	get_tree().change_scene_to_file("res://scenes/match.tscn")
	await get_tree().create_timer(1.5).timeout
	var ms = get_tree().current_scene
	var st: CombatantStats = ms.manager.human_stats
	st.credits = 4000
	ms.buy_menu.open()
	await _f(5)
	ms.buy_menu._on_item("ability", "C")
	ms.buy_menu._on_item("ability", "C")
	ms.buy_menu._on_item("armor", "heavy")
	await _f(10)
	await _shot("01_buy_menu")
	ms.buy_menu.visible = false
	await _f(20)
	await _shot("02_crosshair")
	get_tree().quit()

func _f(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
