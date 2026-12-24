class_name MicletState
extends RefCounted
## Baron Miclet (architecture.md 9). Times are absolute in-game hours.

var present: bool = true
var woken: bool = false
var dead: bool = false
var truce_until: float = 0.0
var murder_due: float = 0.0
var driven_off_until: float = 0.0
var garlic_left: int = 0
var first_seen_run: int = 0        # the run in which the Shadow 1 sighting happened; 0 = none
var night_key: int = -1            # the night of the last sighting (MicletRules.night_key)
var night_count: int = 0           # sightings seen in that night
var opening_over: bool = false     # the opening sequence has been finished: the haunting may begin


func to_dict() -> Dictionary:
	return {
		"present": present,
		"woken": woken,
		"dead": dead,
		"truce_until": truce_until,
		"murder_due": murder_due,
		"driven_off_until": driven_off_until,
		"garlic_left": garlic_left,
		"first_seen_run": first_seen_run,
		"night_key": night_key,
		"night_count": night_count,
		"opening_over": opening_over,
	}


static func from_dict(d: Dictionary) -> MicletState:
	var out: MicletState = MicletState.new()
	out.present = JsonUtil.get_bool(d, "present", true)
	out.woken = JsonUtil.get_bool(d, "woken")
	out.dead = JsonUtil.get_bool(d, "dead")
	out.truce_until = JsonUtil.get_float(d, "truce_until")
	out.murder_due = JsonUtil.get_float(d, "murder_due")
	out.driven_off_until = JsonUtil.get_float(d, "driven_off_until")
	out.garlic_left = JsonUtil.get_int(d, "garlic_left")
	out.first_seen_run = JsonUtil.get_int(d, "first_seen_run")
	out.night_key = JsonUtil.get_int(d, "night_key", -1)
	out.night_count = JsonUtil.get_int(d, "night_count")
	out.opening_over = JsonUtil.get_bool(d, "opening_over")
	return out
