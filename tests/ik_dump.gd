extends Node3D
## Dumps hand/finger poses of IK-held guns so two versions of HoldIK can be compared exactly.
func _ready():
	var guns := ["raptor", "sidekick", "kestrel", "hammer", "longbow"]
	for i in guns.size():
		var body: Node3D = AgentVisuals.body(GameData.agent("scout"), Color(0.3, 0.6, 1.0))
		body.position = Vector3(i * 1.3, 0, 0)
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
		ik.torso_twist = 0.2 * i
	for k in 12:
		await get_tree().process_frame
	var h := 0
	for sk in find_children("*", "Skeleton3D", true, false):
		var s := sk as Skeleton3D
		for b in s.get_bone_count():
			var t := s.get_bone_global_pose(b)
			var v := "%.4f %.4f %.4f %.4f %.4f %.4f" % [t.origin.x, t.origin.y, t.origin.z, t.basis.x.x, t.basis.y.y, t.basis.z.z]
			h = hash([h, v])
	print("IKHASH ", h)
	get_tree().quit()
