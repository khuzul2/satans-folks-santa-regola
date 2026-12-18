class_name TestDetectionRules
extends TestCase
## GD 7: gain formula, light floor, stance, guilt table, zeal, cone, ranges, hearing, decay.

var t: DetectionTuning = load("res://content/rules/detection.tres") as DetectionTuning


func test_gain_formula_basic() -> void:
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 1.0, 1.0, 1.0, 1.0, t), 60.0)
	assert_almost(DetectionRules.gain_per_s(12.5, 25.0, 1.0, 1.0, 1.0, 1.0, t), 30.0)
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 0.5, 0.5, 1.0, 1.0, t), 15.0)
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 1.0, 1.0, 0.25, 1.0, t), 15.0)


func test_gain_clamps_0_to_200() -> void:
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 1.0, 1.5, 1.0, 3.0, t), 200.0, 0.0001, "270 clamps")
	assert_almost(DetectionRules.gain_per_s(25.0, 25.0, 1.0, 1.0, 1.0, 1.0, t), 0.0, 0.0001, "at the range")
	assert_almost(DetectionRules.gain_per_s(30.0, 25.0, 1.0, 1.0, 1.0, 1.0, t), 0.0, 0.0001, "beyond")
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 1.0, 1.0, 0.0, 1.0, t), 0.0, 0.0001, "no guilt")
	assert_almost(DetectionRules.gain_per_s(0.0, 25.0, 1.0, 1.0, 1.0, 3.4, t), 200.0, 0.0001, "just over the cap")


func test_light_floor_rows() -> void:
	assert_almost(DetectionRules.effective_light(0.0, 10.0, false, t), 0.15)
	assert_almost(DetectionRules.effective_light(0.0, 2.0, false, t), 0.5, 0.0001, "within 2 m")
	assert_almost(DetectionRules.effective_light(0.0, 2.1, false, t), 0.15)
	assert_almost(DetectionRules.effective_light(0.9, 1.0, false, t), 0.9)
	assert_almost(DetectionRules.effective_light(0.3, 30.0, false, t), 0.3)


func test_beasts_smell_you_within_18_m() -> void:
	assert_almost(DetectionRules.effective_light(0.0, 18.0, true, t), 1.0)
	assert_almost(DetectionRules.effective_light(0.0, 18.1, true, t), 0.15)


func test_lit_lantern_sets_light_to_at_least_08() -> void:
	assert_almost(DetectionRules.player_light(0.1, true, t), 0.8)
	assert_almost(DetectionRules.player_light(0.95, true, t), 0.95)
	assert_almost(DetectionRules.player_light(0.1, false, t), 0.1)


func test_stance_rows() -> void:
	assert_almost(DetectionRules.stance_factor(DetectionRules.Stance.STAND, t), 1.0)
	assert_almost(DetectionRules.stance_factor(DetectionRules.Stance.CROUCH, t), 0.5)
	assert_almost(DetectionRules.stance_factor(DetectionRules.Stance.SPRINT, t), 1.5)


func test_sight_ranges() -> void:
	assert_almost(DetectionRules.sight_range(false, 0.0, false, t), 25.0, 0.0001, "day")
	assert_almost(DetectionRules.sight_range(true, 0.0, false, t), 8.0, 0.0001, "night, dark")
	assert_almost(DetectionRules.sight_range(true, 1.0, false, t), 25.0, 0.0001, "night, full light")
	assert_almost(DetectionRules.sight_range(true, 0.5, false, t), 16.5)
	assert_almost(DetectionRules.sight_range(true, 0.0, true, t), 45.0, 0.0001, "lit lantern")


func test_guilt_high_rows() -> void:
	var flags: Array[int] = [DetectionRules.G_HOSTILE_OR_BEAST, DetectionRules.G_HUNTED, DetectionRules.G_TRESPASSING,
			DetectionRules.G_DRAWN_WEAPON_NIGHT, DetectionRules.G_BLOODY, DetectionRules.G_TRAIT_EXPOSED,
			DetectionRules.G_CURFEW_OUTDOORS]
	for f: int in flags:
		assert_almost(DetectionRules.guilt(f, 0, t), 1.0, 0.0001, "flag %d" % f)


func test_guilt_by_total_sin_on_holy_ground_or_before_church() -> void:
	var holy: int = DetectionRules.G_CONSECRATED
	var church: int = DetectionRules.G_CHURCH_PRESENT
	assert_almost(DetectionRules.guilt(holy, 12, t), 1.0)
	assert_almost(DetectionRules.guilt(church, 40, t), 1.0)
	assert_almost(DetectionRules.guilt(holy, 11, t), 0.25)
	assert_almost(DetectionRules.guilt(church, 6, t), 0.25)
	assert_almost(DetectionRules.guilt(holy, 5, t), 0.0)
	assert_almost(DetectionRules.guilt(0, 30, t), 0.0, 0.0001, "sin alone is not guilt away from the church")


func test_guilt_pride_hood_and_none() -> void:
	var church: int = DetectionRules.G_CHURCH_PRESENT
	assert_almost(DetectionRules.guilt(church | DetectionRules.G_PRIDE_RECENT, 0, t), 0.5)
	assert_almost(DetectionRules.guilt(DetectionRules.G_PRIDE_RECENT, 0, t), 0.0, 0.0001, "not before church people")
	assert_almost(DetectionRules.guilt(DetectionRules.G_HOOD_INDOORS, 0, t), 0.25)
	assert_almost(DetectionRules.guilt(0, 0, t), 0.0)


func test_guilt_takes_the_highest() -> void:
	var f: int = DetectionRules.G_HOOD_INDOORS | DetectionRules.G_BLOODY
	assert_almost(DetectionRules.guilt(f, 0, t), 1.0)
	f = DetectionRules.G_CHURCH_PRESENT | DetectionRules.G_PRIDE_RECENT | DetectionRules.G_HOOD_INDOORS
	assert_almost(DetectionRules.guilt(f, 6, t), 0.5, 0.0001, "0.5 beats 0.25")


func test_guilt_below_one_caps_suspicion_at_60() -> void:
	assert_almost(DetectionRules.suspicion_after_gain(0.0, 100.0, 1.0, 0.5, t), 60.0)
	assert_almost(DetectionRules.suspicion_after_gain(0.0, 100.0, 1.0, 0.25, t), 60.0)
	assert_almost(DetectionRules.suspicion_after_gain(0.0, 100.0, 1.0, 1.0, t), 100.0)
	assert_almost(DetectionRules.suspicion_after_gain(70.0, 10.0, 1.0, 0.25, t), 70.0, 0.0001, "never lowered by the cap")
	assert_almost(DetectionRules.suspicion_after_gain(90.0, 50.0, 1.0, 1.0, t), 100.0)


func test_zeal_rows() -> void:
	assert_almost(DetectionRules.zeal(false, 30, 3, true, t), 1.0, 0.0001, "ordinary observers")
	assert_almost(DetectionRules.zeal(true, 5, 0, false, t), 1.0)
	assert_almost(DetectionRules.zeal(true, 6, 0, false, t), 1.3)
	assert_almost(DetectionRules.zeal(true, 12, 2, false, t), 2.1)
	assert_almost(DetectionRules.zeal(true, 3, 1, false, t), 1.4, 0.0001, "an exposed trait alone")


func test_pride_doubles_zeal_at_any_sin() -> void:
	assert_almost(DetectionRules.zeal(true, 0, 0, true, t), 2.0)
	assert_almost(DetectionRules.zeal(true, 6, 0, true, t), 2.6)
	assert_almost(DetectionRules.zeal(false, 6, 0, true, t), 1.0)
	assert_almost(t.pride_window_s, 120.0)


func test_cone_widening() -> void:
	assert_almost(DetectionRules.cone_deg(true, 5, t), 110.0)
	assert_almost(DetectionRules.cone_deg(true, 6, t), 115.0)
	assert_almost(DetectionRules.cone_deg(true, 11, t), 140.0)
	assert_almost(DetectionRules.cone_deg(true, 17, t), 170.0)
	assert_almost(DetectionRules.cone_deg(true, 60, t), 170.0, 0.0001, "capped")
	assert_almost(DetectionRules.cone_deg(false, 60, t), 110.0, 0.0001, "ordinary observers")


func test_hearing_radii() -> void:
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.CROUCH, t), 2.0)
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.WALK, t), 6.0)
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.SPRINT, t), 14.0)
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.COMBAT, t), 25.0)
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.CRANK, t), 18.0)
	assert_almost(DetectionRules.hearing_radius(DetectionRules.NoiseKind.SCREAM, t), 40.0)


func test_walls_halve_hearing() -> void:
	assert_true(DetectionRules.is_heard(6.0, 6.0, false, t))
	assert_false(DetectionRules.is_heard(6.1, 6.0, false, t))
	assert_true(DetectionRules.is_heard(3.0, 6.0, true, t))
	assert_false(DetectionRules.is_heard(3.1, 6.0, true, t))


func test_heard_noise_lifts_suspicion_to_40() -> void:
	assert_almost(DetectionRules.suspicion_after_noise(0.0, t), 40.0)
	assert_almost(DetectionRules.suspicion_after_noise(75.0, t), 75.0)
	assert_true(DetectionRules.footsteps_alert(0.25, t))
	assert_false(DetectionRules.footsteps_alert(0.0, t), "footsteps only if guilt is above 0")


func test_animals_give_alarm_at_night() -> void:
	assert_almost(DetectionRules.animal_alarm_noise(true, 8.0, t), 25.0)
	assert_almost(DetectionRules.animal_alarm_noise(true, 8.1, t), 0.0)
	assert_almost(DetectionRules.animal_alarm_noise(false, 1.0, t), 0.0)


func test_decay() -> void:
	assert_almost(DetectionRules.suspicion_after_decay(50.0, 1.0, false, t), 40.0)
	assert_almost(DetectionRules.suspicion_after_decay(5.0, 1.0, false, t), 0.0)
	assert_almost(DetectionRules.suspicion_after_decay(30.0, 1.0, true, t), 25.0, 0.0001, "alerted patrol floor")
	assert_almost(DetectionRules.suspicion_after_decay(100.0, 20.0, true, t), 25.0)


func test_thresholds() -> void:
	assert_eq(DetectionRules.alert_state(39.9, t), Enums.Alert.CALM)
	assert_eq(DetectionRules.alert_state(40.0, t), Enums.Alert.INVESTIGATE)
	assert_eq(DetectionRules.alert_state(99.9, t), Enums.Alert.INVESTIGATE)
	assert_eq(DetectionRules.alert_state(100.0, t), Enums.Alert.ALERTED)


func test_trait_exposure() -> void:
	assert_true(DetectionRules.trait_exposed(3.0, 4.0, true, 0.35, false, t))
	assert_false(DetectionRules.trait_exposed(3.0, 4.0, true, 0.34, false, t), "too dark")
	assert_false(DetectionRules.trait_exposed(4.1, 4.0, true, 1.0, false, t), "too far")
	assert_false(DetectionRules.trait_exposed(3.0, 4.0, false, 1.0, false, t), "no line of sight")
	assert_false(DetectionRules.trait_exposed(3.0, 4.0, true, 1.0, true, t), "hidden by gloves, boots or hood")
