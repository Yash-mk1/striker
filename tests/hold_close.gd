extends Node3D
## Close-up screenshots of third-person gun holding (needs xvfb).
func _ready():
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.25, 0.27, 0.3)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.7, 0.7, 0.75)
	e.ambient_light_energy = 0.7
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.6
	add_child(sun)
	var guns := ["raptor", "sidekick", "kestrel", "hammer"]
	for i in 4:
		var body: Node3D = AgentVisuals.body(GameData.agent("scout"), Color(0.3, 0.6, 1.0))
		body.position = Vector3(i * 1.3 - 1.95, 0, 0)
		add_child(body)
		var ap := body.find_child("AnimationPlayer", true, false) as AnimationPlayer
		ap.play("idle")
		var sk := body.find_child("Skeleton3D", true, false) as Skeleton3D
		var def := GameData.weapon(guns[i])
		var gun := ModelFactory.weapon_for(def)
		sk.add_child(gun)
		var ik := HoldIK.new()
		sk.add_child(ik)
		ik.set_gun(gun, BotCombatant._hold_kind(def), body)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 40
	var out := OS.get_environment("SF_OUT") if OS.get_environment("SF_OUT") != "" else "/tmp/hold"
	for v in [["front", Vector3(0.2, 1.5, 4.6), Vector3(0.2, 1.25, 0)], ["side", Vector3(4.2, 1.5, 1.6), Vector3(0, 1.25, 0.2)],
			["close", Vector3(-1.2, 1.5, 1.5), Vector3(-1.85, 1.3, 0.2)]]:
		cam.position = v[1]
		cam.look_at(v[2])
		for k in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, v[0]])
	get_tree().quit()
