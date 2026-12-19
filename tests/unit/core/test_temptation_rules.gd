class_name TestTemptationRules
extends TestCase
## GD 4 temptation check: 3 s, failure after 0.6 s outside the band (the band formula is in test_sin_rules).

var s: SinTuning = load("res://content/rules/sin.tres") as SinTuning


func _run(inside_from: int, inside_to: int) -> Vector2:
	var v: Vector2 = Vector2.ZERO
	for i: int in range(24):                                   # 24 steps of 0.125 s = 3 s, exact in binary
		v = TemptationRules.advance(v.x, v.y, 0.125, i >= inside_from and i < inside_to)
	return v


func test_pass_after_3_s_with_up_to_half_a_second_outside() -> void:
	var v: Vector2 = _run(4, 24)                               # 0.5 s outside in total
	assert_almost(v.x, 3.0)
	assert_almost(v.y, 0.5)
	assert_eq(TemptationRules.outcome(v.x, v.y, s), TemptationRules.Outcome.PASSED)


func test_2_5_s_outside_the_band_fails() -> void:
	var v: Vector2 = _run(0, 4)
	assert_almost(v.y, 2.5)
	assert_eq(TemptationRules.outcome(v.x, v.y, s), TemptationRules.Outcome.FAILED)


func test_fail_the_moment_total_outside_reaches_0_6() -> void:
	assert_eq(TemptationRules.outcome(1.0, 0.59, s), TemptationRules.Outcome.RUNNING)
	assert_eq(TemptationRules.outcome(1.0, 0.6, s), TemptationRules.Outcome.FAILED)


func test_outside_time_adds_up_across_separate_excursions() -> void:
	var v: Vector2 = Vector2.ZERO
	for inside: bool in [false, true, false, true, false]:
		v = TemptationRules.advance(v.x, v.y, 0.2, inside)
	assert_almost(v.y, 0.6, 0.0001)
	assert_eq(TemptationRules.outcome(v.x, v.y, s), TemptationRules.Outcome.FAILED)


func test_running_until_3_s() -> void:
	assert_eq(TemptationRules.outcome(2.99, 0.0, s), TemptationRules.Outcome.RUNNING)
	assert_eq(TemptationRules.outcome(3.0, 0.0, s), TemptationRules.Outcome.PASSED)
