extends TestCase
## StagingRules (pure): the talk's push-in, the side and angle of its key light, the death view.

var t: StagingTuning = load(StagingTuning.PATH) as StagingTuning


func test_the_push_in_eases_and_ends_exactly_at_the_setting() -> void:
	var p: float = 0.0
	for i: int in range(120):
		p = StagingRules.step_push(p, true, 1.0 / 60.0, t)
	assert_almost(StagingRules.fov_factor(p, t), t.talk_fov_factor, 0.0001)
	assert_true(StagingRules.fov_factor(0.05, t) > 0.998, "starts softly")
	for i: int in range(31):
		p = StagingRules.step_push(p, false, 1.0 / 60.0, t)
	assert_eq(p, 0.0)
	assert_eq(StagingRules.fov_factor(p, t), 1.0)


func test_the_key_is_never_frontal_and_stands_on_the_lamps_side() -> void:
	var head: Vector3 = Vector3(0.0, 1.6, 0.0)
	var eye: Vector3 = Vector3(0.0, 1.65, 1.5)
	var front: Vector3 = (eye - head).normalized()
	for lamp: Vector3 in [Vector3.INF, Vector3(3.0, 2.0, 0.0), Vector3(-3.0, 2.0, 0.0), Vector3(0.0, 1.6, 5.0), Vector3(0.1, 0.0, -4.0)]:
		var d: Vector3 = StagingRules.key_direction(head, eye, lamp, t)
		var off: float = rad_to_deg(front.angle_to(d))
		assert_true(off >= 34.9 and off <= 60.1, "off axis %.1f for %s" % [off, lamp])
		assert_true(d.y > -0.2, "not from below for %s" % lamp)
	assert_true(StagingRules.key_direction(head, eye, Vector3(3.0, 2.0, 0.0), t).x > 0.3)
	assert_true(StagingRules.key_direction(head, eye, Vector3(-3.0, 2.0, 0.0), t).x < -0.3)
	assert_true(StagingRules.key_direction(head, eye, Vector3.INF, t).y > 0.4, "the moon stands high")


func test_darkness() -> void:
	assert_eq(StagingRules.key_darkness(0.0, false, false, t), 0.0)
	assert_eq(StagingRules.key_darkness(1.0, false, false, t), 1.0)
	assert_eq(StagingRules.key_darkness(0.0, true, false, t), t.key_indoor_day_share)
	assert_eq(StagingRules.key_darkness(0.0, false, true, t), 1.0)


func test_the_death_view_turns_no_further_than_its_limit() -> void:
	var eye: Vector3 = Vector3(0.0, 0.28, 0.0)
	var ahead: Vector2 = StagingRules.death_look(0.0, 0.0, eye, Vector3(-2.0, 1.2, -2.0), t)
	assert_almost(ahead.x, PI / 4.0, 0.001)
	assert_true(ahead.y > 0.2, "looks up at the chest")
	var behind: Vector2 = StagingRules.death_look(0.0, 0.0, eye, Vector3(0.2, 1.2, 3.0), t)
	assert_almost(absf(behind.x), deg_to_rad(t.death_turn_max_deg), 0.001)
	assert_eq(StagingRules.death_eye_height(1.0, 0.2, t), t.death_eye_m)
	assert_almost(StagingRules.death_eye_height(1.0, 1.1, t), 0.1 + t.death_eye_m, 0.0001)
