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


func to_dict() -> Dictionary:
	return {
		"present": present,
		"woken": woken,
		"dead": dead,
		"truce_until": truce_until,
		"murder_due": murder_due,
		"driven_off_until": driven_off_until,
		"garlic_left": garlic_left,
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
	return out
