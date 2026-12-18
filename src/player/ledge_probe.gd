class_name LedgeProbe
extends RefCounted
## Finds a ledge in front of the player that can be mantled: shape cast down for its height, rays for
## its face and flat top, a capsule query for room to stand. Pure queries on the physics space.

class Result:
	extends RefCounted
	var found: bool = false
	var height: float = 0.0          # of the ledge top above the player's feet
	var target: Vector3 = Vector3.ZERO   # where the feet end up
	var reason: String = ""


static func find(p: Player) -> Result:
	var out: Result = Result.new()
	var t: PlayerTuning = p.tuning
	var fwd: Vector3 = -p.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	var feet: Vector3 = p.global_position
	var mask: int = Layers.WORLD | Layers.DOOR
	var probe_xz: Vector3 = feet + fwd * t.mantle_reach
	var start_y: float = feet.y + t.height_standing
	var drop: float = t.height_standing

	# 1. Shape cast straight down: where is the first thing under the probe sphere?
	var sphere: SphereShape3D = SphereShape3D.new()
	sphere.radius = t.mantle_probe_radius
	var sq: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	sq.shape = sphere
	sq.transform = Transform3D(Basis.IDENTITY, Vector3(probe_xz.x, start_y, probe_xz.z))
	sq.motion = Vector3.DOWN * drop
	sq.collision_mask = mask
	sq.exclude = [p.get_rid()]
	var fr: PackedFloat32Array = space.cast_motion(sq)
	if fr.size() < 2 or fr[1] >= 1.0:
		out.reason = "no ledge under probe"
		return out
	if fr[0] <= 0.0:
		out.reason = "probe starts inside geometry (too high)"
		return out

	# 2. Exact top and flatness by a ray at the same spot.
	var top_y: float = start_y - fr[0] * drop - t.mantle_probe_radius
	var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(
		Vector3(probe_xz.x, top_y + 0.3, probe_xz.z), Vector3(probe_xz.x, top_y - 0.15, probe_xz.z), mask, [p.get_rid()])
	var hit: Dictionary = space.intersect_ray(ray)
	if hit.is_empty():
		out.reason = "no flat top at probe"
		return out
	var hit_pos: Vector3 = hit["position"]
	var hit_normal: Vector3 = hit["normal"]
	if hit_normal.y < t.mantle_flat_normal_y:
		out.reason = "top is not flat"
		return out
	top_y = hit_pos.y
	out.height = top_y - feet.y
	if out.height < t.mantle_min_height or out.height > t.mantle_max_height + t.mantle_tolerance:
		out.reason = "height %.2f out of range" % out.height
		return out

	# 3. A face right in front, just under the top edge (not a gap to leap across).
	var face_from: Vector3 = Vector3(feet.x, top_y - 0.1, feet.z)
	var face_to: Vector3 = face_from + fwd * (t.mantle_reach + t.mantle_probe_radius + 0.05)
	var face: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(face_from, face_to, mask, [p.get_rid()]))
	if face.is_empty():
		out.reason = "no face in reach"
		return out
	var face_pos: Vector3 = face["position"]
	var goal_xz: Vector3 = face_pos + fwd * (t.radius + 0.08)

	# 4. Room to stand on top: a standing capsule just above the ledge must overlap nothing.
	var cap: CapsuleShape3D = CapsuleShape3D.new()
	cap.radius = t.radius - 0.02
	cap.height = t.height_standing - 0.1
	var cq: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	cq.shape = cap
	cq.transform = Transform3D(Basis.IDENTITY, Vector3(goal_xz.x, top_y + 0.06 + cap.height * 0.5, goal_xz.z))
	cq.collision_mask = mask
	cq.exclude = [p.get_rid()]
	if not space.intersect_shape(cq, 1).is_empty():
		out.reason = "no room on the ledge"
		return out
	var floor_ray: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(
		Vector3(goal_xz.x, top_y + 0.3, goal_xz.z), Vector3(goal_xz.x, top_y - 0.15, goal_xz.z), mask, [p.get_rid()]))
	if floor_ray.is_empty():
		out.reason = "ledge too narrow"
		return out
	out.target = Vector3(goal_xz.x, top_y, goal_xz.z)
	out.found = true
	return out
