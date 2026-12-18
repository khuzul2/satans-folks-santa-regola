class_name Evidence
extends RefCounted
## A trace that may point to the player (architecture.md 5.4). Saved, so JSON-safe.

var id: int = 0
var kind: Enums.EvidenceKind = Enums.EvidenceKind.BODY
var position: Vector3 = Vector3.ZERO
var place_id: StringName = &""
var subject_id: StringName = &""  # victim or owner
var created_at: float = 0.0       # absolute in-game hours: day * 24 + hour
var points_to_player: float = 0.0 # 0 to 1; from 0.5 it counts as seen
var exterior: bool = false        # rain removes it
var expires_at: float = 0.0       # 0 = never
var found: bool = false


func to_dict() -> Dictionary:
	return {
		"id": id,
		"kind": int(kind),
		"position": JsonUtil.from_vec3(position),
		"place_id": String(place_id),
		"subject_id": String(subject_id),
		"created_at": created_at,
		"points_to_player": points_to_player,
		"exterior": exterior,
		"expires_at": expires_at,
		"found": found,
	}


static func from_dict(d: Dictionary) -> Evidence:
	var out: Evidence = Evidence.new()
	out.id = JsonUtil.get_int(d, "id")
	out.kind = JsonUtil.get_int(d, "kind") as Enums.EvidenceKind
	out.position = JsonUtil.get_vec3(d, "position")
	out.place_id = JsonUtil.get_sname(d, "place_id")
	out.subject_id = JsonUtil.get_sname(d, "subject_id")
	out.created_at = JsonUtil.get_float(d, "created_at")
	out.points_to_player = JsonUtil.get_float(d, "points_to_player")
	out.exterior = JsonUtil.get_bool(d, "exterior")
	out.expires_at = JsonUtil.get_float(d, "expires_at")
	out.found = JsonUtil.get_bool(d, "found")
	return out
