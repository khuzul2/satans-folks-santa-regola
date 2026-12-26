extends AiTestBase
## AN-6: a real enemy windup in the arena. The animator's time scale eases to nearly zero at the apex, stays there for
## enemy_hold_min_s or more, then jumps to at least the clip's natural speed; the playhead is at the clip's hit_start when
## the hit window opens (ACTIVE), exactly windup_s after the attack began.


func _windup_of(id: StringName, seed_value: int) -> void:
	await make_world(seed_value)
	var rules: MotionRules = load("res://content/moves/motion_rules.tres") as MotionRules
	var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0), true)
	a.brain.manner = null               # one plain windup: a manner may feint it away or hold its top longer (test_fight_manners)
	var t_wind: int = await wait_for(func() -> bool: return a.brain.state == Brain.S.WINDUP, 60 * 10)
	assert_true(t_wind >= 0, "%s winds up" % id)
	var speeds: Array[float] = []
	var guard: int = 0
	while a.brain.state == Brain.S.WINDUP and guard < 240:
		speeds.append(a.animator.speed)
		await tree.physics_frame
		guard += 1
	var plan: Brain.Plan = a.brain.plan
	assert_not_null(plan.profile, "%s: the windup has a profile" % id)
	assert_eq(a.brain.state, Brain.S.ACTIVE, "%s: the hit window opens" % id)
	assert_true(absf(float(speeds.size()) * DT - plan.windup) <= 2.0 * DT, "%s: windup %.3f s lasted %.3f s" % [id, plan.windup, float(speeds.size()) * DT])
	var head: float = a.animator.playhead()
	assert_true(absf(head - plan.hit_s) <= 0.08, "%s: the playhead is at %.3f s of clip when the window opens, hit_start is %.3f s" % [id, head, plan.hit_s])
	var peak_i: int = 0
	for i: int in range(speeds.size()):
		if speeds[i] > speeds[peak_i]:
			peak_i = i
	var slow: int = 0
	var longest: int = 0
	for i: int in range(peak_i, speeds.size()):
		slow = slow + 1 if speeds[i] < 0.2 else 0
		longest = maxi(longest, slow)
	assert_true(float(longest) * DT >= rules.enemy_hold_min_s - 2.0 * DT, "%s: held at the apex for %.3f s" % [id, float(longest) * DT])
	assert_true(speeds[peak_i] > 0.5, "%s: it eased in with a peak of %.2fx" % [id, speeds[peak_i]])
	assert_true(speeds[0] < speeds[peak_i] * 0.3, "%s: slow out of the guard (%.2fx)" % [id, speeds[0]])
	assert_true(speeds[speeds.size() - 1] >= 1.0 - 0.01, "%s: and struck at %.2fx of the clip" % [id, speeds[speeds.size() - 1]])


func test_a_watchman_holds_the_top_of_its_windup_and_strikes() -> void:
	await _windup_of(&"en_watchman", 3)


func test_a_brigand_holds_the_top_of_its_windup_and_strikes() -> void:
	await _windup_of(&"en_brigand", 4)


func test_a_struck_fodder_holds_the_top_of_its_windup_and_strikes() -> void:
	await _windup_of(&"en_struck", 5)
