extends "res://tests/firewall_compare.gd"
## The other Effekseer abilities next to the older particles (left old, right new), like firewall_compare.
##   godot --rendering-method mobile --fixed-fps 60 --path . res://tests/effects_compare.tscn   -> user://shots_fw/ab_*.png


func _effect(kind: String, new_look: bool, at: Vector3) -> Node3D:
	Settings.new_fx = new_look
	var w := Node3D.new()
	add_child(w)
	w.global_position = at
	match kind:
		"fire": Vfx.fire_patch(w, 3.8, 6.0)
		"strike":
			Vfx.explosion(w, 7.7)
			Vfx.fire_patch(w, 7.0, 6.0)
		"blast": Vfx.explosion(w, 6.0)
		"blight": Vfx.toxic_patch(w, 12.0, 8.0)
		"holy":
			var m := MeshInstance3D.new()
			m.mesh = CapsuleMesh.new()
			m.mesh.radius = 0.32
			m.mesh.height = 1.8
			m.position.y = 0.9
			w.add_child(m)
			var h := AbilityWorld.HolyfireAura.new()
			h.authority = false
			h.set_physics_process.call_deferred(false)
			h.spec = {"duration": 8.0}
			w.add_child(h)
	return w


func _run() -> void:
	var keep := Settings.new_fx
	# kind, distance apart, camera back, camera height, when to take pictures (frames)
	for k in [["fire", 5.5, 12.0, 3.0, [70]], ["strike", 11.0, 24.0, 6.0, [8, 22, 90]], ["blast", 8.0, 16.0, 3.0, [5, 14, 30, 60]],
			["blight", 14.0, 27.0, 6.0, [200]], ["holy", 1.6, 4.0, 1.5, [80]]]:
		cam.look_at_from_position(Vector3(0, k[3], k[2] - 8.0), Vector3(0, k[3] * 0.45, -8.0), Vector3.UP)
		for look in [false, true]:
			await _wait(5)
			var before := await _cost()
			var one := _effect(k[0], look, Vector3(0, 0, -8))
			await _wait(12)
			var a := await _cost()
			var t0 := Time.get_ticks_usec()
			for i in 20:
				await RenderingServer.frame_post_draw
			print("COST %s %s: +%d draw calls, +%d triangles, %.0f ms a frame here" % [k[0], "new" if look else "old", roundi(a[0] - before[0]), roundi(a[1] - before[1]), (Time.get_ticks_usec() - t0) / 20000.0])
			one.queue_free()
			await _wait(3)
		var pair := [_effect(k[0], false, Vector3(-k[1], 0, -8)), _effect(k[0], true, Vector3(k[1], 0, -8))]
		var at := 0
		for f in k[4]:
			await _wait(f - at)
			at = f
			await _snap("ab_%s_%d" % [k[0], f])
		for p in pair:
			p.queue_free()
		await _wait(5)
	Settings.new_fx = keep
	get_tree().quit()
