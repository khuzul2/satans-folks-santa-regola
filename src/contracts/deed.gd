class_name Deed
extends RefCounted
## A committed deed (architecture.md 5.4). Saved, so JSON-safe.

var id: StringName = &""
var subject_id: StringName = &""
var position: Vector3 = Vector3.ZERO
var day: int = 0
var hour: float = 0.0
var witnesses: int = 0
var shadow_points: int = 0        # filled in by Soul
var standing_delta: float = 0.0   # filled in by Soul


func to_dict() -> Dictionary:
	return {
		"id": String(id),
		"subject_id": String(subject_id),
		"position": JsonUtil.from_vec3(position),
		"day": day,
		"hour": hour,
		"witnesses": witnesses,
		"shadow_points": shadow_points,
		"standing_delta": standing_delta,
	}


static func from_dict(d: Dictionary) -> Deed:
	var out: Deed = Deed.new()
	out.id = JsonUtil.get_sname(d, "id")
	out.subject_id = JsonUtil.get_sname(d, "subject_id")
	out.position = JsonUtil.get_vec3(d, "position")
	out.day = JsonUtil.get_int(d, "day")
	out.hour = JsonUtil.get_float(d, "hour")
	out.witnesses = JsonUtil.get_int(d, "witnesses")
	out.shadow_points = JsonUtil.get_int(d, "shadow_points")
	out.standing_delta = JsonUtil.get_float(d, "standing_delta")
	return out
