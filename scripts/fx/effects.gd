class_name Effects
extends RefCounted
## Lightweight, phone-friendly combat effects: muzzle flash, tracers, impacts, hit puffs.
## The work is done by EffectsPool, which reuses its nodes (see effects_pool.gd).


static func muzzle_flash(parent: Node3D, local_pos: Vector3, suppressed: bool, size_mult := 1.0) -> void:
	EffectsPool.of(parent).muzzle_flash(parent, local_pos, suppressed, size_mult)


static func tracer(world: Node, from: Vector3, to: Vector3) -> void:
	EffectsPool.of(world).tracer(from, to)


static func impact(world: Node, pos: Vector3, normal: Vector3) -> void:
	if normal.length() < 0.5:
		return
	var pool := EffectsPool.of(world)
	pool.hole(pos, normal)
	pool.sparks(pos, normal)
	pool.dust(pos, normal)


static func blood_puff(world: Node, pos: Vector3, normal: Vector3) -> void:
	EffectsPool.of(world).puff(pos, normal)


static func eject_shell(world: Node, pos: Vector3, vel: Vector3, size := 1.0) -> void:
	EffectsPool.of(world).eject_shell(pos, vel, size)
