class_name ExactPile
extends Node
## Fallen bodies and pieces rest on one another (exact cuts). Corpses, parted halves and severed limbs get a physics layer
## of their own that only they look at, so they pile up and never touch the player or the living (whose masks do not name
## it). Bones of one ragdoll do not collide with each other. Two bodies that already overlap when one of them appears (a cut
## stump, two halves, enemies dying shoulder to shoulder) pass through each other until they have come apart: nothing is
## thrown out of an overlap. A pile that will not rest is damped after ExactCuts.pile_calm_after_s.
## One node per scene, made by the first body handed to it.

const NAME: String = "ExactPile"
const LAYER: int = 1 << 7                # corpses and pieces; not one of the Layers of the game: nothing else looks at it
const APART_M: float = 0.012             # an excepted pair collides again when this far apart
const START_M: float = 0.004             # ... and is excepted when nearer than this at the start
const CHECK_EVERY: int = 6               # each waiting pair is measured on one tick in this many: some never come apart

## One rigid thing and the capsule that stands for it (body space).
class Part extends RefCounted:
	var body: PhysicsBody3D
	var from: Vector3 = Vector3.ZERO
	var to: Vector3 = Vector3.ZERO
	var radius: float = 0.05


class Group extends RefCounted:
	var parts: Array[Part] = []
	var age_s: float = 0.0
	var calmed: bool = false


var _groups: Array[Group] = []
var _waiting: Array[Array] = []          # [Part, Part] excepted until they are apart
var _tick: int = 0


static func of(scene_node: Node) -> ExactPile:
	var root: Node = scene_node.get_tree().current_scene
	if root == null:
		root = scene_node.get_tree().root
	var had: ExactPile = root.get_node_or_null(NAME) as ExactPile
	if had == null:
		had = ExactPile.new()
		had.name = NAME
		root.add_child(had)
	return had


## A ragdoll that has just started (a corpse, the upper half of a parted body).
func add_ragdoll(ragdoll: ActorRagdoll) -> void:
	var group: Group = Group.new()
	for pb: PhysicalBone3D in ragdoll.bones:
		var shape: CollisionShape3D = pb.get_child(0) as CollisionShape3D
		var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
		var half: Vector3 = shape.transform.basis.y * maxf(capsule.height * 0.5 - capsule.radius, 0.0)
		group.parts.append(_part(pb, shape.transform.origin - half, shape.transform.origin + half, capsule.radius))
	for i: int in range(group.parts.size()):
		for j: int in range(i + 1, group.parts.size()):
			_except(group.parts[i].body, group.parts[j].body, true)
	_add(group)


## A severed limb or head.
func add_limb(limb: RigidBody3D) -> void:
	var shape: CollisionShape3D = null
	for child: Node in limb.get_children():
		if child is CollisionShape3D:
			shape = child as CollisionShape3D
	if shape == null or not shape.shape is BoxShape3D:
		return
	var size: Vector3 = (shape.shape as BoxShape3D).size
	var long: int = size.max_axis_index()
	var side: Vector2 = Vector2(size[(long + 1) % 3], size[(long + 2) % 3]) * 0.5
	var radius: float = side.length()
	var axis: Vector3 = Vector3.ZERO
	axis[long] = maxf(size[long] * 0.5 - radius, 0.0)
	var group: Group = Group.new()
	group.parts.append(_part(limb, shape.position - axis, shape.position + axis, radius))
	_add(group)


func waiting() -> int:
	return _waiting.size()


static func _part(body: PhysicsBody3D, from: Vector3, to: Vector3, radius: float) -> Part:
	var out: Part = Part.new()
	out.body = body
	out.from = from
	out.to = to
	out.radius = radius
	body.collision_layer |= LAYER
	body.collision_mask |= LAYER
	return out


static func _except(a: PhysicsBody3D, b: PhysicsBody3D, on: bool) -> void:
	if on:
		a.add_collision_exception_with(b)
		b.add_collision_exception_with(a)
	else:
		a.remove_collision_exception_with(b)
		b.remove_collision_exception_with(a)


static func _alive(part: Part) -> bool:
	return is_instance_valid(part.body) and part.body.is_inside_tree() and not part.body.is_queued_for_deletion() \
			and (part.body.collision_layer & LAYER) != 0


static func _gap(a: Part, b: Part) -> float:
	var xa: Transform3D = a.body.global_transform
	var xb: Transform3D = b.body.global_transform
	var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(xa * a.from, xa * a.to, xb * b.from, xb * b.to)
	return near[0].distance_to(near[1]) - a.radius - b.radius


func _add(group: Group) -> void:
	for other: Group in _groups:
		for a: Part in group.parts:
			for b: Part in other.parts:
				if _alive(b) and _gap(a, b) < START_M:
					_except(a.body, b.body, true)
					_waiting.append([a, b])
	_groups.append(group)


func _physics_process(delta: float) -> void:
	_tick += 1
	for i: int in range(_waiting.size() - 1, -1, -1):
		if (i + _tick) % CHECK_EVERY != 0:
			continue
		var a: Part = _waiting[i][0]
		var b: Part = _waiting[i][1]
		if not _alive(a) or not _alive(b):
			_waiting.remove_at(i)
		elif _gap(a, b) > APART_M:
			_except(a.body, b.body, false)
			_waiting.remove_at(i)
	var gone: bool = false
	for i: int in range(_groups.size() - 1, -1, -1):
		var group: Group = _groups[i]
		for k: int in range(group.parts.size() - 1, -1, -1):
			if not _alive(group.parts[k]):
				group.parts.remove_at(k)
				gone = true
		if group.parts.is_empty():
			_groups.remove_at(i)
			continue
		group.age_s += delta
		if not group.calmed and group.age_s >= ExactCuts.tuning().pile_calm_after_s:
			group.calmed = true
			_calm(group)
	if gone:
		_wake()                                # what lay on a body that is gone must fall


static func _calm(group: Group) -> void:
	for part: Part in group.parts:
		var bone: PhysicalBone3D = part.body as PhysicalBone3D
		if bone != null:
			bone.linear_damp = ExactCuts.tuning().pile_linear_damp
			bone.angular_damp = ExactCuts.tuning().pile_angular_damp


func _wake() -> void:
	for group: Group in _groups:
		for part: Part in group.parts:
			PhysicsServer3D.body_set_state(part.body.get_rid(), PhysicsServer3D.BODY_STATE_SLEEPING, false)
