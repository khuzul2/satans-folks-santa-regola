class_name SnowLineRules
extends RefCounted
## The snow line's schedule (game-design.md 3). Pure. After a rise of the Shadow the line comes half way down on the
## first night and all the way on the second; at Shadow 6 it is there at once; it never goes up within a run.

const NIGHTS: int = 2
const LAST_LEVEL: int = 6


static func height_of(level: int, heights: PackedFloat32Array) -> float:
	return heights[clampi(level - 1, 0, heights.size() - 1)]


## The number of nights that have begun up to this day and hour (a night belongs to the day it began on).
static func nights_begun(day: int, hour: float, clock: ClockTuning) -> int:
	var x: float = fposmod(hour, 24.0)
	var night: bool = x < clock.day_start_hour or x >= clock.night_start_hour
	return day + (1 if night else 0)


## The height reached `nights` nightfalls after a change from `from_y` towards the level's `target_y`.
static func reached(from_y: float, target_y: float, level: int, nights: int) -> float:
	var goal: float = minf(from_y, target_y)
	if level >= LAST_LEVEL:
		return goal
	return lerpf(from_y, goal, clampf(float(nights) / float(NIGHTS), 0.0, 1.0))
