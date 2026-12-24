class_name MoonRules
extends RefCounted
## LOOK-6: which nights are moonlit, about one in three. A night is moonlit by the save's seed and its number alone: nothing
## is drawn from a random stream and nothing is saved. It is a look: no rule of sight, hiding or damage reads it.

const ONE_IN: int = 3
const NIGHT_END_HOUR: float = 12.0     # before this hour the morning still belongs to the night before

## The debug console and the capture tools may pin it: -1 by the calendar, 0 never, 1 always.
static var forced: int = -1


static func is_moonlit(world_seed: int, night: int) -> bool:
	return posmod(hash([world_seed, "moonlit", night]), ONE_IN) == 0


## The number of the night an hour belongs to: the day it began on. A day starts at `day_start` (05:00), a little before
## the night's last hours are over.
static func night_number(day: int, hour: float, day_start: float) -> int:
	var h: float = fposmod(hour, 24.0)
	return day - 1 if h >= day_start and h < NIGHT_END_HOUR else day


## Whether the night of (day, hour) shows the moonlit look, the console's word included.
static func shows(world_seed: int, day: int, hour: float, day_start: float) -> bool:
	if forced >= 0:
		return forced == 1
	return is_moonlit(world_seed, night_number(day, hour, day_start))
