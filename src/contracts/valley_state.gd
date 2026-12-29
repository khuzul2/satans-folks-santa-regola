class_name ValleyState
extends RefCounted
## What outlives a character (architecture.md 9).

var world_seed: int = 0
var run_number: int = 1
var deaths: int = 0
var dead_npcs: Dictionary[StringName, int] = {}     # npc id -> day of death
var burial_days: Dictionary[StringName, int] = {}    # LOOK-5: day (text) on which the player killed -> BurialRules.Kind
var burial_counts: Dictionary[StringName, int] = {}  # ...and how many of theirs that day (an older save has none: one a day)
var persistent_deeds: Array[StringName] = []
var scars: Array[StringName] = []
var hollow: Dictionary = {}                          # Legacy Hollow data, JSON-safe, opaque to this class
var ended_by: int = -1                               # Enums.RunEnd of the last run, -1 = none yet


func to_dict() -> Dictionary:
	var out: Dictionary = {
		"seed": JsonUtil.big_to_json(world_seed),
		"run_number": run_number,
		"deaths": deaths,
		"dead_npcs": JsonUtil.int_dict_to_json(dead_npcs),
		"burial_days": JsonUtil.int_dict_to_json(burial_days),
		"persistent_deeds": JsonUtil.names_to_array(persistent_deeds),
		"scars": JsonUtil.names_to_array(scars),
		"hollow": hollow.duplicate(true),
		"ended_by": ended_by,
	}
	if not burial_counts.is_empty():                       # an older file stays as it was
		out["burial_counts"] = JsonUtil.int_dict_to_json(burial_counts)
	return out


static func from_dict(d: Dictionary) -> ValleyState:
	var out: ValleyState = ValleyState.new()
	out.world_seed = JsonUtil.big_from_json(d.get("seed", "0"))
	out.run_number = JsonUtil.get_int(d, "run_number", 1)
	out.deaths = JsonUtil.get_int(d, "deaths")
	out.dead_npcs = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "dead_npcs"))
	out.burial_days = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "burial_days"))
	out.burial_counts = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "burial_counts"))
	out.persistent_deeds = JsonUtil.names_from_array(JsonUtil.get_array(d, "persistent_deeds"))
	out.scars = JsonUtil.names_from_array(JsonUtil.get_array(d, "scars"))
	out.hollow = JsonUtil.get_dict(d, "hollow").duplicate(true)
	out.ended_by = JsonUtil.get_int(d, "ended_by", -1)
	return out
