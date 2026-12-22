class_name SimTicks
extends RefCounted
## P3-W2: a gap or a window of a fight, counted in whole ticks of play (Clock.sim_ticks, which a pause stops). Never as a difference of two
## times in seconds since the process started: (F + 270) / 60 - F / 60 falls under or over 4.5 depending on F.

const NEVER: int = -1              # "no such moment yet": any gap has passed since it


static func now() -> int:
	return Clock.sim_ticks


## True once `seconds` of play have passed since tick `since`. With time standing still (a time scale of 0) no gap passes.
static func passed(since: int, seconds: float) -> bool:
	if since == NEVER:
		return true
	if Engine.time_scale <= 0.0:
		return false
	return now() - since >= ceili(seconds * float(Engine.physics_ticks_per_second) / Engine.time_scale - 0.001)
