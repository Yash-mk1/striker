extends Node3D
## Preview rig: all agents in a row, front and three-quarter, match lighting.
func _ready() -> void:
	var map := FoundryMap.new()
	add_child(map)
	map.build()
	map.set_barriers(false)
	var org := Vector3(-33, 0, -14)
	var ids := GameData.agent_order
	var x := -float(ids.size() - 1) * 0.5 * 1.3
	for id in ids:
		var b := AgentVisuals.body(GameData.agent(id), Color(0.2, 0.7, 1.0))
		b.position = org + Vector3(x, 0, 0)
		b.rotation.y = PI * 0.0
		b.rotation.y = 0.0
		add_child(b)
		var ap := b.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap and ap.has_animation("idle"):
			ap.play("idle")
		x += 1.3
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	var views := {"front": [org + Vector3(0, 1.3, 9.0), org + Vector3(0, 1.0, 0)], "left": [org + Vector3(-7, 1.4, 6.0), org + Vector3(-1.5, 1.0, 0)],
		"close": [org + Vector3(-3.9, 1.5, 3.2), org + Vector3(-3.9, 1.25, 0)], "close2": [org + Vector3(0.3, 1.5, 3.2), org + Vector3(0.3, 1.25, 0)],
		"close3": [org + Vector3(4.4, 1.5, 3.2), org + Vector3(4.4, 1.25, 0)]}
	for k in views:
		cam.position = views[k][0]
		cam.look_at(views[k][1])
		for i in 20:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("/tmp/map/ag_%s.png" % k)
	get_tree().quit()
