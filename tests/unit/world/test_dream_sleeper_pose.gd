extends TestCase
## The works of the drowned village (DreamSleeperPose, DreamSleeperWork, DreamSleeperTools): on a man's and on an old
## woman's body every hand stays within the arm's reach, and on the thing it works with; the working hands move, feet
## stay where they stand, the murdered stand dead still and follow with the head alone, no two at the same work go in
## step, and the first six works are what they always were.

const Act = DreamSleeperPose.Act
const Bone = DreamSleeperPose.Bone
const BODY: String = "res://assets/forged/characters/%s/%s.glb"
const MAN: String = "en_folk_lad"
const OLD_WOMAN: String = "en_folk_oldw"
const STEPS: int = 48
## How far the right hand goes at least within one round (metres).
const TRAVEL_M: Dictionary[DreamSleeperPose.Act, float] = {
	Act.HAUL: 0.4, Act.DIG: 0.5, Act.CHOP: 0.6, Act.WASH: 0.12, Act.SPIN: 0.15, Act.STIR: 0.1, Act.SCRAPE: 0.25, Act.SOW: 0.6,
	Act.OFFER: 0.12, Act.KNOCK: 0.5, Act.RING: 0.7,
}
## Right hand, left hand and the way the face looks, a second into it and at 2.05 s (turn 0.3, lift 0.5, over the bind
## pose of MAN), from before the whole-bodied works were there.
const AS_BEFORE: Dictionary[DreamSleeperPose.Act, Array] = {
	Act.HAMMER: [Vector3(-0.312884, 1.360767, 0.347277), Vector3(0.238405, 1.216865, 0.257705), Vector3(0.28278, -0.310895, 0.907403),
			Vector3(-0.370526, 1.54096, 0.281693), Vector3(0.238405, 1.225435, 0.257335), Vector3(0.284541, -0.294202, 0.912404)],
	Act.SWEEP: [Vector3(-0.026782, 1.072613, 0.176108), Vector3(0.276877, 1.201361, 0.21382), Vector3(0.43489, -0.356617, 0.826859),
			Vector3(-0.010405, 1.079903, 0.17741), Vector3(0.284573, 1.203768, 0.203041), Vector3(0.46942, -0.354815, 0.80855)],
	Act.SMOOTH: [Vector3(-0.280156, 1.061564, 0.321478), Vector3(0.256749, 1.18698, 0.237514), Vector3(0.347121, -0.378315, 0.858129),
			Vector3(-0.295153, 1.063639, 0.324657), Vector3(0.260732, 1.188132, 0.233036), Vector3(0.363568, -0.377931, 0.851462)],
	Act.PRAY: [Vector3(-0.099227, 1.302704, 0.234868), Vector3(0.099227, 1.302704, 0.234868), Vector3(0.287286, -0.274319, 0.917724),
			Vector3(-0.099227, 1.302704, 0.234868), Vector3(0.099227, 1.302704, 0.234868), Vector3(0.287286, -0.274319, 0.917724)],
	Act.GATHER: [Vector3(-0.205839, 0.974565, 0.114927), Vector3(0.238405, 1.153901, 0.251314), Vector3(0.264641, -0.435882, 0.860217),
			Vector3(-0.207207, 0.971463, 0.059631), Vector3(0.238405, 1.140614, 0.247731), Vector3(0.25943, -0.463229, 0.847417)],
	Act.KNEAD: [Vector3(-0.205919, 1.059947, 0.283608), Vector3(0.238405, 1.186739, 0.256708), Vector3(0.275319, -0.370005, 0.887297),
			Vector3(-0.212516, 1.115881, 0.233135), Vector3(0.238405, 1.21678, 0.257707), Vector3(0.282762, -0.311062, 0.907352)],
}

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		node.free()
	_made.clear()


## A body in its bind pose with the pose on it, driven by hand.
func _pose_on(body: String, act: DreamSleeperPose.Act) -> DreamSleeperPose:
	var model: Node = (load(BODY % [body, body]) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(model)
	_made.append(model)
	var pose: DreamSleeperPose = DreamSleeperPose.new()
	pose.act = act
	(model.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D).add_child(pose)
	return pose


func _sleeper(act: DreamSleeperPose.Act, who: StringName, body: String = MAN) -> DreamSleeper:
	var out: DreamSleeper = DreamSleeper.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(out)
	_made.append(out)
	var wear: VillageLooks.Look = VillageLooks.Look.new()
	wear.body = StringName(body)
	out.build(&"TEST", who, wear, act, 1, &"UI_PROMPT_TALK")
	return out


func _do(pose: DreamSleeperPose, time: float) -> void:
	pose.time = time
	pose._process_modification()


func _at(pose: DreamSleeperPose, bone: Bone) -> Transform3D:
	var sk: Skeleton3D = pose.get_skeleton()
	return sk.get_bone_global_pose(sk.find_bone(DreamSleeperPose.BONES[bone]))


func _whole() -> Array[DreamSleeperPose.Act]:
	var out: Array[DreamSleeperPose.Act] = []
	for i: int in range(Act.HAUL, Act.AWAKE + 1):
		out.append(i as DreamSleeperPose.Act)
	return out


func _name(act: DreamSleeperPose.Act) -> String:
	return str(Act.find_key(act))


func test_every_hand_stays_within_reach_and_every_bone_is_a_number() -> void:
	for body: String in [MAN, OLD_WOMAN]:
		var pose: DreamSleeperPose = _pose_on(body, Act.HAUL)
		var sk: Skeleton3D = pose.get_skeleton()
		var ground: float = sk.get_bone_global_rest(sk.find_bone("foot_l")).origin.y
		for act: DreamSleeperPose.Act in _whole():
			pose.act = act
			var round_s: float = DreamSleeperWork.PERIOD_S.get(act, 1.0)
			var feet: PackedVector3Array = []
			var too_far: float = 0.0
			var slid: float = 0.0
			var numbers: bool = true
			for i: int in range(STEPS):
				pose.turn = 0.75 * sin(float(i))
				pose.lift = float(i % 5) / 4.0
				_do(pose, round_s * float(i) / float(STEPS))
				for b: int in range(sk.get_bone_count()):
					numbers = numbers and sk.get_bone_global_pose(b).is_finite()
				too_far = maxf(too_far, pose.strain)
				for side: Array in [[Bone.UPPER_R, pose.hand_r], [Bone.UPPER_L, _at(pose, Bone.HAND_L).origin]]:
					var bone: Bone = side[0]
					var hand: Vector3 = side[1]
					var arm: float = _at(pose, bone).origin.distance_to(_at(pose, (bone + 1) as Bone).origin) \
							+ _at(pose, (bone + 1) as Bone).origin.distance_to(_at(pose, (bone + 2) as Bone).origin)
					assert_true(_at(pose, bone).origin.distance_to(hand) <= arm + 0.001, "%s %s: the hand is on its arm" % [body, _name(act)])
				var stand: PackedVector3Array = [_at(pose, Bone.FOOT_L).origin, _at(pose, Bone.FOOT_R).origin]
				if feet.is_empty():
					feet = stand
				slid = maxf(slid, maxf(stand[0].distance_to(feet[0]), stand[1].distance_to(feet[1])))
				assert_almost(stand[0].y, ground, 0.03, "%s %s: the left foot on the ground" % [body, _name(act)])
				assert_almost(stand[1].y, ground, 0.03, "%s %s: the right foot on the ground" % [body, _name(act)])
			assert_true(numbers, "%s %s: no bone is lost" % [body, _name(act)])
			assert_true(too_far <= 1.03, "%s %s: the arm is long enough (%.2f)" % [body, _name(act), too_far])
			assert_true(slid < 0.03, "%s %s: the feet stay (%.3f m)" % [body, _name(act), slid])


## As the game moves them: the clip under a work must not close the open hands again.
func test_open_hands_stay_open_when_time_goes_on() -> void:
	for act: DreamSleeperPose.Act in [Act.OFFER, Act.AWAKE, Act.SOW] as Array[DreamSleeperPose.Act]:
		var s: DreamSleeper = _sleeper(act, &"npc_baker")
		var finger: int = s.skeleton.find_bone("index_02_r")
		var open: Quaternion = s.skeleton.get_bone_pose_rotation(finger)
		for i: int in range(10):
			s.advance(0.1, 1.0, null)
		assert_true(open.angle_to(s.skeleton.get_bone_pose_rotation(finger)) < 0.02, _name(act))


func test_the_working_hand_moves_and_the_guard_hardly() -> void:
	var pose: DreamSleeperPose = _pose_on(MAN, Act.HAUL)
	for act: DreamSleeperPose.Act in _whole():
		if act == Act.AWAKE:
			continue
		pose.act = act
		var round_s: float = DreamSleeperWork.PERIOD_S.get(act, 1.0)
		var box: AABB = AABB()
		var candle: AABB = AABB()
		var last: Vector3 = Vector3.ZERO
		var jump: float = 0.0
		for i: int in range(STEPS * 4 + 1):
			_do(pose, round_s * float(i) / float(STEPS * 4))
			if i == 0:
				box = AABB(pose.hand_r, Vector3.ZERO)
				candle = AABB(pose.hand_l, Vector3.ZERO)
			else:
				jump = maxf(jump, pose.hand_r.distance_to(last) / (round_s / float(STEPS * 4)))
			box = box.expand(pose.hand_r)
			candle = candle.expand(pose.hand_l)
			last = pose.hand_r
		var travel: float = box.size.length()
		if act == Act.WATCH:
			assert_true(travel > 0.0005 and travel < 0.12, "WATCH hardly moves: %.3f m" % travel)
		else:
			var least: float = TRAVEL_M[act]
			assert_true(travel >= least, "%s: the hand goes %.2f m" % [_name(act), travel])
		assert_true(jump < 5.5, "%s: it never jumps (%.1f m/s)" % [_name(act), jump])
		assert_true(candle.size.length() < 0.35, "%s: the candle is kept still (%.2f m)" % [_name(act), candle.size.length()])
		# a round ends where the next begins
		var start: float = round_s * 1000.0
		_do(pose, start - 0.0005)
		var before: Vector3 = pose.hand_r
		_do(pose, start + 0.0005)
		assert_true(before.distance_to(pose.hand_r) < 0.01, "%s: the round closes" % _name(act))


func test_the_murdered_stand_still_and_follow_with_the_head() -> void:
	assert_eq(DreamSleeperPose.turn_max(Act.AWAKE), 1.2)
	assert_eq(DreamSleeperPose.turn_max(Act.DIG), DreamSleeperPose.TURN_MAX)
	for body: String in [MAN, OLD_WOMAN]:
		var pose: DreamSleeperPose = _pose_on(body, Act.AWAKE)
		_do(pose, 0.0)
		var sk: Skeleton3D = pose.get_skeleton()
		var first: Array[Transform3D] = []
		for b: int in range(sk.get_bone_count()):
			first.append(sk.get_bone_global_pose(b))
		var still: bool = true
		for i: int in range(1, 30):
			_do(pose, float(i) * 1.37)
			for b: int in range(sk.get_bone_count()):
				still = still and sk.get_bone_global_pose(b).is_equal_approx(first[b])
		assert_true(still, body + ": not a breath")
		for shoulder: Bone in [Bone.UPPER_R, Bone.UPPER_L]:
			var arm: Vector3 = _at(pose, (shoulder + 2) as Bone).origin - _at(pose, shoulder).origin
			assert_true(arm.angle_to(Vector3.DOWN) < 0.25, body + ": the arms hang")
		var ahead: Vector3 = _at(pose, Bone.HEAD).basis.z
		var chest: Vector3 = _at(pose, Bone.SPINE_3).basis.z
		var feet: Vector3 = _at(pose, Bone.FOOT_R).origin
		assert_true(absf(ahead.y) < 0.2, "the head is up")
		var knee: Vector3 = _at(pose, Bone.CALF_R).origin
		assert_true((_at(pose, Bone.THIGH_R).origin - knee).angle_to(knee - feet) < 0.35, body + ": upright, not on bent knees")
		for turn: float in [1.2, -1.2]:
			pose.turn = turn
			_do(pose, 50.0)
			var yaw: float = Vector2(ahead.z, ahead.x).angle_to(Vector2(_at(pose, Bone.HEAD).basis.z.z, _at(pose, Bone.HEAD).basis.z.x))
			assert_almost(yaw, turn, 0.05, body + ": the face is turned all the way")
			var helped: float = Vector2(chest.z, chest.x).angle_to(Vector2(_at(pose, Bone.SPINE_3).basis.z.z, _at(pose, Bone.SPINE_3).basis.z.x)) * signf(turn)
			assert_true(helped > 0.1 and helped < 0.5, body + ": the chest helps a little (%.2f)" % helped)
			assert_true(feet.distance_to(_at(pose, Bone.FOOT_R).origin) < 0.001, body + ": the feet do not")


func test_no_two_go_in_step() -> void:
	var one: DreamSleeperPose = _pose_on(MAN, Act.DIG)
	var other: DreamSleeperPose = _pose_on(MAN, Act.DIG)
	DreamSleeperTools.vary(one, &"npc_one")
	DreamSleeperTools.vary(other, &"npc_two")
	for pose: DreamSleeperPose in [one, other]:
		assert_true(absf(pose.pace - 1.0) <= DreamSleeperWork.PACE_SPREAD + 0.0001, "pace %.3f" % pose.pace)
	assert_true(absf(one.pace - other.pace) > 0.001, "each has a pace")
	var apart: float = 0.0
	for i: int in range(40):
		_do(one, float(i) * 0.5)
		_do(other, float(i) * 0.5)
		apart += one.hand_r.distance_to(other.hand_r) / 40.0
	assert_true(apart > 0.1, "two diggers side by side: their hands are %.2f m apart in the mean" % apart)
	# the same one twice is the same
	DreamSleeperTools.vary(other, &"npc_one")
	_do(one, 7.0)
	_do(other, 7.0)
	assert_true(one.hand_r.is_equal_approx(other.hand_r), "who they are decides it")


func test_the_first_works_are_as_they_were() -> void:
	var pose: DreamSleeperPose = _pose_on(MAN, Act.HAMMER)
	pose.turn = 0.3
	pose.lift = 0.5
	pose.phase = 11.0             # has no say in them
	pose.pace = 1.1
	for act: DreamSleeperPose.Act in AS_BEFORE:
		pose.act = act
		for i: int in range(2):
			pose.get_skeleton().reset_bone_poses()
			_do(pose, 1.0 if i == 0 else 2.05)
			var want: Array[Vector3] = []
			want.assign(AS_BEFORE[act].slice(i * 3, i * 3 + 3))
			assert_true(pose.hand_r.distance_to(want[0]) < 0.0001, "%s: right hand %s" % [_name(act), pose.hand_r])
			assert_true(pose.hand_l.distance_to(want[1]) < 0.0001, "%s: left hand %s" % [_name(act), pose.hand_l])
			assert_true(_at(pose, Bone.HEAD).basis.z.distance_to(want[2]) < 0.0001, "%s: the head" % _name(act))


func test_the_things_are_shared_and_in_the_hand() -> void:
	for act: DreamSleeperPose.Act in _whole():
		var one: DreamSleeper = _sleeper(act, &"npc_one")
		var other: DreamSleeper = _sleeper(act, &"npc_two", OLD_WOMAN)
		var things: Array[Node] = one.get_node("Tools").get_children()
		var same: Array[Node] = other.get_node("Tools").get_children()
		assert_eq(things.size(), same.size(), _name(act))
		assert_eq(things.is_empty(), act in [Act.KNOCK, Act.AWAKE], _name(act) + " has things")
		for i: int in range(things.size()):
			var thing: MeshInstance3D = things[i] as MeshInstance3D
			assert_true(thing.mesh != null and thing.mesh.get_surface_count() > 0, "%s: %s" % [_name(act), thing.name])
			assert_true(thing.mesh == (same[i] as MeshInstance3D).mesh, "%s: one %s for all" % [_name(act), thing.name])
			assert_eq(thing.layers, DreamPlace.RENDER_LAYER)
		for sleeper: DreamSleeper in [one, other]:
			for i: int in range(12):
				_do(sleeper.pose, float(i) * 0.7)
				# from the wrist to the middle of the fist (or to what lies on the palm)
				if not things.is_empty():
					var gap: float = sleeper.pose.tool.origin.distance_to(sleeper.pose.hand_r)
					assert_true(gap < (0.32 if act == Act.DIG else 0.14), "%s: the thing is %.2f m from the wrist" % [_name(act), gap])
				(sleeper.get_node("Tools") as DreamSleeperTools).follow()
