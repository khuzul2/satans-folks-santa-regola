class_name RunState
extends RefCounted
## One character's run (architecture.md 9).

const SIN_COUNT: int = 4

var sins: Array[int] = [0, 0, 0, 0]                  # index = Enums.Sin, 0 to 6
var last_ceded: Array[float] = [-1.0, -1.0, -1.0, -1.0]   # absolute in-game hours, -1 = never
var marks: Dictionary[StringName, int] = {}          # mark id -> stage
var standing_hundredths: int = 0                     # -200 to 200
var shadow_points: int = 0
var shadow_start: int = 1                            # Shadow level this run started at
var deed_counts: Dictionary[String, int] = {}        # "deed_id:subject_id" -> n
var deed_last: Dictionary[String, float] = {}        # same key -> absolute in-game hours
var cap_totals: Dictionary[StringName, int] = {}     # cap group -> points booked
var murder_ire_day: int = -1                         # day of the last murder Ire stain
var truths_found: Array[StringName] = []
var truths_spoken: Array[StringName] = []
var formula_halves: Array[StringName] = []
var flags: Dictionary[StringName, int] = {}          # story flags and counters, 1 = set
var village_fear: float = 0.0
var scapegoated: bool = false
var temptation_ready_at: float = 0.0                 # absolute in-game hours
var temptations_today: int = 0
var effects: Array[Dictionary] = []                  # [{"id": String, "ends_at": float}]
var effect_held_s: float = 0.0                       # real seconds the world clock was held this run; effect windows run on world seconds + this (Soul.effect_seconds)
var ending: int = -1                                 # Enums.Ending, -1 = none chosen
var shop_sold: Dictionary[StringName, int] = {}      # "shop:good" or "counter:id" -> how many are gone
var shop_sold_day: Dictionary[StringName, int] = {}  # same key -> the day the first of them went
var thefts: Array[Dictionary] = []                   # unseen, not yet missed: {"subject", "owner", "x", "y", "z", "at", "seers"}
var said: Array[Dictionary] = []                     # answers given in talks, oldest first: {"npc", "node", "key", "left", "at"}
var voice_day: int = 0                               # Satan's budget (VoiceRules): the day that the two below count
var voice_count: int = 0                             # sentences of his that day
var voice_ear: bool = false                          # one of them was in the player's ear
var voice_said: Array[StringName] = []               # text keys heard in this run: each once
var rumours: Dictionary[StringName, Dictionary] = {} # running: id -> RumourRules.entry
var known_as: StringName = &""                        # the rumour whose name the village calls the player
var rumour_told_day: int = -1                        # the day the player last told one
# the confessional and Mass (studio/talk/plan.md step 6)
var confessed: Dictionary[StringName, int] = {}     # kind -> how many deeds of it have been told to the priest
var penance: int = 0                                 # Masses owed
var grace_day: int = -1                              # the day until whose end no temptation check starts
var unburdens: Array[StringName] = []                # kinds to be lifted at the next dawn
var lies: Array[StringName] = []                     # lies that are true at the next dawn
var box_had: Dictionary[StringName, int] = {}       # who came -> the day (the Unholy: the night) they last did
var box_inside: bool = false                         # saved in the box: the player is put at its way out
var crime: Dictionary = {}                           # the player's last seen crime: {"x", "y", "z", "at"}
var mass_day: int = -1                               # the day whose Mass the two below count
var mass_heard_h: float = 0.0
var mass_spoiled: bool = false
var seen_deeds: Array[StringName] = []               # deeds done at least once before a witness
var regola: Dictionary = {}                          # the Regola (studio/talk/plan.md step 7), written by Regola; {} = not yet
# the journal (game-design.md 14), written by Journal
var places_seen: Dictionary[StringName, int] = {}    # POI id -> the day the player first stood there
var day_notes: Array[Dictionary] = []                # oldest first: {"day", "kind", "id"} (JournalRules)
var truth_elder: Dictionary[StringName, StringName] = {}    # truth -> whom it was spoken to
# potions and rituals (studio/craft/plan.md), written by Craft and Rites
var recipes: Array[StringName] = []                  # recipes known (rec_)
var picked: Dictionary[StringName, int] = {}         # plant spot -> the day it was cut
var last_rite: Dictionary = {}                       # {"id", "x", "y", "z", "at", "ok"}; {} = none yet
var sleeping_house: StringName = &""                 # R1: the home (plc_home_...) that sleeps...
var sleeping_until: float = -1.0                     # ...until this absolute in-game hour


func to_dict() -> Dictionary:
	var counts: Dictionary = {}
	for k: String in deed_counts:
		counts[k] = deed_counts[k]
	var lasts: Dictionary = {}
	for k: String in deed_last:
		lasts[k] = deed_last[k]
	var fx: Array = []
	for e: Dictionary in effects:
		fx.append(e.duplicate(true))
	var taken: Array = []
	for t: Dictionary in thefts:
		taken.append(t.duplicate(true))
	var sin_arr: Array = []
	for s: int in sins:
		sin_arr.append(s)
	var ceded_arr: Array = []
	for t: float in last_ceded:
		ceded_arr.append(t)
	var out: Dictionary = {
		"sins": sin_arr,
		"last_ceded": ceded_arr,
		"marks": JsonUtil.int_dict_to_json(marks),
		"standing_hundredths": standing_hundredths,
		"shadow_points": shadow_points,
		"shadow_start": shadow_start,
		"deed_counts": counts,
		"deed_last": lasts,
		"cap_totals": JsonUtil.int_dict_to_json(cap_totals),
		"murder_ire_day": murder_ire_day,
		"truths_found": JsonUtil.names_to_array(truths_found),
		"truths_spoken": JsonUtil.names_to_array(truths_spoken),
		"formula_halves": JsonUtil.names_to_array(formula_halves),
		"flags": JsonUtil.int_dict_to_json(flags),
		"village_fear": village_fear,
		"scapegoated": scapegoated,
		"temptation_ready_at": temptation_ready_at,
		"temptations_today": temptations_today,
		"effects": fx,
		"effect_held_s": effect_held_s,
		"ending": ending,
	}
	if not shop_sold.is_empty():                      # only when there is something: saves stay as they were
		out["shop_sold"] = JsonUtil.int_dict_to_json(shop_sold)
		out["shop_sold_day"] = JsonUtil.int_dict_to_json(shop_sold_day)
	if not taken.is_empty():
		out["thefts"] = taken
	if not said.is_empty():
		var words: Array = []
		for w: Dictionary in said:
			words.append(w.duplicate(true))
		out["said"] = words
	if voice_day != 0 or not voice_said.is_empty():
		out["voice_day"] = voice_day
		out["voice_count"] = voice_count
		out["voice_ear"] = voice_ear
		out["voice_said"] = JsonUtil.names_to_array(voice_said)
	if not rumours.is_empty():
		var running: Dictionary = {}
		for id: StringName in rumours:
			running[String(id)] = rumours[id].duplicate()
		out["rumours"] = running
	if known_as != &"":
		out["known_as"] = String(known_as)
	if rumour_told_day >= 0:
		out["rumour_told_day"] = rumour_told_day
	_confessional_to(out)
	if not seen_deeds.is_empty():
		out["seen_deeds"] = JsonUtil.names_to_array(seen_deeds)
	if not regola.is_empty():
		out["regola"] = regola.duplicate(true)
	_journal_to(out)
	_craft_to(out)
	return out


func _craft_to(out: Dictionary) -> void:
	if not recipes.is_empty():
		out["recipes"] = JsonUtil.names_to_array(recipes)
	if not picked.is_empty():
		out["picked"] = JsonUtil.int_dict_to_json(picked)
	if not last_rite.is_empty():
		out["last_rite"] = last_rite.duplicate()
	if sleeping_house != &"":
		out["sleeping_house"] = String(sleeping_house)
		out["sleeping_until"] = sleeping_until


func _journal_to(out: Dictionary) -> void:
	if not places_seen.is_empty():
		out["places_seen"] = JsonUtil.int_dict_to_json(places_seen)
	if not day_notes.is_empty():
		var written: Array = []
		for n: Dictionary in day_notes:
			written.append(n.duplicate())
		out["day_notes"] = written
	if not truth_elder.is_empty():
		var elders: Dictionary = {}
		for id: StringName in truth_elder:
			elders[String(id)] = String(truth_elder[id])
		out["truth_elder"] = elders


## Each only when there is something: saves stay as they were.
func _confessional_to(out: Dictionary) -> void:
	if not confessed.is_empty():
		out["confessed"] = JsonUtil.int_dict_to_json(confessed)
	if penance > 0:
		out["penance"] = penance
	if grace_day >= 0:
		out["grace_day"] = grace_day
	if not unburdens.is_empty():
		out["unburdens"] = JsonUtil.names_to_array(unburdens)
	if not lies.is_empty():
		out["lies"] = JsonUtil.names_to_array(lies)
	if not box_had.is_empty():
		out["box_had"] = JsonUtil.int_dict_to_json(box_had)
	if box_inside:
		out["box_inside"] = true
	if not crime.is_empty():
		out["crime"] = crime.duplicate()
	if mass_day >= 0:
		out["mass_day"] = mass_day
		out["mass_heard_h"] = mass_heard_h
		out["mass_spoiled"] = mass_spoiled


static func from_dict(d: Dictionary) -> RunState:
	var out: RunState = RunState.new()
	var sin_arr: Array = JsonUtil.get_array(d, "sins")
	for i: int in mini(sin_arr.size(), SIN_COUNT):
		out.sins[i] = JsonUtil.to_int(sin_arr[i])
	var ceded_arr: Array = JsonUtil.get_array(d, "last_ceded")
	for i: int in mini(ceded_arr.size(), SIN_COUNT):
		out.last_ceded[i] = JsonUtil.to_float(ceded_arr[i])
	out.marks = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "marks"))
	out.standing_hundredths = JsonUtil.get_int(d, "standing_hundredths")
	out.shadow_points = JsonUtil.get_int(d, "shadow_points")
	out.shadow_start = JsonUtil.get_int(d, "shadow_start", 1)
	var counts: Dictionary = JsonUtil.get_dict(d, "deed_counts")
	for k: Variant in counts:
		out.deed_counts[str(k)] = JsonUtil.to_int(counts[k])
	var lasts: Dictionary = JsonUtil.get_dict(d, "deed_last")
	for k: Variant in lasts:
		out.deed_last[str(k)] = JsonUtil.to_float(lasts[k])
	out.cap_totals = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "cap_totals"))
	out.murder_ire_day = JsonUtil.get_int(d, "murder_ire_day", -1)
	out.truths_found = JsonUtil.names_from_array(JsonUtil.get_array(d, "truths_found"))
	out.truths_spoken = JsonUtil.names_from_array(JsonUtil.get_array(d, "truths_spoken"))
	out.formula_halves = JsonUtil.names_from_array(JsonUtil.get_array(d, "formula_halves"))
	out.flags = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "flags"))
	out.village_fear = JsonUtil.get_float(d, "village_fear")
	out.scapegoated = JsonUtil.get_bool(d, "scapegoated")
	out.temptation_ready_at = JsonUtil.get_float(d, "temptation_ready_at")
	out.temptations_today = JsonUtil.get_int(d, "temptations_today")
	for v: Variant in JsonUtil.get_array(d, "effects"):
		if v is Dictionary:
			var e: Dictionary = v
			out.effects.append(e.duplicate(true))
	out.effect_held_s = JsonUtil.get_float(d, "effect_held_s")
	out.ending = JsonUtil.get_int(d, "ending", -1)
	out.shop_sold = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "shop_sold"))
	out.shop_sold_day = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "shop_sold_day"))
	for v: Variant in JsonUtil.get_array(d, "thefts"):
		if v is Dictionary:
			var t: Dictionary = v
			out.thefts.append(t.duplicate(true))
	for v: Variant in JsonUtil.get_array(d, "said"):
		if v is Dictionary:
			var w: Dictionary = v
			out.said.append(w.duplicate(true))
	out.voice_day = JsonUtil.get_int(d, "voice_day")
	out.voice_count = JsonUtil.get_int(d, "voice_count")
	out.voice_ear = JsonUtil.get_bool(d, "voice_ear")
	out.voice_said = JsonUtil.names_from_array(JsonUtil.get_array(d, "voice_said"))
	var running: Dictionary = JsonUtil.get_dict(d, "rumours")
	for k: Variant in running:
		if running[k] is Dictionary:
			var r: Dictionary = running[k]
			out.rumours[StringName(str(k))] = {"stage": JsonUtil.get_int(r, "stage"), "at": JsonUtil.get_float(r, "at"),
					"told_by_player": JsonUtil.get_bool(r, "told_by_player"), "heard": JsonUtil.get_int(r, "heard", -1),
					"traced": JsonUtil.get_bool(r, "traced")}
	out.known_as = StringName(str(d.get("known_as", "")))
	out.rumour_told_day = JsonUtil.get_int(d, "rumour_told_day", -1)
	out.confessed = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "confessed"))
	out.penance = JsonUtil.get_int(d, "penance")
	out.grace_day = JsonUtil.get_int(d, "grace_day", -1)
	out.unburdens = JsonUtil.names_from_array(JsonUtil.get_array(d, "unburdens"))
	out.lies = JsonUtil.names_from_array(JsonUtil.get_array(d, "lies"))
	out.box_had = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "box_had"))
	out.box_inside = JsonUtil.get_bool(d, "box_inside")
	var seen: Dictionary = JsonUtil.get_dict(d, "crime")
	if not seen.is_empty():
		out.crime = {"x": JsonUtil.get_float(seen, "x"), "y": JsonUtil.get_float(seen, "y"), "z": JsonUtil.get_float(seen, "z"),
				"at": JsonUtil.get_float(seen, "at")}
	out.mass_day = JsonUtil.get_int(d, "mass_day", -1)
	out.mass_heard_h = JsonUtil.get_float(d, "mass_heard_h")
	out.mass_spoiled = JsonUtil.get_bool(d, "mass_spoiled")
	out.seen_deeds = JsonUtil.names_from_array(JsonUtil.get_array(d, "seen_deeds"))
	out.regola = JsonUtil.get_dict(d, "regola").duplicate(true)
	out.places_seen = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "places_seen"))
	for v: Variant in JsonUtil.get_array(d, "day_notes"):
		if v is Dictionary:
			var n: Dictionary = v
			out.day_notes.append({"day": JsonUtil.get_int(n, "day"), "kind": JsonUtil.get_string(n, "kind"),
					"id": JsonUtil.get_string(n, "id")})
	var elders: Dictionary = JsonUtil.get_dict(d, "truth_elder")
	for k: Variant in elders:
		out.truth_elder[StringName(str(k))] = StringName(str(elders[k]))
	out.recipes = JsonUtil.names_from_array(JsonUtil.get_array(d, "recipes"))
	out.picked = JsonUtil.int_dict_from_json(JsonUtil.get_dict(d, "picked"))
	var rite: Dictionary = JsonUtil.get_dict(d, "last_rite")
	if not rite.is_empty():
		out.last_rite = {"id": JsonUtil.get_string(rite, "id"), "x": JsonUtil.get_float(rite, "x"), "y": JsonUtil.get_float(rite, "y"),
				"z": JsonUtil.get_float(rite, "z"), "at": JsonUtil.get_float(rite, "at"), "ok": JsonUtil.get_bool(rite, "ok")}
	out.sleeping_house = StringName(str(d.get("sleeping_house", "")))
	out.sleeping_until = JsonUtil.get_float(d, "sleeping_until", -1.0)
	return out
