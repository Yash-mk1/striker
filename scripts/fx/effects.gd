class_name Effects
extends RefCounted
## Lightweight, phone-friendly combat effects: muzzle flash, tracers, impacts, hit puffs.
## The work is done by EffectsPool, which reuses its nodes (see effects_pool.gd).


static func muzzle_flash(parent: Node3D, local_pos: Vector3, suppressed: bool, size_mult := 1.0, tint := Color.TRANSPARENT) -> void:
	EffectsPool.of(parent).muzzle_flash(parent, local_pos, suppressed, size_mult, tint)


static func tracer(world: Node, from: Vector3, to: Vector3) -> void:
	EffectsPool.of(world).tracer(from, to)


static func impact(world: Node, pos: Vector3, normal: Vector3) -> void:
	if normal.length() < 0.5:
		return
	EffectsPool.of(world).impact(pos, normal, FoundryCover.surface_at(pos))


static func blood_puff(world: Node, pos: Vector3, normal: Vector3) -> void:
	EffectsPool.of(world).puff(pos, normal)


static func eject_shell(world: Node, pos: Vector3, vel: Vector3, size := 1.0) -> void:
	EffectsPool.of(world).eject_shell(pos, vel, size)
