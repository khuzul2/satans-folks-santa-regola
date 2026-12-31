extends TestCase
## The journal set into pages (JournalSheet): the longest run loses and cuts nothing, no heading stands at a foot, the lead is on the
## first spread, and the keys of the book are in the input map.

const YEAR: String = "Anno 1564"
const HEADS: Array[StringName] = [&"name", &"day"]


func after_each() -> void:
	Game.new_game(1)


## Every Truth, every story, note and person, sixty days, six suns, every deed.
func _long_run() -> void:
	Game.new_game(1)
	Game.state.time.day = 59
	var run: RunState = Game.state.run
	var def: JournalDef = Journal.def()
	run.shadow_points = 100000
	for line: JournalDeed in def.deeds:
		run.deed_counts["%s:x" % line.deed_id] = 2
		var deed: DeedDef = Content.deed(line.deed_id)
		if deed.cap_group != &"":
			run.cap_totals[deed.cap_group] = 100
	for story: JournalStory in def.stories:
		Game.set_flag(story.flag)
	var npcs: Array[StringName] = []
	for person: JournalPerson in def.people:
		Game.set_flag(JournalRules.met_flag(person.npc_id))
		npcs.append(person.npc_id)
	for flag: StringName in [&"heard_of_the_chains", &"heard_of_silver", &"heard_of_the_altar", &"heard_to_speak"]:
		Game.set_flag(flag)
	for id: StringName in [&"tru_chain", &"tru_dose", &"tru_letters", &"tru_names", &"tru_voices"]:
		run.truths_found.append(id)
		run.truths_spoken.append(id)
		run.truth_elder[id] = &"npc_herbalist"
	for npc: StringName in npcs:
		Game.kill_npc(npc, &"en_wolf_timber", 0)
	for day: int in range(60):
		for k: int in range(3):
			run.day_notes.append(JournalRules.note(day, JournalRules.PLACE, def.places[(day + k) % def.places.size()].id))
		run.day_notes.append(JournalRules.note(day, JournalRules.MET, npcs[day % npcs.size()]))
	Journal.sync()


func _words(text: String) -> Array[String]:
	var out: Array[String] = []
	for word: String in text.split(" ", false):
		out.append(word)
	return out


## The words of the pages of one kind as they stand, headings and blocks alike, without the page titles.
func _laid(sheet: JournalSheet, kind: StringName) -> Array[String]:
	var out: Array[String] = []
	for page: JournalSheet.Page in sheet.pages:
		if page.kind != kind and not (kind == Journal.FIRST and page.kind == Journal.NEXT):
			continue
		for item: Dictionary in page.items:
			if item.has("text"):
				out.append_array(_words(str(item["text"])))
	return out


func _check(scale: float) -> void:
	var source: Array[JournalPage] = Journal.pages()
	var sheet: JournalSheet = JournalSheet.lay_out(source, YEAR, scale)
	var column: Vector2 = JournalSheet.column()
	var headings: Dictionary[String, bool] = {}
	for page: JournalPage in source:
		var laid: Array[String] = _laid(sheet, page.kind)
		var at: int = 0
		for block: Dictionary in page.blocks:
			var style: StringName = block["style"]
			if HEADS.has(style):
				headings[str(block["text"])] = true
			var words: Array[String] = _words(str(block["text"]))
			if words.is_empty():
				continue
			# the block's words stand together and in order (the first page's overflow comes after the lead)
			var found: int = -1
			for i: int in range(0 if page.kind == Journal.FIRST or page.kind == Journal.NEXT else at, laid.size() - words.size() + 1):
				if laid.slice(i, i + words.size()) == words:
					found = i
					break
			if found < 0:
				assert_true(false, "scale %.2f: lost or cut on %s: %s" % [scale, page.kind, block["text"]])
				return
			at = found + words.size()
	var years: int = 0
	for i: int in range(sheet.pages.size()):
		var page: JournalSheet.Page = sheet.pages[i]
		var lowest: float = -1.0
		var foot: String = ""
		for item: Dictionary in page.items:
			var x: float = item["x"]
			var y: float = item["y"]
			assert_true(x >= -0.5 and y >= -0.5, "on the page")
			if item.has("mark"):
				var picture: Vector2 = item["size"]
				assert_true(x + picture.x <= column.x + 0.5 and y + picture.y <= column.y + 0.5, "mark inside, page %d" % i)
				continue
			var fs: int = item["fs"]
			var font: Font = sheet.title if item["font"] == &"title" else sheet.body
			assert_true(x + QuillHand.wide(font, str(item["text"]), fs) <= column.x + 0.5, "line inside, page %d: %s" % [i, item["text"]])
			assert_true(y + float(fs) <= column.y + 0.5, "line above the foot, page %d: %s" % [i, item["text"]])
			if str(item["text"]) == YEAR:
				years += 1
			if y > lowest:
				lowest = y
				foot = str(item["text"])
		assert_false(headings.has(foot), "scale %.2f: a lone heading at the foot of page %d: %s" % [scale, i, foot])
		if page.map != JournalSheet.Map.NONE:
			assert_eq(i % 2, 0 if page.map == JournalSheet.Map.LEFT else 1, "the map is a spread of its own, from a left page")
	assert_eq(years, 1, "the year stands once")
	assert_eq(sheet.pages[0].kind, Journal.FIRST)
	assert_eq(sheet.pages[1].kind, Journal.NEXT, "the lead is on the first spread")
	var lead: String = str(source[1].blocks[0]["text"])
	var on_right: String = ""
	for item: Dictionary in sheet.pages[1].items:
		on_right += " " + str(item.get("text", ""))
	assert_true(on_right.contains(lead.left(20)), "the lead is there: " + on_right)
	assert_eq(sheet.pages.size() % 2, 0)


func test_the_longest_run_loses_nothing() -> void:
	_long_run()
	_check(1.0)


func test_at_the_largest_and_smallest_text_size() -> void:
	_long_run()
	_check(2.0)
	_check(0.75)


func test_the_first_day() -> void:
	Game.new_game(1)
	Journal.sync()
	_check(1.0)


func test_the_days_go_from_the_latest_back_and_carry_the_date() -> void:
	_long_run()
	var days: Array[int] = []
	for page: JournalPage in Journal.pages():
		if page.kind != Journal.DAYS:
			continue
		for block: Dictionary in page.blocks:
			if block["style"] == &"day":
				days.append(block["day"])
				assert_ne(str(block["text"]), "", "a date in words")
	assert_eq(days[0], 59)
	assert_eq(days.back(), 0)
	var last: String = ""
	for block: Dictionary in Journal.pages().back().blocks:
		if block["style"] == &"day":
			last = str(block["text"])
	assert_eq(last, "3 October")


func test_the_keys_are_in_the_input_map() -> void:
	for action: StringName in [InputActions.JOURNAL, InputActions.MAP, InputActions.JOURNAL_NEXT, InputActions.JOURNAL_PREV]:
		assert_true(InputMap.has_action(action), String(action))
		assert_true(PlayerInput.ACTIONS.has(action), "read: " + String(action))
	var codes: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(InputActions.MAP):
		var key: InputEventKey = event as InputEventKey
		if key != null:
			codes.append(key.physical_keycode)
	assert_eq(codes, [KEY_M] as Array[int])
