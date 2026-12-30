extends TestCase
## Swinging cloth: the four sway shapes trail a walk, swing on at a stop, lag behind a turn and lean with the wind.

const DT: float = 1.0 / 60.0
const WALK_MPS: float = 1.4
const SHARE: float = 0.03
const OTHER_ORDER: Array[StringName] = [&"sway_right", &"sway_left", &"sway_fore", &"sway_back"]

var _nodes: Array[Node] = []


func after_each() -> void:
	for node: Node in _nodes:
		node.free()
	_nodes.clear()


func _bone(skeleton: Skeleton3D, bone: String, parent: String, at: Vector3) -> void:
	var i: int = skeleton.add_bone(bone)
	if not parent.is_empty():
		skeleton.set_bone_parent(i, skeleton.find_bone(parent))
	skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, at))


## A mesh of one triangle with a blend shape per name.
func _mesh(names: Array[StringName]) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	for n: StringName in names:
		mesh.add_blend_shape(n)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3.RIGHT, Vector3.UP])
	var shapes: Array[Array] = []
	for n: StringName in names:
		var shape: Array = []
		shape.resize(Mesh.ARRAY_MAX)
		shape[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
		shapes.append(shape)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, shapes)
	return mesh


func _host(names: Array[StringName] = ClothSway.NAMES) -> Node3D:
	var host: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(host)
	_nodes.append(host)
	var skeleton: Skeleton3D = Skeleton3D.new()
	skeleton.name = "Skeleton3D"
	_bone(skeleton, "pelvis", "", Vector3(0.0, 1.0, 0.0))
	_bone(skeleton, "spine_03", "pelvis", Vector3(0.0, 0.4, 0.0))
	skeleton.reset_bone_poses()
	host.add_child(skeleton)
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _mesh(names)
	body.skin = skeleton.create_skin_from_rest_transforms()
	skeleton.add_child(body)
	body.skeleton = NodePath("..")
	return host


func _body(host: Node3D) -> MeshInstance3D:
	return host.get_node("Skeleton3D/Body") as MeshInstance3D


func _weight(host: Node3D, shape: StringName) -> float:
	return _body(host).get_blend_shape_value(_body(host).find_blend_shape_by_name(shape))


## Runs `seconds` of a body moving at `velocity` and turning at `turn_rad_s`; returns the most each shape reached.
func _run(sway: ClothSway, host: Node3D, seconds: float, velocity: Vector3 = Vector3.ZERO, turn_rad_s: float = 0.0,
		wind: Vector3 = Vector3.ZERO, dt: float = DT) -> Dictionary[StringName, float]:
	var most: Dictionary[StringName, float] = {}
	for n: StringName in ClothSway.NAMES:
		most[n] = 0.0
	for i: int in range(roundi(seconds / dt)):
		host.position += velocity * dt
		host.rotate_y(turn_rad_s * dt)
		sway.step(dt, wind)
		for n: StringName in ClothSway.NAMES:
			most[n] = maxf(most[n], _weight(host, n))
	return most


## A body standing a moment, so that the sway knows where it is and that it is still. Its breeze begins at the same moment in
## every run, not after as many bodies as were made before: 2 of 200 such moments bring a lull in which the cloth swings back a hair.
func _standing(host: Node3D) -> ClothSway:
	var sway: ClothSway = ClothSway.mount(host, host)
	sway._time = 0.0
	_run(sway, host, 0.5)
	return sway


func _all_off(host: Node3D, why: String) -> void:
	for n: StringName in ClothSway.NAMES:
		assert_eq(_weight(host, n), 0.0, "%s: %s" % [why, n])


func test_mount_is_nothing_without_all_four_shapes() -> void:
	var lacking: Array[Array] = [[], [&"smile"], [&"sway_back", &"sway_fore", &"sway_left"]]
	for list: Array in lacking:
		var names: Array[StringName] = []
		names.assign(list)
		var host: Node3D = _host(names)
		assert_eq(ClothSway.mount(host, host), null, "nothing is mounted")
		assert_eq(host.get_child_count(), 1)
	assert_not_null(ClothSway.mount(_host(), _nodes[_nodes.size() - 1]), "a body with the shapes is watched")


func test_standing_still_without_wind_stays_at_rest() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var most: Dictionary[StringName, float] = _run(sway, host, 3.0)
	for n: StringName in ClothSway.NAMES:
		assert_eq(most[n], 0.0, "%s" % n)


func test_walking_trails_and_stopping_swings_over_and_dies_away() -> void:
	var tuning: ClothSwayTuning = ClothSwayTuning.load_default()
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var ahead: Vector3 = Vector3(0.0, 0.0, WALK_MPS)
	var walking: Dictionary[StringName, float] = _run(sway, host, 4.0, ahead)
	assert_almost(_weight(host, &"sway_back"), tuning.drag_per_mps * WALK_MPS, SHARE, "trailing")
	assert_eq(walking[&"sway_fore"], 0.0, "never ahead while walking on")
	assert_eq(walking[&"sway_left"] + walking[&"sway_right"], 0.0, "nothing sideways")
	var stopping: Dictionary[StringName, float] = _run(sway, host, 1.5)
	assert_true(stopping[&"sway_fore"] > 0.1, "swings on: %.3f" % stopping[&"sway_fore"])
	_run(sway, host, 3.0)
	_all_off(host, "dies away")
	print("[SWAY] walk: back up to %.2f, fore after the stop %.2f" % [walking[&"sway_back"], stopping[&"sway_fore"]])


func test_sideways_and_turning_use_the_side_shapes() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	_run(sway, host, 4.0, Vector3(WALK_MPS, 0.0, 0.0))          # toward the body's left
	assert_true(_weight(host, &"sway_right") > 0.2, "walking left, cloth to the right")
	assert_eq(_weight(host, &"sway_left") + _weight(host, &"sway_back") + _weight(host, &"sway_fore"), 0.0)
	_run(sway, host, 4.0)
	var turning: Dictionary[StringName, float] = _run(sway, host, 0.6, Vector3.ZERO, 3.0)      # to the body's left
	assert_true(turning[&"sway_left"] > 0.04, "turning left, cloth lags to the left: %.3f" % turning[&"sway_left"])
	assert_true(turning[&"sway_left"] > turning[&"sway_right"])
	_run(sway, host, 5.0)
	turning = _run(sway, host, 0.6, Vector3.ZERO, -3.0)
	assert_true(turning[&"sway_right"] > 0.04, "turning right: %.3f" % turning[&"sway_right"])
	assert_true(turning[&"sway_right"] > turning[&"sway_left"])


func test_the_frame_is_the_body_s_own_and_the_chest_s() -> void:
	var host: Node3D = _host()
	host.rotate_y(PI * 0.5)                                     # faces world +X
	var sway: ClothSway = _standing(host)
	_run(sway, host, 4.0, Vector3(WALK_MPS, 0.0, 0.0))
	assert_true(_weight(host, &"sway_back") > 0.2, "walking ahead, cloth behind")
	assert_eq(_weight(host, &"sway_left") + _weight(host, &"sway_right"), 0.0)


func test_wind_from_behind_leans_it_forward_but_not_in_a_building() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var wind: Vector3 = Vector3(0.0, 0.0, 0.77)                 # a storm's, blowing the way the body faces
	var most: Dictionary[StringName, float] = _run(sway, host, 12.0, Vector3.ZERO, 0.0, wind)
	assert_true(most[&"sway_fore"] > 0.15, "leans ahead: %.3f" % most[&"sway_fore"])
	assert_eq(most[&"sway_back"], 0.0)
	var house: InsideVolume = InsideVolume.new()
	house.size = Vector3(6.0, 6.0, 6.0)
	house.position = Vector3(0.0, 1.0, 0.0)
	(Engine.get_main_loop() as SceneTree).root.add_child(house)
	_nodes.append(house)
	_run(sway, host, 6.0, Vector3.ZERO, 0.0, wind)
	_all_off(host, "under a roof")


func test_a_teleport_or_a_gap_gives_no_kick() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	host.position += Vector3(0.0, 0.0, 30.0)
	sway.step(DT, Vector3.ZERO)
	_all_off(host, "teleport")
	var most: Dictionary[StringName, float] = _run(sway, host, 1.0)
	assert_eq(most[&"sway_back"] + most[&"sway_fore"], 0.0, "nor after it")
	_run(sway, host, 1.0, Vector3(0.0, 0.0, WALK_MPS))
	sway.step(1.0, Vector3.ZERO)
	_all_off(host, "after a gap")


func test_a_lying_body_has_no_swing_and_a_stooping_one_keeps_most() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var skeleton: Skeleton3D = host.get_node("Skeleton3D") as Skeleton3D
	var chest: int = skeleton.find_bone("spine_03")
	var wind: Vector3 = Vector3(0.0, 0.0, -0.8)
	sway._time = 0.0                       # the same gusts for both stances: else they depend on how many bodies came before
	_run(sway, host, 6.0, Vector3.ZERO, 0.0, wind)
	var upright: float = _weight(host, &"sway_back")
	skeleton.set_bone_pose_rotation(chest, Quaternion(Vector3.RIGHT, deg_to_rad(35.0)))
	sway._time = 0.0
	_run(sway, host, 6.0, Vector3.ZERO, 0.0, wind)
	assert_true(_weight(host, &"sway_back") > upright * 0.5, "stooping: %.3f of %.3f" % [_weight(host, &"sway_back"), upright])
	skeleton.set_bone_pose_rotation(chest, Quaternion(Vector3.RIGHT, deg_to_rad(85.0)))
	_run(sway, host, 0.2, Vector3.ZERO, 0.0, wind)
	_all_off(host, "bent flat")
	skeleton.set_bone_pose_rotation(chest, Quaternion.IDENTITY)
	skeleton.set_bone_pose_rotation(skeleton.find_bone("pelvis"), Quaternion(Vector3.BACK, deg_to_rad(90.0)))
	_run(sway, host, 2.0, Vector3(WALK_MPS, 0.0, 0.0), 0.0, wind)
	_all_off(host, "lying on the side")


func test_a_swap_carries_the_weights_and_a_mesh_without_the_shapes_stops_it() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	_run(sway, host, 3.0, Vector3(0.0, 0.0, WALK_MPS))
	var before: float = _weight(host, &"sway_back")
	_body(host).mesh = _mesh(OTHER_ORDER)                       # as a light mesh might order them
	_run(sway, host, DT, Vector3(0.0, 0.0, WALK_MPS))
	assert_almost(_weight(host, &"sway_back"), before, SHARE, "after the swap")
	assert_eq(_weight(host, &"sway_fore") + _weight(host, &"sway_left") + _weight(host, &"sway_right"), 0.0, "nothing left by index")
	_body(host).mesh = _mesh([])
	sway.step(DT, Vector3.ZERO)
	assert_true(sway.is_stopped(), "stopped for good")
	var skeleton: Skeleton3D = host.get_node("Skeleton3D") as Skeleton3D
	assert_eq(skeleton.skeleton_updated.get_connections().size(), 0, "not called again")


func test_beyond_the_last_ring_it_fades_out_and_rests() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	assert_eq(sway.frames_between(3.0), 1)
	assert_eq(sway.frames_between(10.0), 2)
	assert_eq(sway.frames_between(20.0), 4)
	assert_eq(sway.frames_between(30.0), 0)
	_run(sway, host, 2.0, Vector3(0.0, 0.0, WALK_MPS))
	var before: float = _weight(host, &"sway_back")
	sway.fade_out(DT)
	var on_the_way: float = _weight(host, &"sway_back")
	assert_true(on_the_way > 0.0 and on_the_way < before, "fading: %.3f of %.3f" % [on_the_way, before])
	sway.fade_out(1.0)
	_all_off(host, "far")
	host.position += Vector3(0.0, 0.0, 1.0)
	sway.step(DT, Vector3.ZERO)
	_all_off(host, "near again: at rest")


func test_wild_movement_at_15_fps_stays_in_range() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var worst: float = 0.0
	var on: int = 0
	for i: int in range(900):
		# a minute of jumps, spins and reversals, all short of a teleport
		var v: Vector3 = Vector3(sin(float(i) * 1.7), 0.0, cos(float(i) * 2.9)) * (25.0 if i % 7 < 3 else 6.0)
		host.position += v / 15.0
		host.rotate_y(sin(float(i) * 0.9) * 1.5)
		sway.step(1.0 / 15.0, Vector3(3.0, 0.0, -3.0))
		var now: int = 0
		for n: StringName in ClothSway.NAMES:
			var w: float = _weight(host, n)
			assert_true(not is_nan(w) and w >= 0.0 and w <= 1.0, "%s = %f" % [n, w])
			worst = maxf(worst, w)
			now += 1 if w > 0.0 else 0
		on = maxi(on, now)
	assert_true(on <= 2, "at most two shapes on: %d" % on)
	assert_true(worst > 0.7, "it did swing: %.3f" % worst)


func test_time_of_one_update() -> void:
	var host: Node3D = _host()
	var sway: ClothSway = _standing(host)
	var skeleton: Skeleton3D = host.get_node("Skeleton3D") as Skeleton3D
	var usec: int = 0
	const RUNS: int = 4000
	for i: int in range(RUNS):
		host.position.z += WALK_MPS * DT * (1.0 if i % 240 < 120 else -1.0)
		skeleton.get_bone_global_pose(1)
		var start: int = Time.get_ticks_usec()
		sway.step(DT, Vector3(0.2, 0.0, 0.3))
		usec += Time.get_ticks_usec() - start
	print("[SWAY] mean update %.1f us (walking in wind, no buildings)" % (float(usec) / RUNS))
