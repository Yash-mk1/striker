extends Node
## Renders a few in-game screenshots for visual checks (needs a display or xvfb):
##   godot --path . res://tests/screenshots.tscn -- --touch

const OUT := "user://shots/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_tree().root.get_node("Settings").force_touch_ui = true
	get_tree().root.get_node("Settings").quality = 1
	var main = load("res://scenes/range.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	await _frames(20)
	var p: Player = main.player
	var pin = get_tree().root.get_node("PlayerInput")
	main.set_duel_bot(false)

	await _shot("01_spawn_rifle")

	# Aim at a 10 m target and fire a few rounds for hit numbers + effects.
	var bot: TrainingBot = main.map.lane_bots[2]
	_aim(p, bot.global_position + Vector3(0, 1.25, 0))
	await _frames(5)
	pin.fire_held = true
	await _frames(8)
	pin.fire_held = false
	await _frames(3)
	await _shot("02_firing_hits")

	pin.ads_active = true
	await _frames(20)
	await _shot("03_aim_down_sights")
	pin.ads_active = false

	p.weapons.give("operator")
	p.weapons.equip(0, true)
	_aim(p, main.map.lane_bots[12].global_position + Vector3(0, 1.6, 0))
	pin.ads_active = true
	await _frames(25)
	await _shot("04_operator_scope")
	pin.ads_active = false

	p.weapons.give("sheriff")
	p.weapons.equip(1, true)
	await _frames(15)
	await _shot("05_sheriff")

	# Penetration walls
	p.global_position = Vector3(-28, 0.05, -4)
	p.rotation = Vector3.ZERO
	p.head.rotation = Vector3.ZERO
	p.set("_pitch", 0.0)
	await _frames(20)
	await _shot("06_wall_test_area")

	# Duel arena
	main.set_duel_bot(true)
	p.global_position = Vector3(26, 0.05, -6)
	_aim(p, main.map.duel_bot.global_position + Vector3(0, 1.2, 0))
	p.weapons.equip(2, true)
	await _frames(10)
	p.weapons.equip(0, true)
	p.weapons.give("spectre")
	p.weapons.equip(0, true)
	await _frames(15)
	await _shot("07_duel_arena_smg")
	await _frames(200)
	await _shot("08_after_duel")

	# Platform overview
	main.set_duel_bot(false)
	p.respawn()
	p.global_position = Vector3(-24, 3.2, 10)
	_aim(p, Vector3(0, 1, -20))
	await _frames(20)
	await _shot("09_platform_view")
	get_tree().quit()


func _aim(p: Player, target: Vector3) -> void:
	p.look_at(Vector3(target.x, p.global_position.y, target.z), Vector3.UP)
	var eye := p.global_position + Vector3(0, p.head.position.y, 0)
	var d := target - eye
	var pitch := rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))
	p.head.rotation_degrees.x = pitch
	p.set("_pitch", pitch)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(OUT + name + ".png")
	print("shot ", ProjectSettings.globalize_path(OUT + name + ".png"))
