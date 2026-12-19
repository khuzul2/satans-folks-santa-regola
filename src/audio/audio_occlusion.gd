class_name AudioOcclusion
extends RefCounted
## Sound through walls (art-direction.md 11): a ray from the sound to the listener, counting the solid things in
## the way. The rules (AudioRules.occlusion_db / occlusion_cutoff_hz) turn the count into a quieter, duller sound.

## How many solid colliders (up to `max_walls`) lie between `from` and `to`. Each hit is excluded and the ray
## continues, so a thin wall counts once and two rooms count twice.
static func count_walls(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, max_walls: int) -> int:
	if space == null or from.is_equal_approx(to):
		return 0
	var exclude: Array[RID] = []
	var walls: int = 0
	var origin: Vector3 = from
	while walls < max_walls:
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin, to, mask, exclude)
		var hit: Dictionary = space.intersect_ray(q)
		if hit.is_empty():
			break
		walls += 1
		var rid: RID = hit["rid"]
		exclude.append(rid)
		var pos: Vector3 = hit["position"]
		origin = pos
	return walls


## The mask of things that stop sound: the world and closed doors.
static func mask() -> int:
	return Layers.WORLD | Layers.DOOR
