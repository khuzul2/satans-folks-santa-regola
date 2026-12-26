extends TestCase
## LORE-5: on All Souls the bell tolls the dead once by day, after Mass, in single slow strokes; a jump of the clock rings
## nothing, nothing tolls between Vespers and dawn, and it is no bell of the day.

var _tower: BellTower
var _rang: int = 0
var _bus: int = 0


func before_each() -> void:
	_tower = BellTower.new()
	_tower.setup(null, load(AudioTuning.PATH) as AudioTuning)
	_rang = 0
	_bus = 0
	_tower.knell.connect(func(_i: int) -> void: _rang += 1)
	Bus.bell_rang.connect(_on_bell)


func after_each() -> void:
	Bus.bell_rang.disconnect(_on_bell)
	_tower.free()


func _on_bell(_bell: Enums.Bell) -> void:
	_bus += 1


## The clock walking from `from` to `to`, the day `run_day`, with 3 real seconds to each step of 0.05 h.
func _walk(run_day: int, from: float, to: float) -> void:
	var h: float = from
	while h < to:
		_tower.advance_knell(3.0, run_day, run_day, h)
		h += 0.05


func test_it_tolls_once_after_mass_on_all_souls() -> void:
	_walk(30, 8.0, 12.0)
	assert_eq(_rang, _tower.tuning.knell_strokes)
	_walk(30, 9.0, 10.0)
	assert_eq(_rang, _tower.tuning.knell_strokes, "once")
	assert_eq(_bus, 0, "no Bus.bell_rang: nothing reacts to it")


func test_other_days_and_the_night_are_silent() -> void:
	for run_day: int in [28, 29, 31]:
		_walk(run_day, 8.0, 12.0)
	_walk(30, 17.0, 23.9)
	_walk(30, 0.0, 9.0)
	assert_eq(_rang, 0)
	var t: AudioTuning = _tower.tuning
	var clock: ClockTuning = Clock.tuning
	assert_true(t.knell_hour >= 9.0, "after Mass")
	assert_true(t.knell_latest_hour < 12.0 and t.knell_latest_hour < clock.dusk_start_hour, "clear of Sext and Vespers")
	assert_true(t.knell_hour + (t.knell_strokes - 1) * t.knell_interval_s / 3600.0 < t.knell_latest_hour)


func test_a_jump_of_the_clock_does_not_ring_and_cuts_it_off() -> void:
	_tower.advance_knell(0.1, 30, 30, 8.0)
	_tower.advance_knell(0.1, 30, 30, 10.0)
	assert_eq(_rang, 0, "slept past it")
	_tower.advance_knell(0.1, 30, 30, 9.2)
	_tower.advance_knell(0.1, 30, 30, 9.26)
	assert_eq(_rang, 1)
	_tower.advance_knell(30.0, 30, 30, 13.0)
	assert_eq(_rang, 1)
	assert_eq(_tower.knell_left, 0)
