extends Node
func _ready() -> void:
	get_tree().root.get_node("Settings").force_touch_ui = true
	GameData.match_setup = {"mode": "swiftplay", "side": "attack", "difficulty": "normal", "human": true}
	var scene = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child.call_deferred(scene)
	for i in 30:
		await get_tree().process_frame
	var buckets := {"<0.5": 0, "0.5-1": 0, "1-2": 0, "2-5": 0, ">5": 0}
	var total := 0
	var far := 0
	var cam := get_viewport().get_camera_3d().global_position
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null or not m.is_visible_in_tree() or m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		var p := m.get_parent()
		var is_char := false
		while p:
			if p is CharacterBody3D or p is Player:
				is_char = true
			p = p.get_parent()
		if is_char:
			continue
		total += 1
		var sz := m.get_aabb().size * m.global_transform.basis.get_scale()
		var d := maxf(sz.x, maxf(sz.y, sz.z))
		var k := "<0.5" if d < 0.5 else ("0.5-1" if d < 1.0 else ("1-2" if d < 2.0 else ("2-5" if d < 5.0 else ">5")))
		buckets[k] += 1
		if m.global_position.distance_to(cam) > 45.0:
			far += 1
	print("CASTERS map meshes casting shadows: %d  by size %s  farther than 45 m from spawn camera: %d" % [total, buckets, far])
	get_tree().quit()
