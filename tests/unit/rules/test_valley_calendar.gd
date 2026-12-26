extends TestCase
## LORE-5: the dates of a run, All Souls and its candle nights, heirs and saves without the run's start day.

const DUSK: float = 18.0
const DAWN: float = 5.0


func test_dates_cross_the_month_ends() -> void:
	assert_eq(ValleyCalendar.month_day(0), Vector2i(10, 3), "the first evening")
	assert_eq(ValleyCalendar.month_day(1), Vector2i(10, 4))
	assert_eq(ValleyCalendar.month_day(28), Vector2i(10, 31))
	assert_eq(ValleyCalendar.month_day(29), Vector2i(11, 1))
	assert_eq(ValleyCalendar.month_day(30), Vector2i(11, 2), "All Souls")
	assert_eq(ValleyCalendar.month_day(58), Vector2i(11, 30))
	assert_eq(ValleyCalendar.month_day(59), Vector2i(12, 1))
	assert_eq(ValleyCalendar.month_day(89), Vector2i(12, 31))
	assert_eq(ValleyCalendar.month_day(90), Vector2i(1, 1))


func test_all_souls_and_the_candle_nights() -> void:
	for run_day: int in range(0, 60):
		assert_eq(ValleyCalendar.is_all_souls(run_day), run_day == 30)
		assert_eq(ValleyCalendar.is_candle_day(run_day), run_day >= 28 and run_day <= 30, str(run_day))


func test_candles_burn_from_dusk_to_dawn() -> void:
	assert_false(ValleyCalendar.is_candle_time(28, 17.9, DUSK, DAWN))
	assert_true(ValleyCalendar.is_candle_time(28, 18.0, DUSK, DAWN))
	assert_true(ValleyCalendar.is_candle_time(28, 0.5, DUSK, DAWN), "after midnight it is still the 31st")
	assert_false(ValleyCalendar.is_candle_time(28, 5.0, DUSK, DAWN))
	assert_false(ValleyCalendar.is_candle_time(27, 4.0, DUSK, DAWN), "the night before")
	assert_true(ValleyCalendar.is_candle_time(30, 4.9, DUSK, DAWN), "the last night")
	assert_false(ValleyCalendar.is_candle_time(31, 20.0, DUSK, DAWN))


func test_a_save_without_the_flag_counts_from_day_zero() -> void:
	var state: GameState = GameState.from_json(FileAccess.get_file_as_string("res://tests/golden/saves/valley_v1.json"))
	assert_false(state.run.flags.has(ValleyCalendar.RUN_START))
	state.time.day = 30
	assert_eq(ValleyCalendar.run_day_of(state), 30)


func test_an_heir_begins_on_the_third_of_october_again() -> void:
	var old: GameState = GameState.from_json(FileAccess.get_file_as_string("res://tests/golden/saves/valley_v1.json"))
	old.time.day = 41
	old.run.flags[NextRun.RUN_OVER] = 1
	var heir: GameState = NextRun.make(old, 18.5)
	assert_eq(heir.time.day, 42, "the valley's day runs on")
	assert_eq(ValleyCalendar.run_day_of(heir), 0)
	assert_eq(ValleyCalendar.month_day(ValleyCalendar.run_day_of(heir)), Vector2i(10, 3))
	var again: GameState = GameState.from_json(heir.to_json())
	assert_eq(ValleyCalendar.run_day_of(again), 0, "the start day is saved")
	again.time.day += 30
	assert_true(ValleyCalendar.is_all_souls(ValleyCalendar.run_day_of(again)))
