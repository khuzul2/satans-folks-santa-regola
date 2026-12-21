class_name ActorZones
extends RefCounted
## Builds the hit zones of an actor on its skeleton (architecture.md 6.1: capsules on bones, on the HURTBOX layer).
## Each zone is a BoneAttachment3D with a HitZone and a capsule laid along the bone toward its child. The numbers are
## the body plan of the humanoid library rig (65 bones) and of the wolf (51); radii are metres.

## {bone, child, part, radius}: child "" = a ball at the bone's origin (the head).

class Spec:
	var bone: String
	var child: String
	var part: Enums.BodyPart
	var radius: float
	var lift: float

	func _init(b: String, c: String, p: Enums.BodyPart, r: float, l: float = 0.0) -> void:
		bone = b
		child = c
		part = p
		radius = r
		lift = l


static func humanoid() -> Array[Spec]:
	var H: Enums.BodyPart = Enums.BodyPart.HEAD
	var T: Enums.BodyPart = Enums.BodyPart.TORSO
	var AL: Enums.BodyPart = Enums.BodyPart.ARM_L
	var AR: Enums.BodyPart = Enums.BodyPart.ARM_R
	var LL: Enums.BodyPart = Enums.BodyPart.LEG_L
	var LR: Enums.BodyPart = Enums.BodyPart.LEG_R
	var out: Array[Spec] = [
		Spec.new("Head", "", H, 0.15, 0.1), Spec.new("neck_01", "Head", H, 0.07),
		Spec.new("pelvis", "spine_01", T, 0.17), Spec.new("spine_01", "spine_03", T, 0.19), Spec.new("spine_03", "neck_01", T, 0.2),
		Spec.new("upperarm_l", "lowerarm_l", AL, 0.065), Spec.new("lowerarm_l", "hand_l", AL, 0.055),
		Spec.new("upperarm_r", "lowerarm_r", AR, 0.065), Spec.new("lowerarm_r", "hand_r", AR, 0.055),
		Spec.new("thigh_l", "calf_l", LL, 0.09), Spec.new("calf_l", "foot_l", LL, 0.065),
		Spec.new("thigh_r", "calf_r", LR, 0.09), Spec.new("calf_r", "foot_r", LR, 0.065),
	]
	return out


static func wolf() -> Array[Spec]:
	var H: Enums.BodyPart = Enums.BodyPart.HEAD
	var T: Enums.BodyPart = Enums.BodyPart.TORSO
	var LL: Enums.BodyPart = Enums.BodyPart.LEG_L
	var LR: Enums.BodyPart = Enums.BodyPart.LEG_R
	var out: Array[Spec] = [
		Spec.new("Head", "", H, 0.2), Spec.new("Neck1", "Head", T, 0.17),
		Spec.new("Body", "Torso", T, 0.32), Spec.new("Torso", "Neck1", T, 0.3),
		Spec.new("FrontUpperLeg.L", "FrontLowerLeg.L", LL, 0.11), Spec.new("FrontUpperLeg.R", "FrontLowerLeg.R", LR, 0.11),
		Spec.new("BackUpperLeg.L", "BackLowerLeg.L", LL, 0.12), Spec.new("BackUpperLeg.R", "BackLowerLeg.R", LR, 0.12),
	]
	return out


## Adds the zones under `skeleton`; `receiver` answers the blows. Returns the zones.
static func build(skeleton: Skeleton3D, plan: Array[Spec], receiver: Node) -> Array[HitZone]:
	var out: Array[HitZone] = []
	for entry: Spec in plan:
		var bone: int = skeleton.find_bone(entry.bone)
		if bone < 0:
			push_warning("ActorZones: no bone %s" % entry.bone)
			continue
		var radius: float = entry.radius
		var length: float = 0.0
		var axis: Vector3 = Vector3.UP
		if entry.child != "":
			var child: int = skeleton.find_bone(entry.child)
			if child >= 0:
				var offset: Vector3 = (skeleton.get_bone_global_rest(bone).affine_inverse() * skeleton.get_bone_global_rest(child)).origin
				length = offset.length()
				if length > 0.001:
					axis = offset / length
		var attach: ZoneMount = ZoneMount.new()
		attach.name = "Zone_%s" % entry.bone.replace(".", "_")
		attach.bone_name = entry.bone
		skeleton.add_child(attach)
		var zone: HitZone = HitZone.new()
		zone.part = entry.part
		zone.surface = &"flesh"
		zone.top_level = true                                    # the bone's skew must not reach the body (ZoneMount)
		attach.zone = zone
		var cap: CapsuleShape3D = CapsuleShape3D.new()
		cap.radius = radius
		cap.height = maxf(length + radius * 2.0, radius * 2.0 + 0.001)
		var shape: CollisionShape3D = CollisionShape3D.new()
		shape.shape = cap
		var rot: Basis = Basis(Quaternion(Vector3.UP, axis)) if axis.distance_to(Vector3.UP) > 0.001 else Basis.IDENTITY
		shape.transform = Transform3D(rot, axis * length * 0.5 + Vector3.UP * entry.lift)
		zone.add_child(shape)
		attach.add_child(zone)                                   # enters the tree top level and finished: no skewed moment
		zone.receiver_path = zone.get_path_to(receiver)
		attach.sync_zone()
		out.append(zone)
	return out


static func set_enabled(zones: Array[HitZone], enabled: bool) -> void:
	for z: HitZone in zones:
		if is_instance_valid(z):
			z.collision_layer = Layers.HURTBOX if enabled else 0
