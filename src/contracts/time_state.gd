class_name TimeState
extends RefCounted
## In-game time (architecture.md 9). A new day begins at 05:00.

var day: int = 0
var hour: float = 18.5                               # 0 to 24. BALANCE (GD time): Game.new_game sets it from content/rules/clock.tres (run opens 18:30)
var weather: Enums.Weather = Enums.Weather.CLEAR
var weather_until: float = 0.0                       # absolute in-game hours
var saved_weather: int = -1                          # not saved itself: while a passing override (an ambush's fog) is shown, the weather a save writes
var held_by: StringName = &""                        # who holds the clock (Dream, last night); empty = running


func to_dict() -> Dictionary:
	return {
		"day": day,
		"hour": hour,
		"weather": saved_weather if saved_weather >= 0 else int(weather),
		"weather_until": weather_until,
		"held_by": String(held_by),
	}


static func from_dict(d: Dictionary) -> TimeState:
	var out: TimeState = TimeState.new()
	out.day = JsonUtil.get_int(d, "day")
	out.hour = JsonUtil.get_float(d, "hour", 18.5)
	out.weather = JsonUtil.get_int(d, "weather") as Enums.Weather
	out.weather_until = JsonUtil.get_float(d, "weather_until")
	out.held_by = JsonUtil.get_sname(d, "held_by")
	return out
