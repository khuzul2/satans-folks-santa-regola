extends TestCase
## CR-4: the hands at the bench and at the rite hold their things (tools/forge/craft/grips.py): every pose is in the table for both hands, the hand comes
## where its frame is asked for, its skin is on the thing and not in it. The skin is posed here as the game poses it.

const TINY_M: float = 0.0035                      # the skin gives so much where it presses
const REACH_M: float = 0.004                      # the skin of a holding finger is no farther off than this
## Pose: radius of what it holds round the frame's own Y (0: nothing round), how much of that Y counts, the parts that must touch it (a thumb that lies over
## the fingers does not).
const HELD: Dictionary[StringName, Array] = {
	&"pestle": [0.0114, 0.040, ["index", "middle", "ring", "thumb"]],
	&"pan_handle": [0.0118, 0.035, ["index", "middle", "ring", "hand"]],
	&"vial_hold": [0.0184, 0.012, ["middle"]],
	&"pinch": [0.0016, 0.030, ["index", "middle", "thumb"]],
	&"cup_flame": [0.0430, 0.050, ["index", "middle", "ring"]],
	&"pull": [0.0126, 0.045, ["index", "middle", "ring", "hand"]],
}
const FREE: Array[StringName] = [&"dig", &"mortar_hold"]

var _arms: FpArms


func before_each() -> void:
	_arms = FpArms.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_arms)
	_arms.setup(load(FpRig.FEEL_PATH) as CombatFeel)


func after_each() -> void:
	_arms.queue_free()


func test_every_pose_is_there_for_both_hands() -> void:
	for pose: StringName in HELD.keys() + FREE:
		for s: StringName in FpArms.SIDES:
			assert_not_null(FpPoseTable.get_pose(pose, s), "%s %s" % [pose, s])


func test_the_skin_is_on_the_thing_and_not_in_it() -> void:
	for pose: StringName in HELD:
		var radius: float = HELD[pose][0]
		var half: float = HELD[pose][1]
		var touching: Array = HELD[pose][2]
		for s: StringName in FpArms.SIDES:
			var out: float = 1.0 if s == &"r" else -1.0
			var frame: Transform3D = _frame(Vector3(0.10 * out, -0.18, -0.42), Vector3(-0.1 * out, 1.0, -0.2), Vector3(out, 0.1, 0.4))
			_arms.set_pose(s, pose)
			_arms.advance(5.0)
			var side: FpArms.ArmSide = _arms.aim_frame(s, frame, _arms.wrist_pole(s, frame, Vector3(0.3 * out, -0.92, 0.25)))
			assert_true(side.grip_gap < 0.001, "%s %s is reached" % [pose, s])
			var near: Dictionary[String, float] = _nearest(String(s), frame.affine_inverse(), half)
			for part: String in near:
				assert_true(near[part] > radius - TINY_M, "%s %s: %s is %.1f mm in it" % [pose, s, part, (radius - near[part]) * 1000.0])
			for part: String in touching:
				var off: float = (near[part] if near.has(part) else 1.0) - radius
				assert_true(off < REACH_M, "%s %s: %s is %.1f mm off it" % [pose, s, part, off * 1000.0])


func test_the_marks_of_the_things_are_where_the_poses_were_fitted() -> void:
	var pan: Node3D = _spawn("brew_pan")
	var handle: Node3D = pan.get_node("Handle") as Node3D
	var to_pan: Vector3 = -Vector3(handle.position.x, 0.0, handle.position.z).normalized()
	assert_true(handle.basis.y.dot(to_pan) > 0.98, "the thumb is towards the pan")
	assert_true(to_pan.dot(Vector3(-0.866, 0.0, -0.5)) > 0.98, "the handle comes out to the right hand, 60 degrees from the front")
	assert_true((pan.get_node("Lip") as Node3D).position.normalized().dot(Vector3.LEFT) > 0.7, "and the lip looks to the left")
	pan.free()
	var root: Node3D = _spawn("mandrake_root")
	assert_true((root.get_node("Grip") as Node3D).basis.y.dot(Vector3.FORWARD) > 0.98, "the thumb is away from his crown")
	root.free()
	var mortar: Node3D = _spawn("mortar")
	assert_true((mortar.get_node("Hold") as Node3D).basis.z.dot(Vector3.LEFT) > 0.98, "the back of the other hand is away from the bowl")
	mortar.free()


func _spawn(thing: String) -> Node3D:
	return (load("res://scenes/props/craft/%s.tscn" % thing) as PackedScene).instantiate() as Node3D


func _frame(at: Vector3, along: Vector3, back: Vector3) -> Transform3D:
	var y: Vector3 = along.normalized()
	var z: Vector3 = (back - y * back.dot(y)).normalized()
	return Transform3D(Basis(y.cross(z), y, z), at)


## Finger (or "hand") of side `side` -> how near its skin comes to the Y axis of the frame behind `inv`, within `half` of its origin.
func _nearest(side: String, inv: Transform3D, half: float) -> Dictionary[String, float]:
	var skeleton: Skeleton3D = _arms.skeleton
	var skin: Skin = _arms.mesh.skin
	var arrays: Array = _arms.mesh.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = roundi(float(bones.size()) / float(points.size()))
	var turns: Array[Transform3D] = []
	var parts: PackedStringArray = PackedStringArray()
	for slot: int in range(skin.get_bind_count()):
		var bone: int = skin.get_bind_bone(slot)
		if bone < 0:
			bone = skeleton.find_bone(skin.get_bind_name(slot))
		turns.append(inv * skeleton.global_transform * skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(slot))
		var bone_name: String = skeleton.get_bone_name(bone)
		var part: String = bone_name.get_slice("_", 0)
		parts.append(("hand" if part == "palm" else part) if bone_name.ends_with("_" + side) and not part in ["upperarm", "lowerarm", "clavicle"] else "")
	var out: Dictionary[String, float] = {}
	for i: int in range(points.size()):
		var at: Vector3 = Vector3.ZERO
		var most: float = 0.0
		var lead: String = ""
		for k: int in range(per):
			var w: float = weights[i * per + k]
			if w <= 0.0:
				continue
			var slot: int = bones[i * per + k]
			at += turns[slot] * points[i] * w
			if w > most:
				most = w
				lead = parts[slot]
		if lead == "" or absf(at.y) > half:
			continue
		var far: float = Vector2(at.x, at.z).length()
		out[lead] = minf(out[lead], far) if out.has(lead) else far
	return out
