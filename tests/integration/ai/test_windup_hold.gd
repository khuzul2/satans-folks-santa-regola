extends AiTestBase
## AN-6: a real enemy windup in the arena. The animator's time scale eases to nearly zero at the apex, stays there for
## enemy_hold_min_s or more, then jumps to at least the clip's natural speed; the hit window opens at windup_s.


func test_a_watchman_eases_into_the_top_of_its_windup_holds_and_strikes() -> void:
	await make_world(3)
	var rules: MotionRules = load("res://content/moves/motion_rules.tres") as MotionRules
	var a: CombatActor = spawn(&"en_watchman", Vector3(0.0, 0.05, -4.0), true)
	var t_wind: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 8)
	assert_true(t_wind >= 0, "it winds up")
	var speeds: Array[float] = []
	var guard: int = 0
	while a.brain.state == Brain.S.WINDUP and guard < 200:
		speeds.append(a.animator.speed)
		await tree.physics_frame
		guard += 1
	var plan: Brain.Plan = a.brain.plan
	assert_not_null(plan.profile, "the windup has a profile")
	var peak_i: int = 0
	for i: int in range(speeds.size()):
		if speeds[i] > speeds[peak_i]:
			peak_i = i
	var slow: int = 0
	var longest: int = 0
	for i: int in range(peak_i, speeds.size()):
		slow = slow + 1 if speeds[i] < 0.2 else 0
		longest = maxi(longest, slow)
	assert_true(float(longest) * DT >= rules.enemy_hold_min_s - 2.0 * DT, "held at the apex for %.3f s" % (float(longest) * DT))
	assert_true(speeds[peak_i] > 0.5, "it eased in with a peak of %.2fx" % speeds[peak_i])
	assert_true(speeds[0] < speeds[peak_i] * 0.3, "slow out of the guard (%.2fx)" % speeds[0])
	assert_true(speeds[speeds.size() - 1] >= 1.0 - 0.01, "and struck at %.2fx of the clip" % speeds[speeds.size() - 1])
	assert_true(float(speeds.size()) * DT >= rules.enemy_windup_min_s - 2.0 * DT, "the windup lasted %.2f s" % (float(speeds.size()) * DT))
