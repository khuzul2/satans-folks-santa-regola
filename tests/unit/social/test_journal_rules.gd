extends TestCase
## The journal without a scene (game-design.md 14): what each page holds, the one next lead, what the statics write down and
## what a save keeps of it.

## Whom each lead sends the player to. `lead_speak` and `lead_speak_alone` send them to an elder who lives (needs_elder).
const SENDS_TO: Dictionary = {
	"JOURNAL_LEAD_SLEEP": [&"npc_innkeeper"],
	"JOURNAL_LEAD_SPEAK": [], "JOURNAL_LEAD_SPEAK_ALONE": [], "JOURNAL_LEAD_NONE": [],
	"JOURNAL_LEAD_SPEAK_UNSURE": [&"npc_housekeeper"], "JOURNAL_LEAD_SPEAK_UNSURE_2": [&"npc_herbalist"],
	"JOURNAL_LEAD_NAMES_ASK": [&"npc_housekeeper"], "JOURNAL_LEAD_NAMES": [&"npc_housekeeper"],
	"JOURNAL_LEAD_CHAIN_ASK": [&"npc_blacksmith"], "JOURNAL_LEAD_CHAIN": [&"npc_blacksmith"],
	"JOURNAL_LEAD_DOSE_ASK": [&"npc_herbalist"], "JOURNAL_LEAD_DOSE": [&"npc_herbalist"],
	"JOURNAL_LEAD_LETTERS_ASK": [&"npc_hunter"], "JOURNAL_LEAD_LETTERS": [&"npc_hunter"],
	"JOURNAL_LEAD_VOICES_ASK": [&"npc_priest"], "JOURNAL_LEAD_VOICES": [&"npc_priest"],
}
const TRUTHS: Array[StringName] = [&"tru_chain", &"tru_dose", &"tru_letters", &"tru_names", &"tru_voices"]

var _def: JournalDef


func before_each() -> void:
	Game.new_game(1)
	_def = Journal.def()


func after_each() -> void:
	Game.new_game(1)


func _flags(names: Array[StringName]) -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for n: StringName in names:
		out[n] = 1
	return out


func _lead_is_sound(facts: TalkFacts) -> bool:
	var key: StringName = JournalRules.lead_key(_def, facts)
	if key == &"" or not SENDS_TO.has(String(key)):
		return false
	if (key == &"JOURNAL_LEAD_SPEAK" or key == &"JOURNAL_LEAD_SPEAK_ALONE") and not JournalRules.elder_lives(facts.dead):
		return false
	var targets: Array = SENDS_TO[String(key)]
	return not targets.any(func(id: StringName) -> bool: return facts.dead.has(id))


## Every combination of dead key persons whom a lead may name, of the Truths (unknown, found, spoken) and of what was heard.
func test_the_next_lead_never_points_to_somebody_known_to_be_dead_and_is_never_empty() -> void:
	var named: Array[StringName] = []
	for targets: Array in SENDS_TO.values():
		for id: StringName in targets:
			if not named.has(id):
				named.append(id)
	for id: StringName in JournalRules.ELDERS:
		if not named.has(id):
			named.append(id)
	var heard: Array[StringName] = [&"heard_to_speak", &"heard_she_reads", &"heard_three_hammered", &"heard_of_the_jug",
			&"heard_wax_foot", &"heard_he_reads", &"met_innkeeper"]
	var flag_sets: Array[Dictionary] = [_flags([]), _flags([&"met_innkeeper"]), _flags(heard), _flags([&"heard_to_speak"])]
	var bad: Array[String] = []
	var seen: Dictionary[StringName, bool] = {}
	var facts: TalkFacts = TalkFacts.new()
	for who: int in range(1 << named.size()):
		facts.dead = {}
		for i: int in range(named.size()):
			if who & (1 << i) != 0:
				facts.dead[named[i]] = true
		for state: int in range(int(pow(3.0, TRUTHS.size()))):
			facts.truths_found = []
			facts.truths_spoken = []
			var rest: int = state
			for id: StringName in TRUTHS:
				if rest % 3 >= 1:
					facts.truths_found.append(id)
				if rest % 3 == 2:
					facts.truths_spoken.append(id)
				rest = floori(rest / 3.0)
			for flags: Dictionary in flag_sets:
				facts.flags.assign(flags)
				seen[JournalRules.lead_key(_def, facts)] = true
				if not _lead_is_sound(facts) and bad.size() < 5:
					bad.append("%s dead=%s found=%s flags=%s" % [JournalRules.lead_key(_def, facts), facts.dead.keys(),
							facts.truths_found, flags.keys()])
	assert_eq(bad, [] as Array[String])
	for key: String in SENDS_TO:
		assert_true(seen.has(StringName(key)), key + " is reached")
	# whoever of the ten is dead
	facts.flags = _flags(heard)
	facts.truths_spoken = []
	facts.truths_found = TRUTHS.duplicate()
	for who: int in range(1 << _def.people.size()):
		facts.dead = {}
		for i: int in range(_def.people.size()):
			if who & (1 << i) != 0:
				facts.dead[_def.people[i].npc_id] = true
		if not _lead_is_sound(facts):
			assert_true(false, "dead=%s" % [facts.dead.keys()])
			return


func test_status_suns_and_the_deeds_that_darkened_it() -> void:
	assert_eq(JournalRules.status_key(_def, -2), &"JOURNAL_STATUS_M2")
	assert_eq(JournalRules.status_key(_def, 2), &"JOURNAL_STATUS_2")
	assert_eq(JournalRules.suns_key(_def, 6), &"JOURNAL_SUNS_6")
	var defs: Dictionary[StringName, DeedDef] = {}
	for line: JournalDeed in _def.deeds:
		defs[line.deed_id] = Content.deed(line.deed_id)
	var counts: Dictionary[String, int] = {"deed_murder:amb_01": 1, "deed_execution_ire:amb_01": 2, "deed_ritual_first:x": 1}
	var totals: Dictionary[StringName, int] = {}
	assert_eq(JournalRules.deed_keys(_def, defs, counts, totals),
			[&"JOURNAL_DEED_MURDER_ONCE", &"JOURNAL_DEED_RITUAL_FIRST_ONCE"] as Array[StringName],
			"an execution nobody saw gave nothing")
	counts["deed_murder:amb_02"] = 1
	totals[&"execution_ire"] = 4
	assert_eq(JournalRules.deed_keys(_def, defs, counts, totals),
			[&"JOURNAL_DEED_MURDER_MORE", &"JOURNAL_DEED_EXECUTION_IRE_ONCE", &"JOURNAL_DEED_RITUAL_FIRST_ONCE"] as Array[StringName])
	counts["deed_ritual_new:y"] = 1
	counts["deed_ritual_repeat:x"] = 2
	var keys: Array[StringName] = JournalRules.deed_keys(_def, defs, counts, totals)
	assert_true(keys.has(&"JOURNAL_DEED_RITUAL_NEW_ONCE") and keys.has(&"JOURNAL_DEED_RITUAL_REPEAT_MORE"), str(keys))


func test_notes_stories_people_and_places() -> void:
	var facts: TalkFacts = TalkFacts.new()
	assert_eq(JournalRules.note_keys(_def, facts).size(), 0)
	assert_eq(JournalRules.stories(_def, facts).size(), 0)
	assert_eq(JournalRules.met_people(_def, facts).size(), 0)
	facts.flags = _flags([&"heard_of_silver", &"heard_wax_foot", &"met_hunter"])
	assert_eq(JournalRules.note_keys(_def, facts), [&"JOURNAL_NOTE_SILVER"] as Array[StringName])
	assert_eq(JournalRules.stories(_def, facts)[0].id, &"story_hunter")
	assert_eq(JournalRules.met_people(_def, facts)[0].npc_id, &"npc_hunter")
	var cave: JournalPlace = null
	for place: JournalPlace in _def.places:
		if place.id == &"poi_plague_cave":
			cave = place
	assert_eq(JournalRules.place_state(cave, false, TalkFacts.new()), JournalRules.PlaceState.UNKNOWN)
	assert_eq(JournalRules.place_state(cave, false, facts), JournalRules.PlaceState.TOLD, "any one of what tells of it")
	assert_eq(JournalRules.place_state(cave, true, facts), JournalRules.PlaceState.VISITED)
	assert_eq(JournalRules.truth_ids([&"tru_voices", &"tru_chain"], [&"tru_dose"]),
			[&"tru_chain", &"tru_dose", &"tru_voices"] as Array[StringName])


func test_what_can_come_again_is_capped_and_days_go_oldest_first() -> void:
	var notes: Array[Dictionary] = [JournalRules.note(0, JournalRules.ARRIVED)]
	for day: int in range(1, 11):
		JournalRules.add_note(notes, JournalRules.note(day, JournalRules.DEATH_FOLK, &"amb_01"), 3)
	assert_eq(notes.size(), 4, "the arrival and the newest three")
	JournalRules.add_note(notes, JournalRules.note(2, JournalRules.MET, &"npc_priest"), 3)
	var days: Array[Array] = JournalRules.by_day(notes)
	assert_eq(days.map(func(d: Array) -> int: return d[0]["day"]), [0, 2, 8, 9, 10])


func _kinds() -> Array[String]:
	var out: Array[String] = []
	for n: Dictionary in Game.state.run.day_notes:
		out.append("%d %s %s" % [n["day"], n["kind"], n["id"]])
	return out


func test_a_rite_done_and_a_rite_spoiled_are_named_in_the_days() -> void:
	Journal.note_rite(false, Rites.SMALL_HOURS)
	Journal.note_rite(true, &"plc_home_smith")
	var lines: Array[String] = []
	for page: JournalPage in Journal.pages():
		if page.kind == Journal.DAYS:
			for block: Dictionary in page.blocks:
				lines.append(str(block["text"]))
	var all: String = " / ".join(lines)
	assert_true(all.contains(tr(&"JOURNAL_DAY_RITE_SPOILED")), all)
	assert_true(all.contains(tr(&"JOURNAL_DAY_RITE").format({"name": tr(&"RITE_HOUSE_SMITH")})), all)
	assert_ne(tr(&"JOURNAL_DAY_RITE"), "JOURNAL_DAY_RITE")


func test_the_statics_write_each_thing_once() -> void:
	Journal.sync()
	Journal.sync()
	assert_eq(_kinds(), ["0 arrived "] as Array[String])
	Game.set_flag(&"met_priest")
	Soul.find_truth(&"tru_names")
	Soul.speak_truth(&"tru_names", &"npc_priest")
	Game.state.run.shadow_points = ShadowRules.points_for_level(3, Soul.shadow_tuning)
	Game.state.run.truth_elder[&"tru_names"] = &"npc_priest"
	Game.state.run.known_as = &"rum_butcher"
	Journal.sync()
	Journal.sync()
	assert_eq(_kinds(), ["0 arrived ", "0 met npc_priest", "0 truth_found tru_names", "0 truth_spoken tru_names",
			"0 shadow 3", "0 named rum_butcher"] as Array[String])


func test_a_death_unseen_is_written_the_next_morning() -> void:
	Game.kill_npc(&"npc_baker", &"en_wolf_timber", 0)
	Journal.sync()
	assert_false(Journal.knows_dead(&"npc_baker"), "nobody has told the player yet")
	Game.state.time.day += 1
	Journal.sync()
	assert_eq(_kinds(), ["0 arrived ", "1 death npc_baker"] as Array[String])
	Journal.note_killing(&"npc_baker")
	Journal.note_body(&"npc_baker")
	assert_eq(_kinds().size(), 2, "written once")


func test_a_body_seen_and_a_killing_are_written_at_once() -> void:
	Game.kill_npc(&"npc_baker", &"en_wolf_timber", 0)
	Journal.note_body(&"npc_baker")
	Game.kill_npc(&"npc_priest", &"player", 1)
	Journal.note_killing(&"npc_priest")
	Journal.note_killing(&"amb_12")
	assert_eq(_kinds(), ["0 death npc_baker", "0 death_by_me npc_priest", "0 death_folk_by_me amb_12"] as Array[String])


func test_who_died_before_this_run_is_no_news() -> void:
	Game.state.valley.dead_npcs[&"npc_baker"] = 3
	Game.state.run.flags[ValleyCalendar.RUN_START] = 5
	Game.state.time.day = 6
	Journal.sync()
	assert_eq(_kinds(), ["5 arrived "] as Array[String])


func test_a_place_is_seen_from_its_edge() -> void:
	Journal.see_place(Vector3(0.0, 0.0, 470.0))
	assert_true(Game.state.run.places_seen.has(&"poi_arrival"))
	assert_false(JournalRules.has_note(Game.state.run.day_notes, JournalRules.PLACE), "the arrival's line says it")
	Journal.see_place(Vector3(46.0 + 10.0 + Journal.tuning().place_margin_m + 0.5, 0.0, 22.0))
	assert_false(Game.state.run.places_seen.has(&"poi_smith"))
	Journal.see_place(Vector3(46.0 + 10.0, 0.0, 22.0))
	Journal.see_place(Vector3(46.0, 0.0, 22.0))
	assert_eq(Game.state.run.places_seen.get(&"poi_smith", -1), 0)
	assert_eq(Game.state.run.day_notes.filter(func(n: Dictionary) -> bool: return n["id"] == "poi_smith").size(), 1)


func test_the_save_holds_it_and_an_old_save_loads() -> void:
	var run: RunState = Game.state.run
	var empty: Dictionary = run.to_dict()
	for key: String in ["places_seen", "day_notes", "truth_elder"]:
		assert_false(empty.has(key), key + " is left out while empty")
	var old: RunState = RunState.from_dict(empty)
	assert_eq(old.day_notes.size() + old.places_seen.size() + old.truth_elder.size(), 0)
	run.places_seen[&"poi_inn"] = 2
	run.day_notes.append(JournalRules.note(2, JournalRules.MET, &"npc_priest"))
	run.truth_elder[&"tru_names"] = &"npc_priest"
	var back: RunState = GameState.from_json(Game.state.to_json()).run
	assert_eq(back.places_seen, run.places_seen)
	assert_eq(back.day_notes, run.day_notes)
	assert_eq(back.truth_elder, run.truth_elder)


func _page(pages: Array[JournalPage], kind: StringName) -> JournalPage:
	for p: JournalPage in pages:
		if p.kind == kind:
			return p
	return null


func _texts(page: JournalPage, style: StringName) -> Array[String]:
	var out: Array[String] = []
	for block: Dictionary in page.blocks:
		if block["style"] == style:
			out.append(block["text"])
	return out


func test_the_pages_in_their_order_and_in_words() -> void:
	var pages: Array[JournalPage] = Journal.pages()
	assert_eq(pages.map(func(p: JournalPage) -> StringName: return p.kind), [&"first", &"next"], "a new book")
	assert_eq(_texts(pages[0], &"deed").size(), 1, "nothing made it darker")
	Game.set_flag(&"met_priest")
	Game.set_flag(&"heard_page_swept")
	Game.set_flag(&"heard_of_silver")
	Soul.find_truth(&"tru_names")
	Soul.speak_truth(&"tru_names", &"npc_priest")
	Game.state.run.truth_elder[&"tru_names"] = &"npc_priest"
	Game.state.run.known_as = &"rum_butcher"
	Journal.sync()
	Game.kill_npc(&"npc_priest", &"player", 1)
	Journal.note_killing(&"npc_priest")
	Journal.see_place(Vector3(18.0, 0.0, 92.0))
	pages = Journal.pages()
	assert_eq(pages.map(func(p: JournalPage) -> StringName: return p.kind),
			[&"first", &"next", &"truths", &"stories", &"notes", &"people", &"days"])
	for p: JournalPage in pages:
		assert_ne(tr(p.title_key), String(p.title_key))
		for block: Dictionary in p.blocks:
			var text: String = block["text"]
			assert_false(text.begins_with("JOURNAL_") or text.begins_with("TRU_") or text.contains("{"), "%s: %s" % [p.kind, text])
			var style: StringName = block["style"]
			assert_true(style == &"day" or not text.is_empty(), "%s has an empty %s" % [p.kind, style])
	var priest: String = tr(&"JOURNAL_PERSON_PRIEST_CALLED")
	assert_true(_texts(_page(pages, &"truths"), &"aside")[0].contains(priest), "said to him")
	assert_eq(_texts(_page(pages, &"people"), &"dead").size(), 1)
	var days: Array[String] = _texts(_page(pages, &"days"), &"line")
	assert_true(days.any(func(l: String) -> bool: return l.contains(tr(&"RUM_BUTCHER_NAME"))), str(days))
	assert_eq(_page(pages, &"first").blocks[1]["count"], Soul.shadow())
	var inn: Array[Dictionary] = Journal.places().filter(func(p: Dictionary) -> bool: return p["id"] == &"poi_inn")
	assert_eq(inn[0]["state"], JournalRules.PlaceState.VISITED)


func _lead_said() -> String:
	return _texts(_page(Journal.pages(), &"next"), &"lead")[0]


func test_the_lead_and_the_quill_do_not_give_away_a_death_unseen() -> void:
	var said: String = _lead_said()
	assert_eq(said, tr(&"JOURNAL_LEAD_SLEEP"))
	Game.kill_npc(&"npc_innkeeper", &"en_wolf_timber", 0)
	Journal.sync()
	assert_eq(_lead_said(), said, "nobody has told the player")
	assert_false(Journal._keys().has([Journal.NEXT, &"JOURNAL_LEAD_NONE"]), "nor does the quill")
	Game.state.time.day += 1
	Journal.sync()
	assert_ne(_lead_said(), said, "the next morning it is known")


func test_who_died_before_this_run_is_not_pointed_to() -> void:
	Game.state.valley.dead_npcs[&"npc_innkeeper"] = 3
	Game.state.run.flags[ValleyCalendar.RUN_START] = 5
	Game.state.time.day = 6
	assert_ne(_lead_said(), tr(&"JOURNAL_LEAD_SLEEP"))


func test_only_a_leading_the_of_a_place_is_written_small() -> void:
	Journal.see_place(Vector3(-332.0, 0.0, -306.0))
	Journal.see_place(Vector3(46.0, 0.0, 22.0))
	var lines: Array[String] = _texts(_page(Journal.pages(), &"days"), &"line")
	for place: JournalPlace in _def.places:
		if place.id != &"poi_madman" and place.id != &"poi_smith":
			continue
		var name: String = tr(place.name_key)
		assert_false(name.contains("Mestema"), "the player may not know the name yet")
		var written: String = "the " + name.substr(4) if name.begins_with("The ") else name
		assert_true(lines.any(func(l: String) -> bool: return l.contains(written)), "%s in %s" % [written, lines])
	assert_eq(Journal._in_a_sentence("Saint Romedio's"), "Saint Romedio's")
	assert_eq(Journal._in_a_sentence("The inn"), "the inn")


func _sigs(source: Array[JournalPage]) -> Array[int]:
	var sheet: JournalSheet = JournalSheet.lay_out(source, "1", 1.0)
	var out: Array[int] = []
	for page: JournalSheet.Page in sheet.pages:
		out.append_array(page.sigs)
	out.sort()
	return out


func test_a_block_is_the_same_block_in_other_words() -> void:
	for flag: StringName in [&"met_priest", &"heard_page_swept", &"heard_of_silver"]:
		Game.set_flag(flag)
	Journal.sync()
	var english: Array[int] = _sigs(Journal.pages())
	var other: Array[JournalPage] = Journal.pages()
	for page: JournalPage in other:
		for block: Dictionary in page.blocks:
			block["text"] = str(block["text"]) + " altrimenti"
	assert_eq(_sigs(other), english)


## Journal._facts() reads only what these ask.
func test_the_journal_asks_only_flags_truths_deeds_and_the_dead() -> void:
	var all: Array = []
	for lead: JournalLead in _def.leads + _def.notes:
		all.append_array(lead.conditions)
	for place: JournalPlace in _def.places:
		all.append_array(place.told)
	assert_false(all.is_empty())
	for c: Variant in all:
		assert_true(c is CondFlag or c is CondTruth or c is CondDeed or c is CondNpcDead, str(c))
