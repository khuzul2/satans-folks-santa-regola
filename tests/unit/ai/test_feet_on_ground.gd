extends TestCase
## FeetOnGround: on a slope both soles stand on the ground, the legs keep their length, and level ground changes nothing.

const DT: float = 1.0 / 60.0
const PARTS: Array[String] = ["thigh_", "calf_", "foot_"]
const HIPS_Y: float = 0.95
const ANKLE_Y: float = 0.08
const SLOPE: float = 0.3              # metres up for each metre to the body's right (+X)


## A CombatActor that is nothing but where it stands.
class Still extends CombatActor:
	func _ready() -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass


var _host: Still


func after_each() -> void:
	if is_instance_valid(_host):
		_host.free()


## Two straight legs with a slight bend forward (-Z) at the knee.
func _stander(ground: Callable) -> FeetOnGround:
	_host = Still.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_host)
	var sk: Skeleton3D = Skeleton3D.new()
	sk.add_bone("pelvis")
	sk.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3(0.0, HIPS_Y, 0.0)))
	for side: int in range(2):
		var x: float = -0.12 if side == 0 else 0.12
		var at: Array[Vector3] = [Vector3(x, 0.0, 0.0), Vector3(0.0, -0.43, -0.04), Vector3(0.0, ANKLE_Y - HIPS_Y + 0.43, 0.04)]
		for i: int in range(3):
			var bone: int = sk.add_bone(PARTS[i] + FeetOnGround.SIDES[side])
			sk.set_bone_parent(bone, 0 if i == 0 else bone - 1)
			sk.set_bone_rest(bone, Transform3D(Basis.IDENTITY, at[i]))
	sk.reset_bone_poses()
	_host.add_child(sk)
	_host.skeleton = sk
	var feet: FeetOnGround = FeetOnGround.mount(_host)
	feet.active = true
	feet.ground = ground
	return feet


static func _hill(at: Vector3, _sole: float) -> Vector4:
	var n: Vector3 = Vector3(-SLOPE, 1.0, 0.0).normalized()
	return Vector4(n.x, n.y, n.z, at.x * SLOPE)


static func _level(_at: Vector3, sole: float) -> Vector4:
	return Vector4(0.0, 1.0, 0.0, sole)


static func _ledge(at: Vector3, sole: float) -> Vector4:
	return Vector4(0.0, 1.0, 0.0, sole + (1.0 if at.x > 0.0 else -1.0))


## The clip poses the skeleton anew, then the feet are set, as in the game.
func _run(feet: FeetOnGround, seconds: float, crouch: float = 0.0) -> void:
	var sk: Skeleton3D = feet.get_skeleton()
	for i: int in range(roundi(seconds / DT)):
		sk.reset_bone_poses()
		if crouch > 0.0:
			sk.set_bone_pose_position(0, Vector3(0.0, HIPS_Y - crouch, 0.0))
		feet.stand(DT)
		feet.carry(DT)


func _at(bone: String) -> Vector3:
	return _host.skeleton.global_transform * _host.skeleton.get_bone_global_pose(_host.skeleton.find_bone(bone)).origin


func test_both_feet_stand_on_the_slope() -> void:
	_run(_stander(_hill), 2.0)
	for side: String in FeetOnGround.SIDES:
		var ankle: Vector3 = _at("foot_" + side)
		assert_almost(ankle.y, ankle.x * SLOPE + ANKLE_Y, 0.006, "%s: as high over the ground as on the level" % side)
		assert_almost(_at("thigh_" + side).distance_to(_at("calf_" + side)), Vector3(0.0, 0.43, 0.04).length(), 0.001, "%s: thigh" % side)
		assert_almost(_at("calf_" + side).distance_to(ankle), Vector3(0.0, HIPS_Y - 0.43 - ANKLE_Y, 0.04).length(), 0.001, "%s: shin" % side)
		assert_true(_at("calf_" + side).z < 0.0, "%s: the knee points forward" % side)
		var sole: Vector3 = _host.skeleton.get_bone_global_pose(_host.skeleton.find_bone("foot_" + side)).basis.y
		assert_almost(rad_to_deg(sole.angle_to(Vector3(-SLOPE, 1.0, 0.0))), 0.0, 1.0, "%s: the sole lies with the slope" % side)
	assert_true(_at("pelvis").y < HIPS_Y - 0.02, "the hips go down with the lower foot")


func test_a_long_skirt_is_spared() -> void:
	var feet: FeetOnGround = _stander(_hill)
	feet._long = true
	_run(feet, 2.0)
	var long: float = Vector3(0.12, HIPS_Y, 0.0).distance_to(Vector3(0.12, ANKLE_Y, 0.0))
	assert_true(_at("thigh_r").distance_to(_at("foot_r")) > long - feet.tuning.long_bends_m - 0.002, "the leg uphill hardly bends")
	assert_true(_at("foot_l").y < ANKLE_Y - 0.01, "the leg downhill still goes down")


func test_level_ground_changes_nothing() -> void:
	_run(_stander(_level), 0.5)
	for bone: int in range(_host.skeleton.get_bone_count()):
		assert_true(_host.skeleton.get_bone_pose(bone).is_equal_approx(_host.skeleton.get_bone_rest(bone)), _host.skeleton.get_bone_name(bone))


func test_a_clip_under_the_floor_is_raised() -> void:
	var feet: FeetOnGround = _stander(_level)
	_host.skeleton.set_bone_pose_position(0, Vector3(0.0, HIPS_Y - 0.045, 0.0))
	for i: int in range(120):
		_host.skeleton.set_bone_pose_position(0, Vector3(0.0, HIPS_Y - 0.045, 0.0))
		feet.stand(DT)
		feet.carry(DT)
	assert_almost(_at("foot_l").y, ANKLE_Y - feet.tuning.rise_from_m, 0.001, "the soles lie on the floor")
	assert_almost(_at("pelvis").y, HIPS_Y - feet.tuning.rise_from_m, 0.001, "the whole body goes up, no knee bends")


func test_a_body_let_go_comes_back_and_one_put_elsewhere_stays_there() -> void:
	var feet: FeetOnGround = _stander(_hill)
	_run(feet, 2.0)
	assert_true(_host.skeleton.position.y < -0.02, "down with the lower foot")
	feet.active = false
	feet._let_go()
	for i: int in range(60):
		feet.carry(DT)
	assert_almost(_host.skeleton.position.y, 0.0, 0.0001, "back in its place")
	feet.active = true
	_run(feet, 2.0)
	_host.skeleton.position.y = -0.5                   # the CombatActor lets it sink
	feet.active = false
	feet._let_go()
	for i: int in range(60):
		feet.carry(DT)
	assert_almost(_host.skeleton.position.y, -0.5, 0.0001, "nobody lifts what sinks")


func test_a_foot_that_hangs_is_set_down() -> void:
	var feet: FeetOnGround = _stander(_level)
	var sk: Skeleton3D = _host.skeleton
	var thigh: int = sk.find_bone("thigh_r")
	for i: int in range(120):
		sk.reset_bone_poses()
		sk.set_bone_pose_position(thigh, sk.get_bone_rest(thigh).origin + Vector3(0.0, 0.04, 0.0))
		feet.stand(DT)
		feet.carry(DT)
	assert_almost(_at("foot_r").y, ANKLE_Y, 0.012, "the foot that hung stands")
	assert_almost(_at("foot_l").y, ANKLE_Y, 0.006, "the other one still stands")


func test_a_ledge_is_no_slope() -> void:
	_run(_stander(_ledge), 1.0)
	assert_almost(_at("foot_l").y, ANKLE_Y, 0.001)
	assert_almost(_at("foot_r").y, ANKLE_Y, 0.001)


func test_who_sits_is_left_alone() -> void:
	var feet: FeetOnGround = _stander(_hill)
	_run(feet, 1.0, 0.5)
	assert_almost(feet.hips, 0.0, 0.001)
	assert_almost(_at("foot_r").y, ANKLE_Y - 0.5, 0.001)


func test_no_feet_without_legs() -> void:
	_host = Still.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_host)
	assert_null(FeetOnGround.mount(_host), "no skeleton")
	var sk: Skeleton3D = Skeleton3D.new()
	sk.add_bone("pelvis")
	_host.add_child(sk)
	_host.skeleton = sk
	assert_null(FeetOnGround.mount(_host), "no legs")
