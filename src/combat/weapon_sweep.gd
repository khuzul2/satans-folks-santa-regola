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
## in the order the blade met them. `include_start`: also test the starting frame (first tick of a swing).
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
		var found: Array[Dictionary] = space.intersect_shape(params, 16)
		if found.is_empty():
			continue
		var contacts: Array = space.collide_shape(params, 16)
		for f: Dictionary in found:
			var obj: Object = f["collider"]
			if obj == null:
				continue
			var id: int = obj.get_instance_id()
			if seen.has(id):
				continue
			seen[id] = true
			var c: Contact = Contact.new()
			c.collider = obj
			c.zone = obj as HitZone
			c.t = t
			c.frame = frame
			var pt: Vector3 = box_tf.origin
			if contacts.size() >= 2:
				pt = contacts[1]
			c.point = pt
			out.append(c)
	return out
