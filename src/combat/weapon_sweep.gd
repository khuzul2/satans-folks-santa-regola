class_name WeaponSweep
extends RefCounted
## The swept shape of a weapon (architecture.md 6.1): every physics tick the blade's box is moved from its previous to
## its current frame in sub-steps so that no point of it travels further than `gap` metres between two queries. A thin
## target cannot be skipped, whatever the physics rate. No area overlaps: only shape queries.

## One thing the sweep touched.
class Contact:
	var collider: Object = null
	var zone: HitZone = null
	var point: Vector3 = Vector3.ZERO
	var t: float = 0.0                 # 0..1 along this tick's motion
	var frame: Transform3D = Transform3D.IDENTITY
	var aimed: bool = false            # moved to the head that was aimed at (PlayerCombat._aimed_contact): `point` is on it


## The first solid thing the blade met (a wall, a door, a crate): where, which way the surface faces, and how far along the motion.
class SolidContact:
	var collider: Object = null
	var point: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.UP
	var t: float = 0.0
	var frame: Transform3D = Transform3D.IDENTITY


var box: BoxShape3D = BoxShape3D.new()
var centre: Vector3 = Vector3.ZERO     # box centre in the weapon frame
var radius: float = 0.1                # farthest corner from the weapon frame origin
var gap: float = 0.03
var max_steps: int = 80
var steps_last: int = 0


func _init(size: Vector3, local_centre: Vector3, max_gap: float, step_cap: int) -> void:
	box.size = size
	centre = local_centre
	gap = max_gap
	max_steps = step_cap
	var far: float = 0.0
	for sx: float in [-0.5, 0.5]:
		for sy: float in [-0.5, 0.5]:
			for sz: float in [-0.5, 0.5]:
				far = maxf(far, (local_centre + Vector3(size.x * sx, size.y * sy, size.z * sz)).length())
	radius = far


## Builds the sweep of a weapon model from the bounds of its mesh (weapon frame: grip at the origin, blade along +Y).
static func for_bounds(bounds: AABB, feel: CombatFeel) -> WeaponSweep:
	var top: float = bounds.end.y
	var bottom: float = maxf(bounds.position.y, 0.0)    # the part behind the grip does not cut
	var size: Vector3 = Vector3(maxf(bounds.size.x, feel.sweep_min_thickness), top - bottom, maxf(bounds.size.z, feel.sweep_min_thickness))
	size += Vector3.ONE * feel.sweep_grow * 2.0
	var mid: Vector3 = Vector3(bounds.get_center().x, (top + bottom) * 0.5, bounds.get_center().z)
	return WeaponSweep.new(size, mid, feel.sweep_gap_m, feel.sweep_max_steps)


## Sub-steps needed between two frames.
func steps_for(from: Transform3D, to: Transform3D) -> int:
	var angle: float = from.basis.get_rotation_quaternion().angle_to(to.basis.get_rotation_quaternion())
	var travel: float = (to.origin - from.origin).length() + angle * radius
	return clampi(ceili(travel / gap), 1, max_steps)


## Sweeps from frame `from` to frame `to` (weapon frames in world space). Returns the contacts, each collider once,
## in the order the blade met them (within one sub-step: HitOrder). `include_start`: also test the starting frame (first tick of a swing).
func cast(space: PhysicsDirectSpaceState3D, from: Transform3D, to: Transform3D, exclude: Array[RID], mask: int,
		include_start: bool = false) -> Array[Contact]:
	var out: Array[Contact] = []
	var seen: Dictionary[int, bool] = {}
	var n: int = steps_for(from, to)
	steps_last = n
	var q_from: Quaternion = from.basis.get_rotation_quaternion()
	var q_to: Quaternion = to.basis.get_rotation_quaternion()
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	params.shape = box
	params.collision_mask = mask
	params.collide_with_areas = true
	params.collide_with_bodies = true
	params.exclude = exclude
	params.margin = 0.0
	for i: int in range(0 if include_start else 1, n + 1):
		var t: float = float(i) / float(n)
		var frame: Transform3D = Transform3D(Basis(q_from.slerp(q_to, t)), from.origin.lerp(to.origin, t))
		var box_tf: Transform3D = frame * Transform3D(Basis.IDENTITY, centre)
		params.transform = box_tf
		var found: Array[Dictionary] = space.intersect_shape(params, HitOrder.QUERY_MAX)
		if found.is_empty():
			continue
		var contacts: Array = space.collide_shape(params, HitOrder.QUERY_MAX)
		var along: Vector3 = box_tf.basis.y * box.size.y * 0.5
		for obj: Object in HitOrder.nearest_first(found, box_tf.origin - along, box_tf.origin + along):
			var id: int = obj.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			var c: Contact = Contact.new()
			c.collider = obj
			c.zone = obj as HitZone
			c.t = t
			c.frame = frame
			c.point = HitOrder.point_on(obj, contacts, box_tf.origin)
			out.append(c)
	return out


## Like `cast`, for solid bodies: the first one in `mask` that is not a receiver of blows (a node with apply_hit up its parents is
## a target, not a wall: those come back in `targets` instead, for the caller to strike). Null when the way is clear.
func cast_solid(space: PhysicsDirectSpaceState3D, from: Transform3D, to: Transform3D, exclude: Array[RID], mask: int,
		include_start: bool, targets: Array[Object]) -> SolidContact:
	var n: int = steps_for(from, to)
	var q_from: Quaternion = from.basis.get_rotation_quaternion()
	var q_to: Quaternion = to.basis.get_rotation_quaternion()
	var params: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	params.shape = box
	params.collision_mask = mask
	params.collide_with_areas = false
	params.collide_with_bodies = true
	params.margin = 0.0
	var skipped: Array[RID] = exclude.duplicate()
	for i: int in range(0 if include_start else 1, n + 1):
		var t: float = float(i) / float(n)
		var frame: Transform3D = Transform3D(Basis(q_from.slerp(q_to, t)), from.origin.lerp(to.origin, t))
		params.transform = frame * Transform3D(Basis.IDENTITY, centre)
		for attempt: int in range(5):
			params.exclude = skipped
			var rest: Dictionary = space.get_rest_info(params)
			if rest.is_empty():
				break
			var cid: int = rest["collider_id"]
			var obj: Object = instance_from_id(cid)
			if obj == null:
				break
			if _is_receiver(obj):
				if not targets.has(obj):
					targets.append(obj)
				var rid: RID = rest["rid"]
				skipped.append(rid)
				continue
			var c: SolidContact = SolidContact.new()
			c.collider = obj
			c.point = rest["point"]
			var nrm: Vector3 = rest["normal"]
			var toward: Vector3 = params.transform.origin - c.point
			c.normal = (-nrm if nrm.dot(toward) < 0.0 else nrm).normalized()
			c.t = t
			c.frame = frame
			return c
	return null


static func _is_receiver(obj: Object) -> bool:
	var n: Node = obj as Node
	while n != null:
		if n.has_method(&"apply_hit"):
			return true
		n = n.get_parent()
	return false
