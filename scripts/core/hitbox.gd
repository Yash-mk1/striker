class_name Hitbox
extends Area3D

## Head hit sphere radius for every body (players, bots, training dummies), same for all
## agents so it stays fair. 0.2 m (was 0.15) makes headshots a bit more forgiving.
const HEAD_RADIUS := 0.2
## A damage zone (head / body / leg) belonging to an entity with a HealthComponent.

@export var zone: String = "body"
var entity: Node = null   # owner that has a `health` HealthComponent


static func make(zone_name: String, owner_entity: Node, shape: Shape3D, offset: Vector3) -> Hitbox:
	var hb := Hitbox.new()
	hb.zone = zone_name
	hb.entity = owner_entity
	hb.name = "Hitbox_%s" % zone_name
	hb.collision_layer = Ballistics.MASK_HITBOX
	hb.collision_mask = 0
	hb.monitoring = false
	hb.monitorable = true
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = offset
	hb.add_child(cs)
	return hb
