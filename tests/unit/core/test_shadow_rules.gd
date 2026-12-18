class_name TestShadowRules
extends TestCase
## GD 10 thresholds, slice thresholds, GD 11 Legacy start, GD 2 room break-in.

var t: ShadowTuning = load("res://content/rules/shadow.tres") as ShadowTuning
var s: ShadowTuning = load("res://content/rules/shadow_rules_slice.tres") as ShadowTuning


func test_thresholds_exactly() -> void:
	assert_eq(ShadowRules.level_for_points(0, t), 1)
	assert_eq(ShadowRules.level_for_points(9, t), 1)
	assert_eq(ShadowRules.level_for_points(10, t), 2)
	assert_eq(ShadowRules.level_for_points(24, t), 2)
	assert_eq(ShadowRules.level_for_points(25, t), 3)
	assert_eq(ShadowRules.level_for_points(44, t), 3)
	assert_eq(ShadowRules.level_for_points(45, t), 4)
	assert_eq(ShadowRules.level_for_points(62, t), 4)
	assert_eq(ShadowRules.level_for_points(63, t), 5)


func test_shadow_6_is_never_reached_by_points() -> void:
	assert_eq(ShadowRules.level_for_points(10000, t), 5)


func test_slice_thresholds_cap_at_3() -> void:
	assert_eq(ShadowRules.level_for_points(4, s), 1)
	assert_eq(ShadowRules.level_for_points(5, s), 2)
	assert_eq(ShadowRules.level_for_points(11, s), 2)
	assert_eq(ShadowRules.level_for_points(12, s), 3)
	assert_eq(ShadowRules.level_for_points(500, s), 3)


func test_slice_beats_one_and_two() -> void:
	# R1 +10 gives Shadow 2; a seen Ire execution (+9 with the murder) reaches Shadow 3.
	assert_eq(ShadowRules.level_for_points(10, s), 2)
	assert_eq(ShadowRules.level_for_points(10 + 9, s), 3)


func test_points_never_fall() -> void:
	assert_eq(ShadowRules.add_points(20, -5), 20)
	assert_eq(ShadowRules.add_points(20, 8), 28)


func test_points_for_level() -> void:
	assert_eq(ShadowRules.points_for_level(1, t), 0)
	assert_eq(ShadowRules.points_for_level(2, t), 10)
	assert_eq(ShadowRules.points_for_level(5, t), 63)


func test_restrained_investigator_reaches_shadow_5() -> void:
	# crypt 15 + six truths 48 = 63
	assert_eq(ShadowRules.level_for_points(15 + 6 * 8, t), 5)


func test_butcher_reaches_shadow_5() -> void:
	# R1-R5 = 10 + 4 x 6 = 34, murders 30: 64
	assert_eq(ShadowRules.level_for_points(34 + 30, t), 5)


func test_legacy_start_larger_of_persistent_and_half() -> void:
	assert_eq(ShadowRules.legacy_start_points(15, 20, t), 15)
	assert_eq(ShadowRules.legacy_start_points(15, 41, t), 20, "half rounds down")
	assert_eq(ShadowRules.legacy_start_points(0, 7, t), 3)
	assert_eq(ShadowRules.legacy_start_points(0, 0, t), 0)


func test_legacy_start_is_capped_at_44() -> void:
	assert_eq(ShadowRules.legacy_start_points(25 + 15 + 8 + 6 + 15, 10, t), 44)
	assert_eq(ShadowRules.legacy_start_points(0, 130, t), 44)
	assert_eq(ShadowRules.level_for_points(44, t), 3, "the cap is Shadow 3")


func test_legacy_persistent_points_from_deeds() -> void:
	var deeds: Array[DeedDef] = []
	for id: String in ["deed_crypt_opened", "deed_cave_unsealed", "deed_book_taken", "deed_relic_taken", "deed_miclet_woken"]:
		deeds.append(load("res://content/deeds/%s.tres" % id) as DeedDef)
	assert_eq(ShadowRules.persistent_points(deeds), 15 + 25 + 8 + 6 + 15)


func test_room_break_in_chances() -> void:
	assert_almost(ShadowRules.room_break_in_chance(2, false, t), 0.0)
	assert_almost(ShadowRules.room_break_in_chance(3, false, t), 0.15)
	assert_almost(ShadowRules.room_break_in_chance(4, false, t), 0.30)
	assert_almost(ShadowRules.room_break_in_chance(5, false, t), 0.50)
	assert_almost(ShadowRules.room_break_in_chance(3, true, t), 0.40)
	assert_almost(ShadowRules.room_break_in_chance(5, true, t), 0.75)
	assert_almost(t.room_break_in_after_s, 120.0)


func test_inquisition_numbers() -> void:
	assert_eq(ShadowRules.inquisitor_pairs(false, t), 3)
	assert_eq(ShadowRules.inquisitor_pairs(true, t), 4)
	assert_eq(ShadowRules.inquisitor_arrival_delay_days(true, t), 1)
	assert_eq(ShadowRules.inquisitor_arrival_delay_days(false, t), 0)
	assert_false(ShadowRules.curfew_active(3, t))
	assert_true(ShadowRules.curfew_active(4, t))
	assert_eq(t.priest_letter_shadow, 3)
