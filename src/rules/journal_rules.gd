class_name JournalRules
extends RefCounted
## What the journal's pages hold (game-design.md 14). Pure: values in, values out; the words stay text keys.
## Ids are compared and sorted as Strings: a StringName sorts by its address in memory.

enum PlaceState { UNKNOWN, TOLD, VISITED }

## Whom a Truth can be spoken to.
const ELDERS: Array[StringName] = [&"npc_priest", &"npc_blacksmith", &"npc_innkeeper", &"npc_herbalist"]

# kinds of a day note; the key of its line is JournalDef.day_keys[kind], truth_found by the truth
const ARRIVED: StringName = &"arrived"
const MET: StringName = &"met"
const TRUTH_FOUND: StringName = &"truth_found"
const TRUTH_SPOKEN: StringName = &"truth_spoken"
const DEATH: StringName = &"death"
const DEATH_BY_ME: StringName = &"death_by_me"
const DEATH_FOLK: StringName = &"death_folk_by_me"
const SHADOW: StringName = &"shadow"
const NAMED: StringName = &"named"
const PLACE: StringName = &"place"
const RITE: StringName = &"rite"                   # done: the id is the home that was named
const RITE_SPOILED: StringName = &"rite_spoiled"   # the id is the ritual
## The kinds that can come again and again; the others are written once for what there is only so much of.
const ORDINARY: Array[StringName] = [DEATH_FOLK, NAMED, RITE_SPOILED]


static func status_key(def: JournalDef, status: int) -> StringName:
	return def.status_keys.get(clampi(status, -2, 2), &"")


static func suns_key(def: JournalDef, shadow: int) -> StringName:
	return def.suns_keys.get(clampi(shadow, 1, 6), &"")


## The lines of the deeds that gave Shadow points in this run, in the order of the page. `counts`: "deed_id:subject" -> n
## (RunState.deed_counts); `totals`: cap group -> points (RunState.cap_totals).
static func deed_keys(def: JournalDef, deed_defs: Dictionary[StringName, DeedDef], counts: Dictionary[String, int],
		totals: Dictionary[StringName, int]) -> Array[StringName]:
	var out: Array[StringName] = []
	for line: JournalDeed in def.deeds:
		var n: int = 0
		for key: String in counts:
			if key.get_slice(":", 0) == String(line.deed_id):
				n += counts[key]
		var deed: DeedDef = deed_defs[line.deed_id] if deed_defs.has(line.deed_id) else null
		n = mini(n, _with_points(deed, n, totals))
		if n > 0:
			out.append(line.once_key if n == 1 else line.more_key)
	return out


## How many of `n` bookings can have given points. A deed that is worth nothing unseen (the execution) is booked unseen
## too: its group's total tells how often it was seen.
static func _with_points(deed: DeedDef, n: int, totals: Dictionary[StringName, int]) -> int:
	if deed == null or deed.points_unseen > 0:
		return n
	if deed.points_seen <= 0 or deed.cap_group == &"":
		return n if deed.points_seen > 0 else 0
	var total: int = totals[deed.cap_group] if totals.has(deed.cap_group) else 0
	return ceili(float(total) / float(deed.points_seen))


static func elder_lives(dead: Dictionary[StringName, bool]) -> bool:
	return ELDERS.any(func(id: StringName) -> bool: return not dead.has(id))


## The one next lead.
static func lead_key(def: JournalDef, facts: TalkFacts) -> StringName:
	for lead: JournalLead in def.leads:
		if (not lead.needs_elder or elder_lives(facts.dead)) and DialogueRules.all_hold(lead.conditions, facts):
			return lead.say_key
	return def.lead_none_key


static func note_keys(def: JournalDef, facts: TalkFacts) -> Array[StringName]:
	var out: Array[StringName] = []
	for note: JournalLead in def.notes:
		if DialogueRules.all_hold(note.conditions, facts):
			out.append(note.say_key)
	return out


static func stories(def: JournalDef, facts: TalkFacts) -> Array[JournalStory]:
	var out: Array[JournalStory] = []
	for story: JournalStory in def.stories:
		if facts.flags.get(story.flag, 0) != 0:
			out.append(story)
	return out


static func met_flag(npc_id: StringName) -> StringName:
	return StringName("met_" + String(npc_id).trim_prefix("npc_"))


static func met_people(def: JournalDef, facts: TalkFacts) -> Array[JournalPerson]:
	var out: Array[JournalPerson] = []
	for person: JournalPerson in def.people:
		if facts.flags.get(met_flag(person.npc_id), 0) != 0:
			out.append(person)
	return out


static func is_key_person(def: JournalDef, npc_id: StringName) -> bool:
	return def.people.any(func(p: JournalPerson) -> bool: return p.npc_id == npc_id)


## Every Truth found or spoken, by the letters of its id.
static func truth_ids(found: Array[StringName], spoken: Array[StringName]) -> Array[StringName]:
	var out: Array[StringName] = found.duplicate()
	for id: StringName in spoken:
		if not out.has(id):
			out.append(id)
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return out


static func place_state(place: JournalPlace, seen: bool, facts: TalkFacts) -> PlaceState:
	if seen:
		return PlaceState.VISITED
	if place.told.any(func(c: Cond) -> bool: return DialogueRules.holds(c, facts)):
		return PlaceState.TOLD
	return PlaceState.UNKNOWN


## A day note as RunState.day_notes holds it.
static func note(day: int, kind: StringName, id: StringName = &"") -> Dictionary:
	return {"day": day, "kind": String(kind), "id": String(id)}


static func has_note(notes: Array[Dictionary], kind: StringName, id: StringName = &"") -> bool:
	return notes.any(func(n: Dictionary) -> bool:
		return str(n["kind"]) == String(kind) and (id == &"" or str(n["id"]) == String(id)))


## The id of the newest note of a kind, or &"".
static func newest(notes: Array[Dictionary], kind: StringName) -> StringName:
	for i: int in range(notes.size() - 1, -1, -1):
		if str(notes[i]["kind"]) == String(kind):
			return StringName(str(notes[i]["id"]))
	return &""


## Appends a note; of the ordinary kinds only the newest `keep` stay.
static func add_note(notes: Array[Dictionary], entry: Dictionary, keep: int) -> void:
	notes.append(entry)
	if not ORDINARY.has(StringName(str(entry["kind"]))):
		return
	var count: int = 0
	for i: int in range(notes.size() - 1, -1, -1):
		if ORDINARY.has(StringName(str(notes[i]["kind"]))):
			count += 1
			if count > keep:
				notes.remove_at(i)


## The notes by day, oldest day first; within a day as written.
static func by_day(notes: Array[Dictionary]) -> Array[Array]:
	var days: Array[int] = []
	for n: Dictionary in notes:
		var day: int = n["day"]
		if not days.has(day):
			days.append(day)
	days.sort()
	var out: Array[Array] = []
	for day: int in days:
		out.append(notes.filter(func(n: Dictionary) -> bool: return n["day"] == day))
	return out
