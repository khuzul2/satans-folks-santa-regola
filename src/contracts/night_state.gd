class_name NightState
extends RefCounted
## The night's ambushes and the wolf packs, as saved (studio/night/plan.md). Times are real seconds since 05:00.
## A wave that is running is not saved: its slot is spent only once a body of it has come.

const NEVER: int = -1                      # in mob_causes: a cause that calls no Mob ever (a body of the Mob's own)

var key: int = -1                          # the night the slots are for (AmbushRules.night_key); -1 = none yet
var count: int = 0                         # ambushes rolled for it
var slots: Array[float] = []               # the moment of each
var next: int = 0                          # index of the first slot that is not spent
var last_type: StringName = &""
var last_end_s: float = 0.0
var mob_key: StringName = &""              # the cause that called the last Mob
var mob_night: int = -1                    # and its night; -1 = never
var mob_causes: Dictionary[StringName, int] = {}   # every cause that has called one -> its night (A, B, A calls A only once it has rested)
var sins: Array[Dictionary] = []           # places of sin, oldest first: {"x", "z"}; NightTuning.sin_places_max of them
var met: Array[StringName] = []            # wave types met: the first meeting is longer and smaller
var packs: Array[Dictionary] = []          # WolfPacks: wolves alive, refill night, place; JSON-safe values only


func to_dict() -> Dictionary:
	var pk: Array = []
	for p: Dictionary in packs:
		pk.append(p.duplicate(true))
	var causes: Dictionary = {}
	for c: StringName in mob_causes:
		causes[String(c)] = mob_causes[c]
	var at: Array = []
	for s: Dictionary in sins:
		at.append(s.duplicate())
	return {
		"mob_causes": causes,
		"sins": at,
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
	var causes: Dictionary = JsonUtil.get_dict(d, "mob_causes")
	for c: Variant in causes:
		out.mob_causes[StringName(str(c))] = JsonUtil.to_int(causes[c])
	for v: Variant in JsonUtil.get_array(d, "sins"):
		if v is Dictionary:
			var sd: Dictionary = v
			out.sins.append(sd.duplicate(true))
	out.met = JsonUtil.names_from_array(JsonUtil.get_array(d, "met"))
	for v: Variant in JsonUtil.get_array(d, "packs"):
		if v is Dictionary:
			var pd: Dictionary = v
			out.packs.append(pd.duplicate(true))
	return out
