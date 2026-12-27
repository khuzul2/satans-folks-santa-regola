class_name FlockRules
extends RefCounted
## Where the village flock is by its herders' day: pure, over schedule slots. VillageFlock moves the animals after it.

enum Mode { NIGHT, FOLD, DRIVE, GRAZE }


## What the rule says at one moment.
class State:
	var mode: Mode = Mode.FOLD
	var places: Array[StringName] = []     # the flock's ground: the fold, or where the herders are at the field
	var from: StringName = &""             # DRIVE: the way of the herder ahead...
	var to: StringName = &""
	var progress: float = 0.0              # ...and how far along it they are
	var herders: Array[StringName] = []    # out with the flock


## `slots` are the slots of the herders who live and are not kept at home, by herder id; `folds` the fold's places.
static func state(slots: Dictionary[StringName, PlaceSlot], folds: Array[StringName], hour: float, tuning: VillageFlockTuning) -> State:
	var out: State = State.new()
	var ids: Array[StringName] = []
	ids.assign(slots.keys())
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	var field: Array[StringName] = []
	var lead: PlaceSlot = null
	for id: StringName in ids:
		var slot: PlaceSlot = slots[id]
		var to: String = String(slot.to_place)
		if not to.begins_with(tuning.place_prefix):
			continue
		out.herders.append(id)
		if slot.from_place != slot.to_place:
			# a way from anywhere else to the fold moves no animal; one between two places of the flock is a drive
			if String(slot.from_place).begins_with(tuning.place_prefix) and (lead == null or slot.progress > lead.progress):
				lead = slot
		elif not to.begins_with(tuning.fold_prefix):
			field.append(slot.to_place)
	if not field.is_empty():
		out.mode = Mode.GRAZE
		out.places = field
	elif lead != null:
		out.mode = Mode.DRIVE
		out.from = lead.from_place
		out.to = lead.to_place
		out.progress = lead.progress
		out.places = [lead.to_place]
	else:
		out.places = folds
		if hour >= tuning.night_from_hour or hour < tuning.night_until_hour:
			out.mode = Mode.NIGHT
	return out


## The place of animal `i` round the middle of the flock's ground, where the rule alone places it.
static func spread(i: int, apart_m: float) -> Vector3:
	var r: float = apart_m * sqrt(float(i) + 0.5)
	var a: float = float(i) * 2.399963                 # the golden angle: no two in one spot
	return Vector3(cos(a) * r, 0.0, sin(a) * r)
