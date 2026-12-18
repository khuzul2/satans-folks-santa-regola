class_name TestClockRules
extends TestCase
## GD 2: the piecewise clock, bells, new day, dialogue speed.

var t: ClockTuning = load("res://content/rules/clock.tres") as ClockTuning


func test_tuning_file_values() -> void:
	assert_almost(t.cycle_real_s, 1200.0)
	assert_almost(t.dawn_real_s + t.day_real_s + t.dusk_real_s + t.night_real_s, 1200.0)
	assert_almost(t.dialogue_time_scale, 0.25)


func test_phase_rows() -> void:
	assert_eq(ClockRules.phase_for_hour(5.0, t), Enums.Phase.DAWN)
	assert_eq(ClockRules.phase_for_hour(6.99, t), Enums.Phase.DAWN)
	assert_eq(ClockRules.phase_for_hour(7.0, t), Enums.Phase.DAY)
	assert_eq(ClockRules.phase_for_hour(17.99, t), Enums.Phase.DAY)
	assert_eq(ClockRules.phase_for_hour(18.0, t), Enums.Phase.DUSK)
	assert_eq(ClockRules.phase_for_hour(19.99, t), Enums.Phase.DUSK)
	assert_eq(ClockRules.phase_for_hour(20.0, t), Enums.Phase.NIGHT)
	assert_eq(ClockRules.phase_for_hour(0.0, t), Enums.Phase.NIGHT)
	assert_eq(ClockRules.phase_for_hour(4.99, t), Enums.Phase.NIGHT)


func test_hour_length_per_phase() -> void:
	assert_almost(ClockRules.hour_length_s(Enums.Phase.DAWN, t), 30.0)
	assert_almost(ClockRules.hour_length_s(Enums.Phase.DAY, t), 54.5454, 0.001)
	assert_almost(ClockRules.hour_length_s(Enums.Phase.DUSK, t), 45.0)
	assert_almost(ClockRules.hour_length_s(Enums.Phase.NIGHT, t), 50.0)


func test_seconds_at_phase_boundaries() -> void:
	assert_almost(ClockRules.seconds_of_hour(5.0, t), 0.0)
	assert_almost(ClockRules.seconds_of_hour(7.0, t), 60.0)
	assert_almost(ClockRules.seconds_of_hour(18.0, t), 660.0)
	assert_almost(ClockRules.seconds_of_hour(20.0, t), 750.0)
	assert_almost(ClockRules.seconds_of_hour(0.0, t), 950.0)
	assert_almost(ClockRules.seconds_of_hour(4.999, t), 1200.0, 0.1)


func test_round_trip_hour_seconds() -> void:
	for h: float in [5.0, 6.5, 7.0, 12.25, 18.0, 19.0, 20.0, 23.5, 0.0, 3.0, 4.5]:
		var back: float = ClockRules.hour_of_seconds(ClockRules.seconds_of_hour(h, t), t)
		assert_almost(back, h, 0.0001, "hour %s" % h)


func test_start_of_game_is_18_30_on_day_0() -> void:
	var abs_s: float = ClockRules.absolute_seconds(t.start_day, t.start_hour, t)
	assert_almost(abs_s, 660.0 + 0.5 * 45.0)
	assert_eq(ClockRules.day_of(abs_s, t), 0)


func test_day_rolls_over_at_five_not_midnight() -> void:
	var at_midnight: float = ClockRules.absolute_seconds(0, 0.0, t)
	var before_five: float = at_midnight + 249.0
	assert_false(ClockRules.day_rolled(at_midnight - 1.0, at_midnight + 1.0, t), "midnight is not a new day")
	assert_true(ClockRules.day_rolled(before_five, 1200.0 + 1.0, t), "05:00 is")
	assert_eq(ClockRules.day_of(1199.9, t), 0)
	assert_eq(ClockRules.day_of(1200.0, t), 1)


func test_bells_and_their_hours() -> void:
	assert_almost(ClockRules.bell_hour(Enums.Bell.PRIME, t), 7.0)
	assert_almost(ClockRules.bell_hour(Enums.Bell.MASS, t), 8.0)
	assert_almost(ClockRules.bell_hour(Enums.Bell.SEXT, t), 12.0)
	assert_almost(ClockRules.bell_hour(Enums.Bell.VESPERS, t), 18.0)
	assert_almost(ClockRules.bell_hour(Enums.Bell.COMPLINE, t), 20.0)
	assert_almost(ClockRules.bell_hour(Enums.Bell.MIDNIGHT, t), 0.0)


func test_bells_crossed_in_order_over_a_whole_cycle() -> void:
	var bells: Array[int] = ClockRules.bells_crossed(0.0, 1200.0, t)
	assert_eq(bells.size(), 6)
	var want: Array[int] = [Enums.Bell.PRIME, Enums.Bell.MASS, Enums.Bell.SEXT, Enums.Bell.VESPERS,
			Enums.Bell.COMPLINE, Enums.Bell.MIDNIGHT]
	assert_eq(bells, want)


func test_bell_is_in_half_open_interval() -> void:
	var prime_s: float = ClockRules.seconds_of_hour(7.0, t)
	assert_eq(ClockRules.bells_crossed(prime_s - 1.0, prime_s, t).size(), 1, "reached exactly")
	assert_eq(ClockRules.bells_crossed(prime_s, prime_s + 1.0, t).size(), 0, "already rung")
	assert_eq(ClockRules.bells_crossed(10.0, 10.0, t).size(), 0)


func test_bells_across_days() -> void:
	var bells: Array[int] = ClockRules.bells_crossed(900.0, 1200.0 + 70.0, t)
	var want: Array[int] = [Enums.Bell.MIDNIGHT, Enums.Bell.PRIME]
	assert_eq(bells, want)


func test_dialogue_runs_at_25_percent() -> void:
	assert_almost(ClockRules.time_scale(true, t), 0.25)
	assert_almost(ClockRules.time_scale(false, t), 1.0)
	assert_almost(ClockRules.advance(100.0, 4.0, true, t), 101.0)
	assert_almost(ClockRules.advance(100.0, 4.0, false, t), 104.0)


func test_night_flag() -> void:
	assert_true(ClockRules.is_night(22.0, t))
	assert_false(ClockRules.is_night(12.0, t))
