class_name TestCritterRules
extends TestCase
## The pure rules of the village's birds (CritterRules).


func test_hours_round_midnight() -> void:
	for hour: float in [18.5, 23.0, 0.0, 4.9]:
		assert_true(CritterRules.between(hour, 18.5, 5.0), "%.1f is night" % hour)
	for hour: float in [5.0, 12.0, 18.4]:
		assert_false(CritterRules.between(hour, 18.5, 5.0), "%.1f is day" % hour)


func test_never_two_at_one_perch() -> void:
	var claims: PackedVector3Array = PackedVector3Array([Vector3.ZERO, Vector3.INF, Vector3(2.0, 0.0, 0.0)])
	assert_false(CritterRules.has_room(Vector3(0.44, 0.0, 0.0), claims, 1, 0.45))
	assert_true(CritterRules.has_room(Vector3(0.46, 0.0, 0.0), claims, 1, 0.45))
	assert_true(CritterRules.has_room(Vector3(0.1, 0.0, 0.0), claims, 0, 0.45), "its own place")


func test_head_limits() -> void:
	var eye: Vector3 = Vector3(0.0, 8.0, 0.0)
	var behind_left: Vector2 = CritterRules.look_angles(eye, 0.0, Vector3(-1.0, 8.0, 3.0))
	assert_true(behind_left.x > deg_to_rad(100.0), "behind to the left is a turn to the left past 100: %.0f" % rad_to_deg(behind_left.x))
	var held: Vector2 = CritterRules.clamp_look(CritterRules.look_angles(eye, 0.0, Vector3(3.0, 1.6, 1.0)),
			deg_to_rad(100.0), deg_to_rad(40.0), deg_to_rad(30.0))
	assert_almost(rad_to_deg(held.x), -100.0, 0.01)
	assert_almost(rad_to_deg(held.y), -40.0, 0.01)
	assert_almost(CritterRules.look_angles(eye, 0.0, Vector3(0.0, 8.0, -4.0)).x, 0.0, 0.001, "ahead is -Z")


func test_a_scare_passes_on_over_several_ticks() -> void:
	var taken: PackedInt32Array = PackedInt32Array([-1, -1, -1, -1, -1])
	for i: int in range(taken.size()):
		taken[i] = CritterRules.scare_tick(100, 6, taken)
	for i: int in range(taken.size()):
		assert_eq(taken[i], 106 + i)


func test_landing_meets_the_perch() -> void:
	assert_almost(CritterRules.landing_left(0.0, 0.42, 1.5), 1.5)
	assert_almost(CritterRules.landing_left(0.42, 0.42, 1.5), 0.0)
	assert_almost(CritterRules.landing_left(0.6, 0.42, 1.5), 0.0)


func test_flight_heights_keep_over_the_need() -> void:
	var need: PackedFloat32Array = PackedFloat32Array()
	need.resize(60)
	need.fill(0.0)
	for i: int in range(25, 31):
		need[i] = 12.0
	var out: PackedFloat32Array = PackedFloat32Array()
	CritterRules.flight_heights(need, 1.0, 7.0, 0.5, 13.5, 0.8, 0.55, 2, 1.4, out)
	assert_almost(out[0], 1.0)
	assert_almost(out[59], 7.0)
	var steepest: float = 0.0
	for i: int in range(60):
		assert_true(out[i] >= need[i], "sample %d at %.2f under %.2f" % [i, out[i], need[i]])
		if i > 0:
			steepest = maxf(steepest, absf(out[i] - out[i - 1]))
	assert_true(steepest < 1.6, "no wall in the way: %.2f m in half a metre" % steepest)
