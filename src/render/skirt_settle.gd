class_name SkirtSettle
extends Node
## P3-71: tells the shaders of a dead body in a long skirt (RagdollTuning.long_skirt_models) where the ground, its hips and
## its legs are, so that the cloth sags onto them (shaders/inc/skirt_settle.gdshaderinc). A child of the corpse. It reads the
## ragdoll's bodies, or the bones of a corpse laid out by its death clip, and writes instance uniforms only when something
## has changed: a body at rest costs a few reads a tick, a moved one is followed. Looks only. Limbs and halves cut off a
## body are meshes of their own and are never touched.

const NODE_NAME: StringName = &"SkirtSettle"
const PLANE: StringName = &"settle_plane"
const HIP: StringName = &"settle_hip"
const LEG: StringName = &"settle_leg"
const SHAPE: StringName = &"settle_shape"
const RAY_UP_M: float = 0.15           # the hips lie inside the body: the ground is under them, and what is over them is none
const RAY_DOWN_M: float = 1.6
const LOOK_AGAIN_M: float = 0.02        # the ground is looked for again when the hips have moved this far
const WRITE_M: float = 0.004            # smaller moves are not written
const FLOOR_UP: float = 0.6             # a surface whose normal rises less than this is not ground: level is taken
const LEG_LEAST_M: float = 0.2          # legs folded under the hips say no direction: the trunk does, backwards

var tuning: RagdollTuning
var amount: float = 0.0                 # 0..1, as written
var hip: Vector3 = Vector3.ZERO
var along: Vector3 = Vector3.ZERO
var normal: Vector3 = Vector3.UP
var meshes: Array[MeshInstance3D] = []

var _skeleton: Skeleton3D
var _ragdoll: ActorRagdoll
var _started: float = 0.0               # the ease, before it is smoothed
var _ground: Vector3 = Vector3.ZERO     # a point of it, under the hips
var _looked_at: Vector3 = Vector3.INF
var _written_hip: Vector3 = Vector3.INF
var _written_along: Vector3 = Vector3.ZERO
var _written_normal: Vector3 = Vector3.ZERO


## Null when this body wears no long skirt. `ragdoll` may be null (a death clip). `at_once`: settled from the first tick.
static func attach(corpse: Node, skeleton: Skeleton3D, ragdoll: ActorRagdoll, at_once: bool) -> SkirtSettle:
	var rules: RagdollTuning = RagdollTuning.load_default()
	if not rules.long_skirt_models.has(ActorRagdoll.model_name(skeleton)):
		return null
	var s: SkirtSettle = SkirtSettle.new()
	s.name = NODE_NAME
	s.tuning = rules
	s._skeleton = skeleton
	s._ragdoll = ragdoll
	s._started = 1.0 if at_once else 0.0
	for node: Node in skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.skin != null:
			s.meshes.append(mi)
	corpse.add_child(s)
	return s


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_skeleton) or (_ragdoll != null and not _ragdoll.simulating):
		return                                          # still handing over: the animation holds the body
	var pelvis: Vector3 = _bone(&"pelvis")
	if pelvis.distance_to(_looked_at) > LOOK_AGAIN_M and not _find_ground(pelvis):
		return                                          # nothing under it: it is still on its way down
	var height: float = normal.dot(pelvis - _ground)
	if _started <= 0.0 and height > tuning.settle_hips_near_m:
		return
	_started = minf(_started + delta / maxf(tuning.settle_ease_s, delta), 1.0)
	var k: float = smoothstep(0.0, 1.0, _started)
	hip = pelvis
	along = _leg_line(pelvis)
	if is_equal_approx(k, amount) and hip.distance_to(_written_hip) < WRITE_M and along.distance_to(_written_along) < 0.02 \
			and normal.is_equal_approx(_written_normal):
		return
	if amount <= 0.0:
		_dress()
	amount = k
	_written_hip = hip
	_written_along = along
	_written_normal = normal
	for mi: MeshInstance3D in meshes:
		if not is_instance_valid(mi):
			continue
		mi.set_instance_shader_parameter(PLANE, Vector4(normal.x, normal.y, normal.z, normal.dot(_ground)))
		mi.set_instance_shader_parameter(HIP, Vector4(hip.x, hip.y, hip.z, amount))
		mi.set_instance_shader_parameter(LEG, Vector4(along.x, along.y, along.z, tuning.settle_knee_m))


func _dress() -> void:
	for mi: MeshInstance3D in meshes:
		if not is_instance_valid(mi):
			continue
		mi.extra_cull_margin = maxf(mi.extra_cull_margin, tuning.settle_cull_margin_m)
		mi.set_instance_shader_parameter(SHAPE, Vector4(tuning.settle_cap_m, tuning.settle_ramp_from_m, tuning.settle_ramp_to_m, tuning.settle_widen))


func _find_ground(under: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(under + Vector3.UP * RAY_UP_M,
			under + Vector3.DOWN * RAY_DOWN_M, Layers.WORLD)
	var hit: Dictionary = _skeleton.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var n: Vector3 = hit["normal"]
	normal = n if n.y >= FLOOR_UP else Vector3.UP
	_ground = hit["position"]
	_looked_at = under
	return true


## Where a bone's head is, in the world: by its ragdoll body, or by the skeleton's pose.
func _bone(bone: StringName) -> Vector3:
	var pb: PhysicalBone3D = _ragdoll.body_of(bone) if _ragdoll != null else null
	if pb != null:
		return (pb.global_transform * pb.body_offset.affine_inverse()).origin
	return (_skeleton.global_transform * _skeleton.get_bone_global_pose(_skeleton.find_bone(bone))).origin


func _foot(side: String) -> Vector3:
	var calf: PhysicalBone3D = _ragdoll.body_of(StringName("calf_" + side)) if _ragdoll != null else null
	if calf != null:
		return calf.global_transform * ((calf.get_child(0) as CollisionShape3D).transform.origin * 2.0)
	return _bone(StringName("foot_" + side))


## Unit, level with the ground: from the hips towards the knees and feet.
func _leg_line(pelvis: Vector3) -> Vector3:
	var legs: Vector3 = (_bone(&"calf_l") + _bone(&"calf_r") + _foot("l") + _foot("r")) * 0.25 - pelvis
	legs = legs.slide(normal)
	if legs.length() < LEG_LEAST_M:
		legs = (pelvis - _bone(&"spine_03")).slide(normal)
	if legs.length() < 0.01:
		return along if along != Vector3.ZERO else normal.cross(Vector3.RIGHT).normalized()
	return legs.normalized()
