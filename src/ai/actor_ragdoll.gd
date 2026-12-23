class_name ActorRagdoll
extends RefCounted
## Death into a ragdoll (M2-08, architecture.md 6.5): PhysicalBone3D capsules on the main bones of the 65-bone library
## rig under a PhysicalBoneSimulator3D, built when the actor dies (so a live actor costs nothing), with cone and hinge
## joints. The fingers and feet follow their parents. The first impulse is the killing blow's direction.

class Spec:
	var bone: String
	var child: String
	var radius: float
	var joint: PhysicalBone3D.JointType
	var mass: float

	func _init(b: String, c: String, r: float, j: PhysicalBone3D.JointType, m: float) -> void:
		bone = b
		child = c
		radius = r
		joint = j
		mass = m


## Runs under the simulator while the hand-over lasts (MotionRules.fade_ragdoll_s): the animation's pose and the simulated one cross over
## (the simulator's influence 0 to 1) and the first push is given in slices by the same curve, so the bodies speed up instead of jerking.
class Handover extends Node:
	var ragdoll: ActorRagdoll
	var pushes: Dictionary[PhysicalBone3D, Vector3] = {}
	var seconds: float = 0.15
	var elapsed: float = 0.0
	var on_done: Callable

	func _physics_process(delta: float) -> void:
		var before: float = smoothstep(0.0, 1.0, elapsed / seconds)
		elapsed += delta
		var after: float = smoothstep(0.0, 1.0, minf(elapsed / seconds, 1.0))
		for pb: PhysicalBone3D in pushes:
			if is_instance_valid(pb):
				pb.apply_central_impulse(pushes[pb] * (after - before))
		ragdoll.simulator.influence = after
		if elapsed >= seconds:
			if on_done.is_valid():
				on_done.call()
			queue_free()


var bones: Array[PhysicalBone3D] = []
var simulator: PhysicalBoneSimulator3D
var active: bool = false


static func plan() -> Array[Spec]:
	var none: PhysicalBone3D.JointType = PhysicalBone3D.JOINT_TYPE_NONE
	var cone: PhysicalBone3D.JointType = PhysicalBone3D.JOINT_TYPE_CONE
	var hinge: PhysicalBone3D.JointType = PhysicalBone3D.JOINT_TYPE_HINGE
	var out: Array[Spec] = [
		Spec.new("pelvis", "spine_01", 0.15, none, 9.0),
		Spec.new("spine_01", "spine_03", 0.16, cone, 8.0),
		Spec.new("spine_03", "neck_01", 0.17, cone, 8.0),
		Spec.new("Head", "", 0.12, cone, 4.0),
		Spec.new("upperarm_l", "lowerarm_l", 0.055, cone, 2.0),
		Spec.new("lowerarm_l", "hand_l", 0.045, hinge, 1.5),
		Spec.new("upperarm_r", "lowerarm_r", 0.055, cone, 2.0),
		Spec.new("lowerarm_r", "hand_r", 0.045, hinge, 1.5),
		Spec.new("thigh_l", "calf_l", 0.08, cone, 5.0),
		Spec.new("calf_l", "foot_l", 0.06, hinge, 3.0),
		Spec.new("thigh_r", "calf_r", 0.08, cone, 5.0),
		Spec.new("calf_r", "foot_r", 0.06, hinge, 3.0),
	]
	return out


## Builds the bodies and starts the simulation. `push`: impulse (N s) given to the body hit.
## `handover_s` > 0: the simulation takes over from the animation over that long (see Handover); `on_done` is called when it has.
func start(skeleton: Skeleton3D, push: Vector3, at_bone: String = "spine_03", handover_s: float = 0.0, on_done: Callable = Callable(),
		only: PackedStringArray = PackedStringArray()) -> void:
	if active:
		return
	simulator = PhysicalBoneSimulator3D.new()
	simulator.name = "Ragdoll"
	skeleton.add_child(simulator)
	for entry: Spec in plan():
		var idx: int = skeleton.find_bone(entry.bone)
		if idx < 0 or (not only.is_empty() and not only.has(entry.bone)):
			continue
		var pb: PhysicalBone3D = PhysicalBone3D.new()
		pb.name = "Physical Bone %s" % entry.bone
		simulator.add_child(pb)
		pb.set(&"bone_name", entry.bone)
		pb.mass = entry.mass
		pb.collision_layer = Layers.DEBRIS
		pb.collision_mask = Layers.WORLD
		pb.friction = 0.9
		pb.linear_damp = 0.4
		pb.angular_damp = 1.2
		pb.joint_type = entry.joint
		var length: float = 0.0
		var axis: Vector3 = Vector3.UP
		if entry.child != "":
			var child: int = skeleton.find_bone(entry.child)
			if child >= 0:
				var offset: Vector3 = (skeleton.get_bone_global_rest(idx).affine_inverse() * skeleton.get_bone_global_rest(child)).origin
				length = offset.length()
				if length > 0.001:
					axis = offset / length
		var cap: CapsuleShape3D = CapsuleShape3D.new()
		cap.radius = entry.radius
		cap.height = maxf(length + entry.radius * 2.0, entry.radius * 2.0 + 0.001)
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = cap
		var rot: Basis = Basis(Quaternion(Vector3.UP, axis)) if axis.distance_to(Vector3.UP) > 0.001 else Basis.IDENTITY
		shape.transform = Transform3D(rot, axis * length * 0.5)
		pb.add_child(shape)
		bones.append(pb)
	simulator.physical_bones_start_simulation()
	active = true
	if handover_s > 0.0:
		simulator.influence = 0.0
		var h: Handover = Handover.new()
		h.name = "Handover"
		h.ragdoll = self
		h.seconds = handover_s
		h.on_done = on_done
		for pb: PhysicalBone3D in bones:
			var label: String = pb.get(&"bone_name")
			h.pushes[pb] = push if label == at_bone else push * 0.25
		simulator.add_child(h)
		return
	for pb: PhysicalBone3D in bones:
		var bone_label: String = pb.get(&"bone_name")
		pb.apply_central_impulse(push if bone_label == at_bone else push * 0.25)
