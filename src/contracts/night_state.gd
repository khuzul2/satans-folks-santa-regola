class_name NightState
extends RefCounted
## The night's ambushes and the wolf packs, as saved (studio/night/plan.md). Times are real seconds since 05:00.
## A wave that is running is not saved: from its tell on it counts as spent.

var key: int = -1                          # the night the slots are for (AmbushRules.night_key); -1 = none yet
var count: int = 0                         # ambushes rolled for it
var slots: Array[float] = []               # the moment of each
var next: int = 0                          # index of the first slot that is not spent
var last_type: StringName = &""
var last_end_s: float = 0.0
var mob_key: StringName = &""              # the cause that called the last Mob
var mob_night: int = -1                    # and its night; -1 = never
var met: Array[StringName] = []            # wave types met: the first meeting is longer and smaller
var packs: Array[Dictionary] = []          # WolfPacks: wolves alive, refill night, place; JSON-safe values only


func to_dict() -> Dictionary:
	var pk: Array = []
	for p: Dictionary in packs:
		pk.append(p.duplicate(true))
	return {
		"key": key,
		"count": count,
		"slots": slots.duplicate(),
		"next": next,
		"last_type": String(last_type),
		"last_end_s": last_end_s,
		"mob_key": String(mob_key),
		"mob_night": mob_night,
		"met": JsonUtil.names_to_array(met),
		"packs": pk,
	}


static func from_dict(d: Dictionary) -> NightState:
	var out: NightState = NightState.new()
	out.key = JsonUtil.get_int(d, "key", -1)
	out.count = JsonUtil.get_int(d, "count")
	for v: Variant in JsonUtil.get_array(d, "slots"):
		out.slots.append(JsonUtil.to_float(v))
	out.next = JsonUtil.get_int(d, "next")
	out.last_type = JsonUtil.get_sname(d, "last_type")
	out.last_end_s = JsonUtil.get_float(d, "last_end_s")
	out.mob_key = JsonUtil.get_sname(d, "mob_key")
	out.mob_night = JsonUtil.get_int(d, "mob_night", -1)
	out.met = JsonUtil.names_from_array(JsonUtil.get_array(d, "met"))
	for v: Variant in JsonUtil.get_array(d, "packs"):
		if v is Dictionary:
			var pd: Dictionary = v
			out.packs.append(pd.duplicate(true))
	return out
