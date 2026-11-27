extends Node
## Screenshots: all 8 agents on the soldier body (front), and animation frames (needs xvfb).
const OUT := "user://shots_soldier/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	get_parent().remove_child.call_deferred(self)
	get_tree().root.add_child.call_deferred(self)
	await get_tree().create_timer(0.3).timeout
	var world := Node3D.new()
	get_tree().root.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.8)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.82, 0.9)
	env.environment.ambient_light_energy = 0.7
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 25, 0)
	world.add_child(sun)
	var floor := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor.mesh = pm
	world.add_child(floor)
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.current = true
	var bodies := []
	var i := 0
	for id in GameData.agent_order:
		var team := Color(0.25, 0.65, 1.0) if i % 2 == 0 else Color(1.0, 0.28, 0.25)
		var b := AgentVisuals.body(GameData.agent(id), team)
		world.add_child(b)
		b.position = Vector3(i * 0.9 - 3.15, 0, 0)
		var ap := b.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if ap:
			ap.play("idle")
		bodies.append(b)
		i += 1
	cam.position = Vector3(0, 1.3, 5.2)
	cam.look_at(Vector3(0, 1.0, 0), Vector3.UP)
	await _f(30)
	await _shot("01_lineup")
	cam.position = Vector3(-2.7, 1.6, 1.6)
	cam.look_at(Vector3(-2.7, 1.55, 0), Vector3.UP)
	await _f(5)
	await _shot("02_heads_left")
	cam.position = Vector3(0.9, 1.6, 1.6)
	cam.look_at(Vector3(0.9, 1.55, 0), Vector3.UP)
	await _f(5)
	await _shot("03_heads_right")
	# Animations, side view
	for b in bodies:
		b.visible = false
	var hero: Node3D = bodies[0]
	hero.visible = true
	hero.position = Vector3.ZERO
	hero.rotation.y = -PI * 0.5
	var ap: AnimationPlayer = hero.find_child("AnimationPlayer", true, false)
	cam.position = Vector3(0, 1.0, 3.6)
	cam.look_at(Vector3(0, 0.9, 0), Vector3.UP)
	for an in ["idle", "walk", "run", "crouch", "death"]:
		ap.play(an)
		ap.seek(ap.get_animation(an).length * (0.95 if an == "death" else 0.3), true)
		ap.pause()
		await _f(4)
		await _shot("anim_" + an)
	get_tree().quit()

func _f(n: int) -> void:
	for k in n:
		await get_tree().process_frame

func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OUT + n + ".png")
	print("shot ", n)
