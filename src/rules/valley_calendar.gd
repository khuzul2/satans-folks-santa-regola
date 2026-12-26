class_name ValleyCalendar
extends Object
## LORE-5 (game-design.md 2): the valley's calendar, pure. Every run opens on the evening of 3 October (run day 0), day 30 is
## All Souls, 2 November. The day changes at 05:00, so the hours after midnight belong to the evening before. The date is
## colour only: nothing is due on it.

## RunState flag: Clock.day() on which the run began (NextRun.make). Missing = 0.
const RUN_START: StringName = &"run_start_day"

const START_MONTH: int = 10
const START_DAY: int = 3
## January to December; the valley's years are not counted, so February has 28 days.
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


## Days since this run's first evening. `day` is Clock.day(), which runs on across runs.
static func run_day(day: int, start_day: int) -> int:
	return maxi(day - start_day, 0)


## run_day of the state's run; a save without the flag counts from day 0.
static func run_day_of(state: GameState) -> int:
	var start: int = state.run.flags.get(RUN_START, 0)
	return run_day(state.time.day, start)


## (month, day of the month) of a run day.
static func month_day(run_day_value: int) -> Vector2i:
	var month: int = START_MONTH
	var day: int = START_DAY + maxi(run_day_value, 0)
	while day > MONTH_DAYS[month - 1]:
		day -= MONTH_DAYS[month - 1]
		month = month % MONTH_DAYS.size() + 1
	return Vector2i(month, day)


## The nights with candles for the dead: from the evening of 31 October to the morning after 2 November.
static func is_candle_day(run_day_value: int) -> bool:
	var date: Vector2i = month_day(run_day_value)
	return date == Vector2i(10, 31) or date == Vector2i(11, 1) or date == Vector2i(11, 2)


## Whether the candles burn: on a candle day from dusk, through midnight, until dawn.
static func is_candle_time(run_day_value: int, hour: float, dusk_hour: float, dawn_hour: float) -> bool:
	return is_candle_day(run_day_value) and (hour >= dusk_hour or hour < dawn_hour)


static func is_all_souls(run_day_value: int) -> bool:
	return month_day(run_day_value) == Vector2i(11, 2)
