class_name ChurchState
extends RefCounted
## The church and the Inquisition (architecture.md 9).

var letter_written: bool = false
var letter_stolen: bool = false
var arrival_day: int = -1                            # -1 = not scheduled
var pairs_alive: int = 0
var inquisitor_dead: bool = false


func to_dict() -> Dictionary:
	return {
		"letter_written": letter_written,
		"letter_stolen": letter_stolen,
		"arrival_day": arrival_day,
		"pairs_alive": pairs_alive,
		"inquisitor_dead": inquisitor_dead,
	}


static func from_dict(d: Dictionary) -> ChurchState:
	var out: ChurchState = ChurchState.new()
	out.letter_written = JsonUtil.get_bool(d, "letter_written")
	out.letter_stolen = JsonUtil.get_bool(d, "letter_stolen")
	out.arrival_day = JsonUtil.get_int(d, "arrival_day", -1)
	out.pairs_alive = JsonUtil.get_int(d, "pairs_alive")
	out.inquisitor_dead = JsonUtil.get_bool(d, "inquisitor_dead")
	return out
