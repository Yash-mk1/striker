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
	var guns := ["raptor", "sidekick", "boar", "knife", "kestrel", "hammer", "rhino", "longbow"]
	if OS.has_environment("HOLD_GUN"):
		guns.fill(OS.get_environment("HOLD_GUN"))
	var who := ["scout", "major", "aria", "blaze", "vatic", "shifa", "tremor", "deon"]
	for i in 8:
		var body: Node3D = AgentVisuals.body(GameData.agent(who[i]), Color(0.3, 0.6, 1.0))
		body.position = Vector3(i * 1.1 - 3.85, 0, 0)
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
	var views := []
	for i in 8:
		var x := i * 1.1 - 3.85
		views.append(["%d_a" % i, Vector3(x + 0.55, 1.5, 1.25), Vector3(x, 1.28, 0.2)])
		views.append(["%d_b" % i, Vector3(x - 0.75, 1.45, 0.75), Vector3(x, 1.28, 0.25)])
	for v in views:
		cam.position = v[1]
		cam.look_at(v[2])
		for k in 3:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [out, v[0]])
	get_tree().quit()
