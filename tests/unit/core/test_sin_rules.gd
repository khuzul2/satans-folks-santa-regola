class_name TestSinRules
extends TestCase
## GD 4: counters, Brink, rising-sin effects, murder stains, temptation band.

var t: SinTuning = load("res://content/rules/sin.tres") as SinTuning


func test_each_cede_adds_one_up_to_six() -> void:
	assert_eq(SinRules.add_cede(0, t), 1)
	assert_eq(SinRules.add_cede(5, t), 6)
	assert_eq(SinRules.add_cede(6, t), 6, "no counter above 6")


func test_brink_at_six_and_surrender() -> void:
	assert_false(SinRules.is_brink(5, t))
	assert_true(SinRules.is_brink(6, t))
	assert_false(SinRules.is_surrender(5, t))
	assert_true(SinRules.is_surrender(6, t), "ceding again at 6 is Surrender")


func test_trait_stages_2_3_5_6() -> void:
	assert_false(SinRules.temptation_possible_for_sin(1, t))
	assert_true(SinRules.temptation_possible_for_sin(2, t), "level 2: checks possible")
	assert_eq(SinRules.trait_stage(2, t), 0)
	assert_eq(SinRules.trait_stage(3, t), 1, "level 3: trait stage 1")
	assert_eq(SinRules.trait_stage(4, t), 1)
	assert_eq(SinRules.trait_stage(5, t), 2, "level 5: stage 2")
	assert_eq(SinRules.trait_stage(6, t), 2)
	assert_true(SinRules.is_brink(6, t), "level 6: the Brink")


func test_villager_murder_stains_once_per_cycle() -> void:
	assert_eq(SinRules.murder_ire_delta(0, false, false, t), 1)
	assert_eq(SinRules.murder_ire_delta(0, false, true, t), 0, "second murder of the cycle")
	assert_true(SinRules.murder_consumes_cycle_stain(false, false))
	assert_false(SinRules.murder_consumes_cycle_stain(false, true))


func test_child_murder_adds_two_at_once() -> void:
	assert_eq(SinRules.murder_ire_delta(0, true, false, t), 2)
	assert_eq(SinRules.murder_ire_delta(0, true, true, t), 2, "child ignores the once per cycle limit")
	assert_false(SinRules.murder_consumes_cycle_stain(true, false))


func test_deeds_never_push_ire_past_six() -> void:
	assert_eq(SinRules.murder_ire_delta(5, false, false, t), 1)
	assert_eq(SinRules.murder_ire_delta(6, false, false, t), 0)
	assert_eq(SinRules.murder_ire_delta(5, true, false, t), 1, "child at 5 gives only the last point")
	assert_eq(SinRules.murder_ire_delta(6, true, false, t), 0)


func test_band_width_best_and_worst() -> void:
	assert_almost(SinRules.band_width(2, 3, t), 0.60, 0.0001, "best")
	assert_almost(SinRules.band_width(6, 5, t), 0.18, 0.0001, "worst")


func test_band_width_formula_rows() -> void:
	assert_almost(SinRules.band_width(3, 3, t), 0.52, 0.0001)
	assert_almost(SinRules.band_width(2, 4, t), 0.55, 0.0001)
	assert_almost(SinRules.band_width(4, 4, t), 0.39, 0.0001)
	assert_almost(SinRules.band_width(5, 5, t), 0.26, 0.0001)


func test_band_width_is_clamped_to_its_limits() -> void:
	assert_almost(SinRules.band_width(0, 1, t), 0.60, 0.0001)
	assert_almost(SinRules.band_width(6, 9, t), 0.18, 0.0001)


func test_temptation_start_conditions() -> void:
	assert_true(SinRules.can_start_temptation(2, 3, 240.0, 0, false, t))
	assert_false(SinRules.can_start_temptation(1, 3, 999.0, 0, false, t), "sin below 2")
	assert_false(SinRules.can_start_temptation(2, 2, 999.0, 0, false, t), "Shadow below 3")
	assert_false(SinRules.can_start_temptation(6, 6, 999.0, 0, false, t), "none at Shadow 6")
	assert_false(SinRules.can_start_temptation(2, 3, 239.9, 0, false, t), "240 s cooldown")
	assert_false(SinRules.can_start_temptation(2, 3, 999.0, 3, false, t), "three per cycle")
	assert_true(SinRules.can_start_temptation(2, 3, 999.0, 2, false, t))
	assert_false(SinRules.can_start_temptation(2, 3, 999.0, 0, true, t), "dialogue, bandage, ritual: it waits")


func test_temptation_timing() -> void:
	assert_almost(t.temptation_duration_s, 3.0)
	assert_false(SinRules.temptation_failed(0.59, t))
	assert_true(SinRules.temptation_failed(0.6, t))
	assert_almost(t.hold_s, 0.4)


func test_numbers_of_the_four_sins() -> void:
	assert_almost(t.ire_duration_s, 12.0)
	assert_almost(t.ire_exhausted_s, 4.0)
	assert_almost(t.ire_slow_regen_s, 20.0)
	assert_almost(t.ire_trail_s, 60.0)
	assert_almost(t.avarice_duration_s, 20.0)
	assert_almost(t.pride_duration_s, 15.0)
	assert_almost(t.pride_notice_s, 120.0)
	assert_eq(t.obsessed_gossip_standing_hundredths, -25)
