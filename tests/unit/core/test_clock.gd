class_name TestClock
extends TestCase
## M1-13: the real Clock autoload over fixed deltas (GD 2): cycle, phases, bells, day, dialogue,
## holds, weather.

const STEP: float = 1.0 / 60.0

var _t: Array[float] = [0.0]
var _phases: Array[Vector2] = []      # (time, phase)
var _bells: Array[Vector2] = []       # (time, bell)
var _days: Array[Vector2] = []        # (time, day)
var _weathers: Array[Vector2] = []    # (time, weather)

var _pcb: Callable = func(p: Enums.Phase) -> void:
	_phases.append(Vector2(_t[0], float(p)))
var _bcb: Callable = func(b: Enums.Bell) -> void:
	_bells.append(Vector2(_t[0], float(b)))
var _dcb: Callable = func(d: int) -> void:
	_days.append(Vector2(_t[0], float(d)))
var _wcb: Callable = func(w: Enums.Weather) -> void:
	_weathers.append(Vector2(_t[0], float(w)))


func before_each() -> void:
	Game.new_game(777)
	Clock.set_dialogue(false)
	_t[0] = 0.0
	_phases.clear()
	_bells.clear()
	_days.clear()
	_weathers.clear()
	Bus.phase_changed.connect(_pcb)
	Bus.bell_rang.connect(_bcb)
	Bus.day_started.connect(_dcb)
	Bus.weather_changed.connect(_wcb)


func after_each() -> void:
	Bus.phase_changed.disconnect(_pcb)
	Bus.bell_rang.disconnect(_bcb)
	Bus.day_started.disconnect(_dcb)
	Bus.weather_changed.disconnect(_wcb)
	Clock.hold(&"a", false)
	Clock.hold(&"b", false)
	Clock.set_dialogue(false)


func _step(dt: float) -> void:
	Clock.advance(dt)
	_t[0] += dt


## Runs from 05:00 until day_started fires (capped); returns the elapsed seconds.
func _run_cycle() -> float:
	Clock.set_hour(5.0)
	_t[0] = 0.0
	_phases.clear()
	_bells.clear()
	_days.clear()
	var steps: int = 0
	while _days.is_empty() and steps < 73000:
		_step(STEP)
		steps += 1
	return _t[0]


func test_opening_is_18_30_day_0() -> void:
	assert_eq(Game.state.time.day, 0)
	assert_almost(Clock.now_hours(), 18.5)
	assert_eq(Clock.phase(), Enums.Phase.DUSK)


func test_cycle_lasts_1200_seconds() -> void:
	var elapsed: float = _run_cycle()
	assert_true(absf(elapsed - 1200.0) <= 1.0, "cycle took %s s" % elapsed)
	assert_eq(_days.size(), 1)
	assert_eq(int(_days[0].y), 1)
	assert_almost(Clock.now_hours(), 5.0, 0.01)


func test_phase_durations() -> void:
	_run_cycle()
	# Changes: DAY at 60, DUSK at 660, NIGHT at 750, DAWN at 1200.
	assert_eq(_phases.size(), 4)
	var want: Array[float] = [60.0, 660.0, 750.0, 1200.0]
	var kinds: Array[int] = [Enums.Phase.DAY, Enums.Phase.DUSK, Enums.Phase.NIGHT, Enums.Phase.DAWN]
	for i: int in range(mini(4, _phases.size())):
		assert_eq(int(_phases[i].y), kinds[i])
		assert_almost(_phases[i].x, want[i], 0.05, "phase %d" % i)
	assert_almost(_phases[1].x - _phases[0].x, 600.0, 0.1)
	assert_almost(_phases[2].x - _phases[1].x, 90.0, 0.1)
	assert_almost(_phases[3].x - _phases[2].x, 450.0, 0.1)


func test_bells_once_in_order() -> void:
	_run_cycle()
	var order: Array[int] = []
	for b: Vector2 in _bells:
		order.append(int(b.y))
	assert_eq(order, [Enums.Bell.PRIME, Enums.Bell.MASS, Enums.Bell.SEXT, Enums.Bell.VESPERS,
			Enums.Bell.COMPLINE, Enums.Bell.MIDNIGHT] as Array[int])
	# Real-second moments: 07:00=60, 08:00=114.5, 12:00=332.7, 18:00=660, 20:00=750, 00:00=950.
	var want: Array[float] = [60.0, 114.545, 332.727, 660.0, 750.0, 950.0]
	for i: int in range(mini(6, _bells.size())):
		assert_almost(_bells[i].x, want[i], 0.05, "bell %d" % i)


func test_set_hour_skips_bells_but_changes_phase() -> void:
	Clock.set_hour(6.0)
	_phases.clear()
	Clock.set_hour(19.0)
	assert_true(_bells.is_empty())
	assert_true(_days.is_empty())
	assert_eq(_phases.size(), 1)
	assert_eq(int(_phases[0].y), Enums.Phase.DUSK)


func test_dialogue_makes_hours_four_times_longer() -> void:
	Clock.set_hour(12.0)
	Clock.advance(54.5454545)
	assert_almost(Clock.now_hours(), 13.0, 0.001)
	Clock.set_dialogue(true)
	Clock.advance(54.5454545)
	assert_almost(Clock.now_hours(), 13.25, 0.001)
	Clock.advance(54.5454545 * 3.0)
	assert_almost(Clock.now_hours(), 14.0, 0.001)


func test_dialogue_does_not_touch_engine_time_scale() -> void:
	Clock.set_dialogue(true)
	Clock.advance(1.0)
	assert_almost(Engine.time_scale, 1.0)


func test_hold_stops_clock_while_any_reason_holds() -> void:
	Clock.set_hour(10.0)
	Clock.hold(&"a", true)
	Clock.hold(&"b", true)
	Clock.advance(100.0)
	assert_almost(Clock.now_hours(), 10.0)
	Clock.hold(&"a", false)
	Clock.advance(100.0)
	assert_almost(Clock.now_hours(), 10.0, 0.0001, "b still holds")
	Clock.hold(&"b", false)
	Clock.advance(54.5454545)
	assert_almost(Clock.now_hours(), 11.0, 0.001)
	assert_eq(Game.state.time.held_by, &"")


func _run_weather(seconds: int) -> void:
	_t[0] = 0.0
	_weathers.clear()
	for i: int in range(seconds):
		_step(1.0)


func test_weather_durations_and_determinism() -> void:
	_run_weather(5000)
	assert_true(_weathers.size() >= 5, "weather changes in 5000 s: %d" % _weathers.size())
	var first: Array[Vector2] = _weathers.duplicate()
	for i: int in range(1, first.size()):
		var d: float = first[i].x - first[i - 1].x
		assert_true(d >= 240.0 - 1.0 and d <= 600.0 + 1.0, "weather lasted %s s" % d)
	Game.new_game(777)
	_run_weather(5000)
	assert_eq(_weathers.size(), first.size())
	for i: int in range(mini(_weathers.size(), first.size())):
		assert_almost(_weathers[i].x, first[i].x, 0.01)
		assert_eq(_weathers[i].y, first[i].y)


func test_weather_until_is_ahead() -> void:
	assert_true(Game.state.time.weather_until > Clock.absolute_hours())
