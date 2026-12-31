extends TestCase
## The journal's builder (tools/validate/journal_build.gd): the committed files are what content_src/journal.json builds, and
## what names something that is not there is refused.


func test_the_committed_files_are_what_the_source_builds() -> void:
	var build: JournalBuild = JournalBuild.new()
	assert_true(build.build_committed(), str(build.errors))
	assert_eq(FileAccess.get_file_as_string(JournalBuild.JOURNAL_OUT), build.tres, "run tools/validate/build_journal.tscn")
	assert_eq(FileAccess.get_file_as_string(JournalBuild.JOURNAL_CSV_PATH), build.journal_csv, "journal.csv")
	var def: JournalDef = Journal.def()
	assert_eq(def.people.size(), 10)
	assert_eq(def.truth_found_keys.size(), 5)
	assert_ne(tr(def.lead_none_key), String(def.lead_none_key), "the words are loaded")


func _source() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(JournalBuild.JOURNAL_PATH))


func _errors(d: Dictionary) -> String:
	var build: JournalBuild = JournalBuild.new()
	build.build_journal(JSON.stringify(d))
	return "; ".join(build.errors)


func _first(d: Dictionary, list: String) -> Dictionary:
	var entries: Array = d[list]
	return entries[0]


func _sub(d: Dictionary, key: String) -> Dictionary:
	return d[key]


func test_what_is_not_there_is_refused() -> void:
	assert_eq(_errors(_source()), "")
	var cases: Array = [
		[func(d: Dictionary) -> void: d["extra"] = 1, "unknown key"],
		[func(d: Dictionary) -> void: _first(d, "leads")["sya"] = "x", "unknown key"],
		[func(d: Dictionary) -> void: _first(d, "leads")["if"] = [{"flag": "met_nobody"}], "sets the flag"],
		[func(d: Dictionary) -> void: _first(d, "leads")["if"] = [{"npc_dead": "npc_nobody"}], "nobody is"],
		[func(d: Dictionary) -> void: _first(d, "leads")["if"] = [{"truth": "tru_nothing"}], "no such truth"],
		[func(d: Dictionary) -> void: _first(d, "notes")["if"] = [{"deed": "deed_nothing"}], "no such deed"],
		[func(d: Dictionary) -> void: _first(d, "notes")["if"] = [{"flga": "x"}], "no known kind"],
		[func(d: Dictionary) -> void: _first(d, "stories")["npc"] = "npc_nobody", "nobody is"],
		[func(d: Dictionary) -> void: _first(d, "stories")["flag"] = "heard_nothing", "sets the flag"],
		[func(d: Dictionary) -> void: _first(d, "deeds")["id"] = "deed_nothing", "no such deed"],
		[func(d: Dictionary) -> void: _first(d, "people")["npc"] = "npc_nobody", "nobody is"],
		[func(d: Dictionary) -> void: _first(d, "places")["id"] = "poi_nowhere", "no such place"],
		[func(d: Dictionary) -> void: _first(d, "places")["told"] = [{"flag": "heard_nothing"}], "sets the flag"],
		[func(d: Dictionary) -> void: _sub(_sub(d, "days"), "truth_found").erase("tru_dose"), "has no words"],
		[func(d: Dictionary) -> void: _sub(_sub(d, "days"), "truth_found")["tru_nothing"] = "x", "unknown key"],
		[func(d: Dictionary) -> void: _sub(d, "status").erase("0"), "has no words"],
		[func(d: Dictionary) -> void: _sub(d, "date").erase("11"), "has no words"],
		[func(d: Dictionary) -> void: _sub(d, "headings")["last"] = "x", "unknown key"]]
	for case: Array in cases:
		var d: Dictionary = _source()
		var spoil: Callable = case[0]
		var words: String = case[1]
		spoil.call(d)
		var said: String = _errors(d)
		assert_true(said.contains(words), "%s: %s" % [words, said])
