class_name AimedPart
extends RefCounted
## What the view is on: of a body's hit zones, the one whose middle line the line of sight passes nearest, measured in that zone's own
## radius. The head sits inside the capsule of the upper torso, so the first zone a ray would meet is often not the one looked at.

const SIGHT_M: float = 5.0      # longer than any melee reach


## True when `origin` looking along `direction` passes through a head zone of `zones` and nearer its middle than any other zone's.
static func is_head(zones: Array[HitZone], origin: Vector3, direction: Vector3) -> bool:
	var head: float = INF
	var other: float = INF
	for zone: HitZone in zones:
		if zone.collision_layer == 0 or _radius(zone) <= 0.0:
			continue
		var line: PackedVector3Array = _axis(zone)
		var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(origin, origin + direction * SIGHT_M, line[0], line[1])
		var off: float = near[0].distance_to(near[1]) / _radius(zone)
		if zone.part == Enums.BodyPart.HEAD:
			head = minf(head, off)
		else:
			other = minf(other, off)
	return head <= 1.0 and head < other


## The point of `zone`'s skin that faces `from`: where a blow on that zone draws its blood.
static func surface_point(zone: HitZone, from: Vector3) -> Vector3:
	var line: PackedVector3Array = _axis(zone)
	var on: Vector3 = Geometry3D.get_closest_point_to_segment(from, line[0], line[1])
	var out: Vector3 = from - on
	return on + out.limit_length(_radius(zone))


## How far `point` is from `zone`'s skin (metres); inside it, less than zero.
static func off_skin(zone: HitZone, point: Vector3) -> float:
	var line: PackedVector3Array = _axis(zone)
	return point.distance_to(Geometry3D.get_closest_point_to_segment(point, line[0], line[1])) - _radius(zone)


## How far the line `from`-`to` stays off `zone`'s skin (metres); less than zero when it goes into it.
static func line_off_skin(zone: HitZone, from: Vector3, to: Vector3) -> float:
	var line: PackedVector3Array = _axis(zone)
	var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(from, to, line[0], line[1])
	return near[0].distance_to(near[1]) - _radius(zone)


## The middle line of a zone's shape, world: a capsule's (the actors' zones, the training post's) or a ball's one point.
static func _axis(zone: HitZone) -> PackedVector3Array:
	var shape: CollisionShape3D = zone.get_child(0) as CollisionShape3D
	var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
	var half: Vector3 = Vector3.UP * maxf(capsule.height * 0.5 - capsule.radius, 0.0) if capsule != null else Vector3.ZERO
	return PackedVector3Array([shape.global_transform * -half, shape.global_transform * half])


static func _radius(zone: HitZone) -> float:
	var shape: CollisionShape3D = zone.get_child(0) as CollisionShape3D
	var radius: float = 0.0             # a shape of another kind: not judged
	if shape.shape is CapsuleShape3D:
		radius = (shape.shape as CapsuleShape3D).radius
	elif shape.shape is SphereShape3D:
		radius = (shape.shape as SphereShape3D).radius
	return radius * shape.global_transform.basis.get_scale().x
