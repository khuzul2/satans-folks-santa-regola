extends TestCase
## The close-moment focus, the decision alone: which states bring it, the delay and the dwell, danger, how fast it comes and goes.

const DT: float = 1.0 / 60.0


func _t() -> FocusBlurTuning:
	return load(FocusBlurTuning.PATH) as FocusBlurTuning


func _facts(state: int, state_s: float = 10.0) -> FocusRules.Facts:
	var f: FocusRules.Facts = FocusRules.Facts.new()
	f.state = state
	f.state_s = state_s
	return f


func _looking(distance_m: float, seconds: float) -> FocusRules.Facts:
	var f: FocusRules.Facts = _facts(PlayerFsm.Id.FREE)
	f.person_m = distance_m
	f.person_s = seconds
	return f


func test_each_quiet_state_brings_it_after_the_delay() -> void:
	var t: FocusBlurTuning = _t()
	for state: int in FocusRules.QUIET_STATES:
		assert_false(FocusRules.decide(_facts(state, t.state_delay_s * 0.5), t).on, "early %s" % PlayerFsm.name_of(state))
		var focus: FocusRules.Focus = FocusRules.decide(_facts(state, t.state_delay_s), t)
		assert_true(focus.on, "on %s" % PlayerFsm.name_of(state))
		assert_almost(focus.distance_m, t.state_focus_m, 0.0001)
	assert_eq(FocusRules.QUIET_STATES.size(), 5)


func test_the_other_states_never_and_fast() -> void:
	var t: FocusBlurTuning = _t()
	for state: int in PlayerFsm.Id.values():
		if state == PlayerFsm.Id.FREE or FocusRules.QUIET_STATES.has(state):
			continue
		var f: FocusRules.Facts = _facts(state)
		f.person_m = 2.0
		f.person_s = 10.0
		var focus: FocusRules.Focus = FocusRules.decide(f, t)
		assert_false(focus.on, PlayerFsm.name_of(state))
		assert_true(focus.urgent, PlayerFsm.name_of(state))


func test_a_looked_at_person_after_the_dwell() -> void:
	var t: FocusBlurTuning = _t()
	assert_false(FocusRules.decide(_looking(2.6, t.person_dwell_s * 0.5), t).on)
	var focus: FocusRules.Focus = FocusRules.decide(_looking(2.6, t.person_dwell_s), t)
	assert_true(focus.on)
	assert_almost(focus.distance_m, 2.6, 0.0001)
	assert_false(FocusRules.decide(_facts(PlayerFsm.Id.FREE), t).on, "nobody there")


func test_a_talk_keeps_the_other_sharp() -> void:
	var f: FocusRules.Facts = _facts(PlayerFsm.Id.DIALOGUE)
	f.person_m = 3.1
	assert_almost(FocusRules.decide(f, _t()).distance_m, 3.1, 0.0001)


func test_danger_the_dream_and_low_stop_it_fast() -> void:
	var t: FocusBlurTuning = _t()
	for what: String in ["danger", "away", "allowed"]:
		for f: FocusRules.Facts in [_facts(PlayerFsm.Id.BANDAGE), _facts(PlayerFsm.Id.EXECUTE), _looking(2.0, 10.0)]:
			f.set(what, what != "allowed")
			var focus: FocusRules.Focus = FocusRules.decide(f, t)
			assert_false(focus.on, what)
			assert_true(focus.urgent, what)


func _seconds(from: float, focus: FocusRules.Focus) -> float:
	var t: FocusBlurTuning = _t()
	var amount: float = from
	var target: float = t.amount if focus.on else 0.0
	var frames: int = 0
	while not is_equal_approx(amount, target) and frames < 600:
		amount = FocusRules.step_amount(amount, focus, DT, t)
		frames += 1
	return frames * DT


func test_it_eases_in_out_and_off_fast_for_danger() -> void:
	var t: FocusBlurTuning = _t()
	var focus: FocusRules.Focus = FocusRules.Focus.new()
	focus.on = true
	assert_almost(_seconds(0.0, focus), t.ease_in_s, DT * 1.5)
	focus.on = false
	assert_almost(_seconds(t.amount, focus), t.ease_out_s, DT * 1.5)
	focus.urgent = true
	assert_almost(_seconds(t.amount, focus), t.ease_danger_s, DT * 1.5)
	assert_eq(FocusRules.step_amount(0.0, focus, DT, t), 0.0, "stays off")


func test_the_middle_of_the_view_and_the_range() -> void:
	var t: FocusBlurTuning = _t()
	var eye: Vector3 = Vector3(0.0, 1.62, 0.0)
	var level: Vector3 = Vector3(0.0, 0.0, -1.0)
	assert_almost(FocusRules.view_off_deg(eye, level, Vector3(0.0, 0.0, -2.0), 1.75, t.person_range_m), 0.0, 0.001, "ahead")
	var down: Vector3 = Vector3(0.0, -0.4, -1.0).normalized()
	assert_almost(FocusRules.view_off_deg(eye, down, Vector3(0.0, 0.0, -2.0), 1.75, t.person_range_m), 0.0, 0.001, "at the chest")
	assert_true(FocusRules.view_off_deg(eye, level, Vector3(1.5, 0.0, -1.5), 1.75, t.person_range_m) > t.person_view_deg, "aside")
	assert_true(FocusRules.view_off_deg(eye, level, Vector3(0.0, 0.0, 2.0), 1.75, t.person_range_m) > 90.0, "behind")
	assert_eq(FocusRules.view_off_deg(eye, level, Vector3(0.0, 0.0, -4.0), 1.75, t.person_range_m), INF, "far")


func test_the_focus_distance_keeps_the_whole_person_sharp() -> void:
	var t: FocusBlurTuning = _t()
	var eye: Vector3 = Vector3(0.0, 1.62, 0.0)
	var feet: Vector3 = Vector3(0.3, 0.0, -2.0)
	for pitch: float in [-0.7, -0.3, 0.0, 0.2]:
		var forward: Vector3 = Vector3(0.0, sin(pitch), -cos(pitch))
		var sharp: float = FocusRules.person_focus_m(eye, forward, feet, 1.75, t.person_margin_m)
		for h: float in [0.0, 0.9, 1.75]:
			assert_true(forward.dot(feet + Vector3.UP * h - eye) + t.person_margin_m * 0.5 < sharp, "depth %s %s" % [pitch, h])
