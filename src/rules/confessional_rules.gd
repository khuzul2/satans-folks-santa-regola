class_name ConfessionalRules
extends RefCounted
## Who comes to the box, the kinds of what was done, and whom a lie may kill (studio/talk/plan.md step 6). Pure: values in,
## values out.

const PRIEST: StringName = &"priest"
const GUEST: StringName = &"guest"
const UNHOLY: StringName = &"unholy"
const VOICES: Array[StringName] = [PRIEST, UNHOLY, GUEST]                  # a box talk's `box`
const ANY: StringName = &"any"
const KINDS: Array[StringName] = [&"blood", &"hand", &"taken", &"night"]   # of deeds
const STAINS: Array[StringName] = [&"blood", &"hand", &"taken"]            # of what is said about the player
const LIES: Array[StringName] = [&"flour", &"smith", &"man"]
const BLOOD: StringName = &"blood"
## The flags of what the guests have said: the guest comes while one is missing.
const GUESTS_HEARD: Array[StringName] = [&"box_heard_stone", &"box_heard_bed", &"box_heard_gate", &"box_heard_hand"]
const NOON_AFTER_DAWN_H: float = 7.0         # a night is counted noon to noon; absolute hours run from 05:00
const HOUSE_HOME: String = "plc_home_"
const YOUNG: String = "young"


## Who is due at this hour, or &"". `had`: who has been here today (the Unholy: tonight).
static func who(hour: float, priest_here: bool, priest_fit: bool, had: Array[StringName], guest_more: bool,
		tuning: ConfessionalTuning) -> StringName:
	if hour >= tuning.nobody_from_hour and hour < tuning.nobody_until_hour:
		return &""
	if not is_day(hour, tuning):
		return &"" if had.has(UNHOLY) else UNHOLY
	if priest_here:
		return PRIEST if priest_fit and not had.has(PRIEST) else &""
	return GUEST if guest_more and not had.has(GUEST) else &""


static func is_day(hour: float, tuning: ConfessionalTuning) -> bool:
	return hour >= tuning.day_from_hour and hour < tuning.day_until_hour


## The night that an absolute hour belongs to: from one noon to the next.
static func night_of(absolute_hours: float) -> int:
	return floori((absolute_hours - NOON_AFTER_DAWN_H) / 24.0)


## The kind of a rumour: the one named for it, else that of its deeds; &"" for none.
static func rumour_kind(def: RumourDef, tuning: ConfessionalTuning) -> StringName:
	if tuning.rumour_kinds.has(def.id):
		return tuning.rumour_kinds[def.id]
	for kind: StringName in tuning.deeds:
		for deed: StringName in def.from:
			if tuning.deeds[kind].has(deed):
				return kind
	return &""


## How often a deed of this kind stands in RunState.deed_counts ("deed_id:subject_id" -> n).
static func count_of(kind: StringName, deed_counts: Dictionary[String, int], tuning: ConfessionalTuning) -> int:
	var total: int = 0
	var deeds: Array = tuning.deeds.get(kind, [])
	for key: String in deed_counts:
		if deeds.has(StringName(key.get_slice(":", 0))):
			total += deed_counts[key]
	return total


## Of `people` (id -> {"sex", "stage", "house", "child", "watch"}), those whom the lie about a man may kill: a grown man
## without a role (the village's own, `amb_`), alive (the caller leaves out the dead), not of the watch, and no father of a
## child. Who is whose father is not written down, so: every man but a young one (a grown son of the house) who shares a roof
## with a child counts as one.
static func may_die(people: Dictionary[StringName, Dictionary]) -> Array[StringName]:
	var with_child: Dictionary[String, bool] = {}
	for id: StringName in people:
		if people[id]["child"]:
			with_child[str(people[id]["house"])] = true
	var out: Array[StringName] = []
	for id: StringName in people:
		var p: Dictionary = people[id]
		if not String(id).begins_with("amb_") or p["child"] or p["watch"] or str(p["sex"]) != "m":
			continue
		if str(p["stage"]) != YOUNG and with_child.has(str(p["house"])):
			continue
		out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out
