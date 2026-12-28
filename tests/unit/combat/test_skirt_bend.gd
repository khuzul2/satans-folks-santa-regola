extends TestCase
## The corrective shapes of a long skirt follow the legs: each table pose turns on its own shape, the rest pose none.

const LEG_M: float = 0.45
const SHARE: float = 0.02
## The shapes a villager's body has; no body has the whole table, which also holds the fighters' and the sister's.
const VILLAGE: PackedStringArray = ["stand", "walk_l", "walk_r", "run_l", "run_r", "sit", "kneel", "half", "stoop", "guard", "plant"]

var _hosts: Array[Node3D] = []


func after_each() -> void:
	for host: Node3D in _hosts:
		host.free()
	_hosts.clear()


func _bone(skeleton: Skeleton3D, bone: String, parent: String, at: Vector3) -> void:
	var i: int = skeleton.add_bone(bone)
	if not parent.is_empty():
		skeleton.set_bone_parent(i, skeleton.find_bone(parent))
	skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, at))


## A mesh of one triangle with a blend shape per name.
func _mesh(names: PackedStringArray) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for n: String in names:
		mesh.add_blend_shape(n)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var shapes: Array[Array] = []
	for n: String in names:
		var shape: Array = []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	return mesh


func _host(names: PackedStringArray) -> Node3D:
	var host: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	_hosts.append(host)
	var skeleton: Skeleton3D = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	_bone(skeleton, "pelvis", "", Vector3(0.0, 1.0, 0.0))
	for side: String in ["l", "r"]:
		_bone(skeleton, "thigh_" + side, "pelvis", Vector3(0.1 if side == "l" else -0.1, 0.0, 0.0))
		_bone(skeleton, "calf_" + side, "thigh_" + side, Vector3(0.0, -LEG_M, 0.0))
		_bone(skeleton, "foot_" + side, "calf_" + side, Vector3(0.0, -LEG_M, 0.0))
	skeleton.reset_bone_poses()
	host.add_child(skeleton)
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _mesh(names)
	body.skin = skeleton.create_skin_from_rest_transforms()
	skeleton.add_child(body)
	body.skeleton = NodePath("..")
	return host


## Poses the legs to the seven angles (degrees) of the table.
func _set_legs(host: Node3D, angles: PackedFloat32Array) -> void:
	var skeleton: Skeleton3D = host.get_node("Skeleton3D") as Skeleton3D
	var hips: Basis = Basis(Vector3.RIGHT, deg_to_rad(angles[4]))
	skeleton.set_bone_pose_rotation(skeleton.find_bone("pelvis"), hips.get_rotation_quaternion())
	for side: int in range(2):
		var forward: float = deg_to_rad(angles[side])
		var out: float = deg_to_rad(angles[5 + side]) * (1.0 if side == 0 else -1.0)
		var down: Vector3 = Vector3(sin(out), -cos(out) * cos(forward), cos(out) * sin(forward))
		var axis: Vector3 = down.cross(Vector3.FORWARD).normalized()
		var shin: Vector3 = down.rotated(axis, deg_to_rad(angles[2 + side]))
		var thigh: Quaternion = Quaternion(Vector3.DOWN, down)
		var suffix: String = "l" if side == 0 else "r"
		skeleton.set_bone_pose_rotation(skeleton.find_bone("thigh_" + suffix), thigh)
		skeleton.set_bone_pose_rotation(skeleton.find_bone("calf_" + suffix), Quaternion(Vector3.DOWN, thigh.inverse() * shin))


func _body(host: Node3D) -> MeshInstance3D:
	return host.get_node("Skeleton3D/Body") as MeshInstance3D


func _weight(host: Node3D, shape: String) -> float:
	return _body(host).get_blend_shape_value(_body(host).find_blend_shape_by_name(shape))


func _angles(tuning: SkirtBendTuning, pose: int, share: float = 1.0) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	for k: int in range(SkirtBendTuning.ANGLES):
		out.append(tuning.angles[pose * SkirtBendTuning.ANGLES + k] * share)
	return out


func _on(host: Node3D) -> int:
	var n: int = 0
	for i: int in range(_body(host).get_blend_shape_count()):
		if _body(host).get_blend_shape_value(i) > 0.0:
			n += 1
	return n


func test_each_table_pose_turns_on_its_own_shape_and_rest_none() -> void:
	var tuning: SkirtBendTuning = SkirtBendTuning.load_default()
	assert_eq(tuning.angles.size(), tuning.names.size() * SkirtBendTuning.ANGLES)
	var host: Node3D = _host(tuning.names)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	assert_not_null(bend, "a body with the shapes is watched")
	for pose: int in range(tuning.names.size()):
		_set_legs(host, _angles(tuning, pose))
		bend.bend(10.0)
		for other: String in tuning.names:
			var want: float = 1.0 if other == tuning.names[pose] else 0.0
			assert_almost(_weight(host, other), want, SHARE, "%s at pose %s" % [other, tuning.names[pose]])
	_set_legs(host, _angles(tuning, 0, 0.0))
	bend.bend(10.0)
	assert_eq(_on(host), 0, "rest pose")


func test_between_poses_and_at_most_four() -> void:
	var tuning: SkirtBendTuning = SkirtBendTuning.load_default()
	var host: Node3D = _host(VILLAGE)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	var sit: int = tuning.names.find("sit")
	_set_legs(host, _angles(tuning, sit, 0.5))
	bend.bend(10.0)
	var w: float = _weight(host, "sit")
	assert_true(w > 0.2 and w < 0.8, "halfway to sit: %.3f" % w)
	var most: int = 0
	for a: int in range(tuning.names.size()):
		for b: int in range(tuning.names.size()):
			var mixed: PackedFloat32Array = _angles(tuning, a, 0.5)
			var other: PackedFloat32Array = _angles(tuning, b, 0.5)
			for k: int in range(mixed.size()):
				mixed[k] += other[k]
			_set_legs(host, mixed)
			bend.bend(0.016)                         # following: old shapes still fading
			most = maxi(most, _on(host))
	assert_true(most <= SkirtBend.MOST_ON and most > 1, "shapes on at once: %d" % most)


func test_the_weights_follow_and_are_taken_over_after_a_gap() -> void:
	var tuning: SkirtBendTuning = SkirtBendTuning.load_default()
	var host: Node3D = _host(tuning.names)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	bend.bend(0.016)
	_set_legs(host, _angles(tuning, tuning.names.find("sit")))
	bend.bend(0.016)
	var w: float = _weight(host, "sit")
	assert_true(w > 0.1 and w < 0.5, "one frame on the way: %.3f" % w)
	bend.bend(tuning.gap_s + 0.1)
	assert_almost(_weight(host, "sit"), 1.0, SHARE, "after a gap")


func test_distance_sets_how_often() -> void:
	var host: Node3D = _host(SkirtBendTuning.load_default().names)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	assert_eq(bend.frames_between(3.0), 1)
	assert_eq(bend.frames_between(10.0), 2)
	assert_eq(bend.frames_between(20.0), 4)
	assert_eq(bend.frames_between(30.0), 0)


func test_a_mesh_without_the_shapes_gets_nothing() -> void:
	for names: PackedStringArray in [PackedStringArray(), PackedStringArray(["smile"])]:
		var host: Node3D = _host(names)
		assert_eq(SkirtBend.mount(host, host), null, "nothing is mounted")
		assert_eq(host.get_child_count(), 1)


func test_a_swap_keeps_the_weights_and_a_cut_mesh_stops_it() -> void:
	var tuning: SkirtBendTuning = SkirtBendTuning.load_default()
	var host: Node3D = _host(tuning.names)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	var kneel: int = tuning.names.find("kneel")
	_set_legs(host, _angles(tuning, kneel))
	bend.bend(10.0)
	var other: PackedStringArray = tuning.names.duplicate()
	other.reverse()                                  # as a light mesh might order them
	_body(host).mesh = _mesh(other)
	bend.bend(0.016)
	assert_almost(_weight(host, "kneel"), 1.0, SHARE, "after the swap")
	assert_eq(_on(host), 1, "and nothing left over by index")
	_body(host).mesh = _mesh(PackedStringArray())
	bend.bend(0.016)
	assert_true(bend.is_stopped(), "stopped for good")
	var skeleton: Skeleton3D = host.get_node("Skeleton3D") as Skeleton3D
	assert_eq(skeleton.skeleton_updated.get_connections().size(), 0, "not called again")
	_body(host).mesh = _mesh(tuning.names)
	bend.bend(10.0)
	assert_eq(_on(host), 0)


func test_time_of_one_update() -> void:
	var tuning: SkirtBendTuning = SkirtBendTuning.load_default()
	var host: Node3D = _host(tuning.names)
	var bend: SkirtBend = SkirtBend.mount(host, host)
	var usec: PackedInt32Array = PackedInt32Array()
	for i: int in range(1000):
		_set_legs(host, _angles(tuning, i % tuning.names.size(), 0.7))
		(host.get_node("Skeleton3D") as Skeleton3D).get_bone_global_pose(0)
		var start: int = Time.get_ticks_usec()
		bend.bend(0.016)
		usec.append(Time.get_ticks_usec() - start)
	usec.sort()
	print("[SKIRT] median update %d us (10 shapes)" % usec[usec.size() / 2])
