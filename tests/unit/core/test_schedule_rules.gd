class_name TestScheduleRules
extends TestCase
## Architecture 7: ScheduleRules.where, hand-computed against the clock (GD 2).
## Clock seconds since 05:00: 06:00=30, 12:00=332.727, 15:00=496.364, 21:00=800.
## Forge and home are 320 m apart: 100 s of walking at 3.2 m/s, so each trip starts 100 s early.

const SPEED: float = 3.2

var clock: ClockTuning = load("res://content/rules/clock.tres") as ClockTuning
var sched: ScheduleDef = load("res://content/schedules/sch_sample.tres") as ScheduleDef
var places: Dictionary[StringName, Vector3] = {}
var npc: ActorDef = ActorDef.new()


func before_each() -> void:
	places.clear()
	for id: StringName in [&"plc_test_forge", &"plc_test_home"]:
		var p: PlaceDef = load("res://tests/fixtures/schedules/%s.tres" % id) as PlaceDef
		places[p.id] = p.position
	npc.id = &"npc_test"


func _w(hour: float, flags: Dictionary[StringName, bool] = {}) -> PlaceSlot:
	return ScheduleRules.where(npc, hour, flags, sched, places, SPEED, clock)


func _check(hour: float, from_p: StringName, to_p: StringName, prog: float, act: StringName) -> void:
	var s: PlaceSlot = _w(hour)
	assert_eq(s.from_place, from_p, "from at %s" % hour)
	assert_eq(s.to_place, to_p, "to at %s" % hour)
	assert_almost(s.progress, prog, 0.0005, "progress at %s" % hour)
	assert_eq(s.activity, act, "activity at %s" % hour)


func test_twenty_hand_computed_slots() -> void:
	var f: StringName = &"plc_test_forge"
	var h: StringName = &"plc_test_home"
	var wk: StringName = &"walk"
	_check(5.0, h, f, 0.7, wk)          # wrap over 05:00; arrives 06:00 (30 s)
	_check(5.5, h, f, 0.85, wk)
	_check(6.0, f, f, 0.0, &"work")
	_check(6.9, f, f, 0.0, &"work")
	_check(9.0, f, f, 0.0, &"work")
	_check(10.5, f, h, 0.18182, wk)
	_check(11.0, f, h, 0.45455, wk)
	_check(11.9, f, h, 0.94545, wk)
	_check(12.0, h, h, 0.0, &"eat")
	_check(13.0, h, h, 0.0, &"eat")
	_check(13.5, h, f, 0.18182, wk)
	_check(14.9, h, f, 0.94545, wk)
	_check(15.0, f, f, 0.0, &"work")
	_check(17.0, f, f, 0.0, &"work")
	_check(18.5, f, f, 0.0, &"work")
	_check(19.0, f, h, 0.05, wk)
	_check(19.5, f, h, 0.275, wk)
	_check(20.5, f, h, 0.75, wk)
	_check(21.0, h, h, 0.0, &"sleep")
	_check(23.0, h, h, 0.0, &"sleep")


func test_midnight_wrap_still_sleeping_then_walking() -> void:
	var f: StringName = &"plc_test_forge"
	var h: StringName = &"plc_test_home"
	_check(0.0, h, h, 0.0, &"sleep")
	_check(2.0, h, h, 0.0, &"sleep")
	_check(3.5, h, h, 0.0, &"sleep")
	_check(3.7, h, f, 0.05, &"walk")


func test_stay_home_flag() -> void:
	var flags: Dictionary[StringName, bool] = {ScheduleRules.stay_home_flag(npc.id): true}
	var s: PlaceSlot = _w(10.0, flags)
	assert_eq(s.from_place, &"plc_test_home")
	assert_eq(s.to_place, &"plc_test_home")
	assert_eq(s.activity, &"stay_home")


func test_other_flag_does_not_override() -> void:
	var flags: Dictionary[StringName, bool] = {&"stay_home_npc_other": true}
	assert_eq(_w(10.0, flags).activity, &"work")


func test_empty_schedule() -> void:
	var s: PlaceSlot = ScheduleRules.where(npc, 10.0, {}, ScheduleDef.new(), places, SPEED, clock)
	assert_eq(s.from_place, &"")
