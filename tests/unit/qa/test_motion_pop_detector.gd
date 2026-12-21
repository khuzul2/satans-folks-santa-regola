extends TestCase
## AN-3: the pop detector passes a smooth track and fails the same track with a seeded one-frame teleport or a
## 30 degree one-frame twist.

const FRAMES: int = 90


func _smooth(det: MotionPopDetector, track_name: String, pop_at: int, pop_offset: Vector3, pop_twist_deg: float) -> void:
	for i: int in range(FRAMES):
		var t: float = float(i) / 60.0
		# an ease in and out over 1.5 s: 0.3 m swing with a peak speed of about 0.6 m/s, and a slow turn
		var s: float = 0.5 - 0.5 * cos(PI * t / 1.5)
		var pos: Vector3 = Vector3(0.3 * s, 1.2 + 0.05 * sin(TAU * t / 1.5), -0.4 * s)
		var rot: Basis = Basis(Vector3.UP, deg_to_rad(60.0 * s))
		if i == pop_at:
			pos += pop_offset
			rot = Basis(Vector3.UP, deg_to_rad(60.0 * s + pop_twist_deg))
		det.sample(track_name, Transform3D(rot, pos))


func test_smooth_track_passes() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	_smooth(det, "tip", -1, Vector3.ZERO, 0.0)
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	assert_eq(pops.size(), 0, "smooth track has no pop")


## A one-frame excursion of d metres costs 2 d hz of velocity at the way back: the smallest d the limit catches is limit / (2 hz).
func _teleport_for(factor: float) -> float:
	var rules: MotionRules = load(MotionPopDetector.RULES_PATH) as MotionRules
	return rules.pop_hand_mps / (2.0 * rules.sample_hz) * factor


func test_small_teleport_under_the_limit_passes() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	_smooth(det, "hand_r", 40, Vector3(_teleport_for(0.6), 0.0, 0.0), 0.0)
	assert_eq(det.scan().size(), 0, "a teleport of 60 percent of the catchable size passes")


func test_seeded_teleport_fails() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	_smooth(det, "hand_r", 40, Vector3(_teleport_for(1.6), 0.0, 0.0), 0.0)
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	assert_true(pops.size() >= 1, "one-frame teleport is caught")
	if not pops.is_empty():
		assert_eq(pops[0].kind, "speed")
		assert_true(pops[0].frame >= 40 and pops[0].frame <= 42, "reported at the frame: %d" % pops[0].frame)


func test_seeded_twist_fails() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	_smooth(det, "hand_r", 40, Vector3.ZERO, 30.0)
	var pops: Array[MotionPopDetector.Pop] = det.scan()
	var rot: int = 0
	for p: MotionPopDetector.Pop in pops:
		if p.kind == "rot":
			rot += 1
	assert_true(rot >= 1, "a 30 degree one-frame twist is caught")


func test_a_lasting_five_cm_step_is_caught_and_three_is_not() -> void:
	var rules: MotionRules = load(MotionPopDetector.RULES_PATH) as MotionRules
	var step_big: float = rules.pop_hand_mps / rules.sample_hz * 1.2
	var det: MotionPopDetector = MotionPopDetector.new()
	for i: int in range(60):
		det.sample("a", Transform3D(Basis.IDENTITY, Vector3(step_big if i >= 30 else 0.0, 0.0, 0.0)))
	assert_true(det.scan().size() >= 1, "a step of %.3f m" % step_big)
	det.clear()
	for i: int in range(60):
		det.sample("a", Transform3D(Basis.IDENTITY, Vector3(step_big * 0.5 if i >= 30 else 0.0, 0.0, 0.0)))
	assert_eq(det.scan().size(), 0, "half of it passes")


func test_percentile() -> void:
	var v: PackedFloat32Array = PackedFloat32Array([1.0, 2.0, 3.0, 4.0, 100.0])
	assert_almost(MotionPopDetector.percentile(v, 0.8), 4.0)
	assert_almost(MotionPopDetector.percentile(v, 1.0), 100.0)


## architecture.md 6.5 allows hands 2 to 4 cm: a 4 cm one-frame excursion of a hand is caught by the limits of the .tres.
func test_four_cm_hand_teleport_is_caught() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	_smooth(det, "hand_r", 40, Vector3(0.04, 0.0, 0.0), 0.0)
	assert_true(det.scan().size() >= 1, "4 cm one-frame teleport against the hand limit")


func test_the_tip_has_a_wider_limit_than_a_hand() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	var d: float = _teleport_for(1.6)
	_smooth(det, "tip", 40, Vector3(d, 0.0, 0.0), 0.0)
	assert_eq(det.scan().size(), 0, "the same teleport is under the tip's limit")
	assert_true(det.limits("tip").x > det.limits("hand").x)


func test_tracks_fall_into_classes() -> void:
	assert_eq(MotionPopDetector.class_of("camera"), "camera")
	assert_eq(MotionPopDetector.class_of("tip"), "tip")
	assert_eq(MotionPopDetector.class_of("hand_r"), "hand")
	assert_eq(MotionPopDetector.class_of("arm_l_lower"), "hand")
	assert_eq(MotionPopDetector.class_of("lantern"), "hand")
	assert_eq(MotionPopDetector.class_of("034_hand_r"), "hand")
	assert_eq(MotionPopDetector.class_of("033_lowerarm_r"), "hand")
	assert_eq(MotionPopDetector.class_of("042_middle_04_leaf_r"), "leaf")
	assert_eq(MotionPopDetector.class_of("030_thumb_02_l"), "leaf")
	assert_eq(MotionPopDetector.class_of("062_foot_r"), "foot")
	assert_eq(MotionPopDetector.class_of("064_ball_leaf_r"), "foot")
	assert_eq(MotionPopDetector.class_of("rd_foot_l"), "foot")
	assert_eq(MotionPopDetector.class_of("006_Head"), "bone")
	assert_eq(MotionPopDetector.class_of("rd_thigh_l"), "bone")


func test_a_lower_sample_rate_scales_the_limit() -> void:
	var det: MotionPopDetector = MotionPopDetector.new()
	var l60: float = det.limits("hand").x
	det.hz = 120.0
	assert_almost(det.limits("hand").x, l60 * 0.5, 0.0001)


func test_pinned_waiver_holds_within_ten_percent() -> void:
	var w: MotionWaivers = MotionWaivers.new("none", "res://does_not_exist.json")
	w.entries["case"] = "r"
	w.pins["case"] = {"track": "hand_r", "kind": "speed", "worst": 10.0, "tracks": 1}
	var pop: MotionPopDetector.Pop = MotionPopDetector.Pop.new()
	pop.track = "hand_r"
	pop.kind = "speed"
	pop.jump = 10.9
	var pops: Array[MotionPopDetector.Pop] = [pop]
	assert_eq(w.check_pin("case", pops), "", "within +10 percent")
	pop.jump = 11.5
	assert_ne(w.check_pin("case", pops), "", "grown by more than 10 percent")
	pop.jump = 10.0
	var other: MotionPopDetector.Pop = MotionPopDetector.Pop.new()
	other.track = "camera"
	other.kind = "speed"
	other.jump = 5.0
	pops.append(other)
	assert_ne(w.check_pin("case", pops), "", "another track pops")
