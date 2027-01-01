class_name JournalBuild
extends DialogueBuild
## Turns content_src/journal.json into content/journal/journal.tres and content_src/text/journal.csv. The conditions are the
## talks' own and are written by the talk builder's code. Strict: an unknown key, person, flag that no talk or script sets,
## truth, deed or place is refused. Pure but for the content and scripts it checks against.

const JOURNAL_PATH: String = "res://content_src/journal.json"
const JOURNAL_OUT: String = "res://content/journal/journal.tres"
const JOURNAL_CSV_PATH: String = "res://content_src/text/journal.csv"
const TALKS_DIR: String = "res://content_src/dialogue"
const RUMOURS_PATH: String = "res://content_src/rumours.json"
const POIS_PATH: String = "res://content_src/world/pois.json"
const SCRIPTS_DIR: String = "res://src"
const HEADINGS: Array[String] = ["first", "next", "truths", "stories", "notes", "formulas", "people", "days", "map", "spoken", "unspoken", "dead", "year"]
const DAY_LINES: Array[String] = ["arrived", "met", "truth_spoken", "death_by_me", "death", "death_folk_by_me", "shadow", "named",
		"place", "rite", "rite_spoiled"]
const STATUSES: Array[String] = ["-2", "-1", "0", "1", "2"]
const SUNS: Array[String] = ["1", "2", "3", "4", "5", "6"]
const MONTHS: Array[String] = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "10", "11", "12"]

var tres: String = ""
var journal_csv: String = ""

var _flags: Dictionary[String, bool] = {}       # every flag a talk or a script sets
var _pois: Array[String] = []


func build_committed() -> bool:
	return build_journal(FileAccess.get_file_as_string(JOURNAL_PATH))


## `text`: the journal's JSON. Returns false when something was refused (`errors`).
func build_journal(text: String) -> bool:
	errors.clear()
	tres = ""
	journal_csv = ""
	_where = "journal.json"
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_fail("is not a JSON object")
		return false
	var d: Dictionary = parsed
	_gather_world()
	_rows.clear()
	_subs.clear()
	_spoken.clear()
	_scripts = ["journal_def", "cond"]
	_n = 0
	_dream = false
	_box = false
	_only(d, ["_comment", "status", "suns", "deeds_none", "deeds", "leads", "lead_none", "notes", "stories", "people", "places",
			"days", "date", "headings"], "the journal")
	var fields: Array[String] = []
	fields.append("status_keys = %s" % _numbered(d, "status", STATUSES, "JOURNAL_STATUS"))
	fields.append("suns_keys = %s" % _numbered(d, "suns", SUNS, "JOURNAL_SUNS"))
	fields.append("deeds_none_key = &\"%s\"" % _text("JOURNAL_DEEDS_NONE", d.get("deeds_none"), "`deeds_none`"))
	fields.append("deeds = %s" % _list("journal_deed", _deeds(d)))
	fields.append("leads = %s" % _list("journal_lead", _lines(d, "leads", true)))
	fields.append("lead_none_key = &\"%s\"" % _text("JOURNAL_LEAD_NONE", d.get("lead_none"), "`lead_none`"))
	fields.append("notes = %s" % _list("journal_lead", _lines(d, "notes", false)))
	fields.append("stories = %s" % _list("journal_story", _stories(d)))
	fields.append("people = %s" % _list("journal_person", _people(d)))
	fields.append("places = %s" % _list("journal_place", _places(d)))
	_days(d, fields)
	fields.append("date_keys = %s" % _numbered(d, "date", MONTHS, "JOURNAL_DATE"))
	var heads: Dictionary = d.get("headings", {}) if d.get("headings") is Dictionary else {}
	_only(heads, HEADINGS, "`headings`")
	var head_entries: Array[String] = []
	for name: String in HEADINGS:
		head_entries.append("&\"%s\": &\"%s\"" % [name, _text("JOURNAL_HEAD_" + name.to_upper(), heads.get(name), "heading `%s`" % name)])
	fields.append("head_keys = Dictionary[StringName, StringName]({%s})" % ", ".join(head_entries))
	var out: String = "[gd_resource type=\"Resource\" script_class=\"JournalDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"journal_def\")\nid = &\"%s\"\n" % JournalDef.ID
	out += "\n".join(fields) + "\n"
	tres = out
	journal_csv = _table()
	return errors.is_empty()


func _list(script: String, refs: Array[String]) -> String:
	if not _scripts.has(script):
		_scripts.append(script)
	var wrapped: Array[String] = []
	for sid: String in refs:
		wrapped.append("SubResource(\"%s\")" % sid)
	return "Array[ExtResource(\"%s\")]([%s])" % [script, ", ".join(wrapped)]


func _numbered(d: Dictionary, key: String, wanted: Array[String], prefix: String) -> String:
	var words: Dictionary = d.get(key, {}) if d.get(key) is Dictionary else {}
	_only(words, wanted, "`%s`" % key)
	var out: Array[String] = []
	for number: String in wanted:
		var text_key: String = "%s_%s" % [prefix, number.replace("-", "M")]
		out.append("%s: &\"%s\"" % [number, _text(text_key, words.get(number), "`%s` %s" % [key, number])])
	return "Dictionary[int, StringName]({%s})" % ", ".join(out)


func _deeds(d: Dictionary) -> Array[String]:
	var refs: Array[String] = []
	for entry: Dictionary in _objects(d, "deeds"):
		var id: String = _id(entry.get("id", ""), "a deed `id`")
		var what: String = "deed `%s`" % id
		_only(entry, ["id", "once", "more"], what)
		if not ResourceLoader.exists("res://content/deeds/%s.tres" % id):
			_fail("%s: no such deed" % what)
		var key: String = "JOURNAL_" + id.to_upper()
		refs.append(_sub("journal_deed", ["deed_id = &\"%s\"" % id,
				"once_key = &\"%s\"" % _text(key + "_ONCE", entry.get("once"), what + " `once`"),
				"more_key = &\"%s\"" % _text(key + "_MORE", entry.get("more"), what + " `more`")]))
	return refs


## `leads` and `notes`.
func _lines(d: Dictionary, key: String, leads: bool) -> Array[String]:
	var refs: Array[String] = []
	var ids: Array[String] = []
	for entry: Dictionary in _objects(d, key):
		var id: String = _id(entry.get("id", ""), "an `id` of `%s`" % key)
		var what: String = "`%s`" % id
		if ids.has(id):
			_fail("%s is there twice" % what)
		ids.append(id)
		var keys: Array[String] = ["id", "if", "say"]
		if leads:
			keys.append("needs_elder")
		_only(entry, keys, what)
		var fields: Array[String] = ["id = &\"%s\"" % id, "say_key = &\"%s\"" % _text("JOURNAL_" + id.to_upper(), entry.get("say"), what)]
		if _flag(entry, "needs_elder", what):
			fields.append("needs_elder = true")
		_check_conditions(entry, "if", what)
		_conditions(entry, fields, what)
		refs.append(_sub("journal_lead", fields))
	return refs


func _stories(d: Dictionary) -> Array[String]:
	var refs: Array[String] = []
	for entry: Dictionary in _objects(d, "stories"):
		var id: String = _id(entry.get("id", ""), "a story `id`")
		var what: String = "`%s`" % id
		_only(entry, ["id", "npc", "flag", "one", "two"], what)
		var npc: String = _person(entry.get("npc"), what)
		var flag: String = _set_flag_name(entry.get("flag"), what)
		var key: String = "JOURNAL_" + id.to_upper()
		refs.append(_sub("journal_story", ["id = &\"%s\"" % id, "npc_id = &\"%s\"" % npc, "flag = &\"%s\"" % flag,
				"one_key = &\"%s\"" % _text(key + "_ONE", entry.get("one"), what + " `one`"),
				"two_key = &\"%s\"" % _text(key + "_TWO", entry.get("two"), what + " `two`")]))
	return refs


func _people(d: Dictionary) -> Array[String]:
	var refs: Array[String] = []
	for entry: Dictionary in _objects(d, "people"):
		var npc: String = _person(entry.get("npc"), "`people`")
		var what: String = "person `%s`" % npc
		_only(entry, ["npc", "called", "met"], what)
		_set_flag_name("met_" + npc.trim_prefix("npc_"), what)
		var key: String = "JOURNAL_PERSON_" + npc.trim_prefix("npc_").to_upper()
		refs.append(_sub("journal_person", ["npc_id = &\"%s\"" % npc,
				"met_key = &\"%s\"" % _text(key, entry.get("met"), what),
				"called_key = &\"%s\"" % _text(key + "_CALLED", entry.get("called"), what + " `called`")]))
	return refs


func _places(d: Dictionary) -> Array[String]:
	var refs: Array[String] = []
	for entry: Dictionary in _objects(d, "places"):
		var id: String = _id(entry.get("id", ""), "a place `id`")
		var what: String = "place `%s`" % id
		_only(entry, ["id", "name", "short", "told"], what)
		if not _pois.has(id):
			_fail("%s: no such place in pois.json" % what)
		var key: String = "JOURNAL_PLACE_" + id.trim_prefix("poi_").to_upper()
		var fields: Array[String] = ["id = &\"%s\"" % id, "name_key = &\"%s\"" % _text(key, entry.get("name"), what + " `name`")]
		if entry.has("short"):
			fields.append("short_key = &\"%s\"" % _text(key + "_SHORT", entry.get("short"), what + " `short`"))
		_check_conditions(entry, "told", what)
		var told: Array[String] = []
		for c: Dictionary in _objects(entry, "told"):
			var sid: String = _condition(c, what)
			if not sid.is_empty():
				told.append("SubResource(\"%s\")" % sid)
		if not told.is_empty():
			fields.append("told = Array[ExtResource(\"cond\")]([%s])" % ", ".join(told))
		refs.append(_sub("journal_place", fields))
	return refs


func _days(d: Dictionary, fields: Array[String]) -> void:
	var days: Dictionary = d.get("days", {}) if d.get("days") is Dictionary else {}
	var wanted: Array[String] = DAY_LINES.duplicate()
	wanted.append("truth_found")
	_only(days, wanted, "`days`")
	var out: Array[String] = []
	for kind: String in DAY_LINES:
		out.append("&\"%s\": &\"%s\"" % [kind, _text("JOURNAL_DAY_" + kind.to_upper(), days.get(kind), "`days` " + kind)])
	fields.append("day_keys = Dictionary[StringName, StringName]({%s})" % ", ".join(out))
	var found: Dictionary = days.get("truth_found", {}) if days.get("truth_found") is Dictionary else {}
	var truths: Array[String] = []
	for f: String in DirAccess.get_files_at("res://content/truths"):
		if f.trim_suffix(".remap").ends_with(".tres"):
			truths.append(f.trim_suffix(".remap").trim_suffix(".tres"))
	truths.sort()
	_only(found, truths, "`truth_found`")
	var entries: Array[String] = []
	for id: String in truths:
		entries.append("&\"%s\": &\"%s\"" % [id, _text("JOURNAL_FOUND_" + id.to_upper(), found.get(id), "`truth_found` " + id)])
	fields.append("truth_found_keys = Dictionary[StringName, StringName]({%s})" % ", ".join(entries))


func _person(value: Variant, what: String) -> String:
	var npc: String = str(value)
	if not (npc.begins_with(SmallTalkRules.NPC) and ResourceLoader.exists("res://content/actors/%s.tres" % npc)):
		_fail("%s: nobody is `%s`" % [what, npc])
	return npc


func _set_flag_name(value: Variant, what: String) -> String:
	var flag: String = str(value)
	if not _flags.has(flag):
		_fail("%s: no talk or script sets the flag `%s`" % [what, flag])
	return flag


## What the talk builder takes on trust: that the flag is set somewhere and that who and what is named exists.
func _check_conditions(d: Dictionary, key: String, what: String) -> void:
	for c: Dictionary in _objects(d, key):
		if c.has("flag"):
			_set_flag_name(c["flag"], what)
		if c.has("npc_dead"):
			_person(c["npc_dead"], what)
		if c.has("truth") and str(c["truth"]) != "any" and not ResourceLoader.exists("res://content/truths/%s.tres" % c["truth"]):
			_fail("%s: no such truth `%s`" % [what, c["truth"]])
		if c.has("deed") and not ResourceLoader.exists("res://content/deeds/%s.tres" % c["deed"]):
			_fail("%s: no such deed `%s`" % [what, c["deed"]])


func _gather_world() -> void:
	_flags.clear()
	_pois.clear()
	var pois: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	if pois is Dictionary:
		var root: Dictionary = pois
		for entry: Variant in JsonUtil.get_array(root, "pois"):
			var poi: Dictionary = entry
			_pois.append(JsonUtil.get_string(poi, "id"))
	for f: String in DirAccess.get_files_at(TALKS_DIR):
		if f.ends_with(".json"):
			_flags_of_talk(JSON.parse_string(FileAccess.get_file_as_string(TALKS_DIR.path_join(f))))
	_flags_of_scripts(SCRIPTS_DIR)
	_rumour_about.clear()
	if FileAccess.file_exists(RUMOURS_PATH):        # so that a condition may name a rumour
		_rumours(FileAccess.get_file_as_string(RUMOURS_PATH))
		files.clear()
		_where = "journal.json"


func _flags_of_talk(value: Variant) -> void:
	if value is Array:
		for item: Variant in value:
			_flags_of_talk(item)
	elif value is Dictionary:
		var d: Dictionary = value
		for item: Variant in d.values():
			_flags_of_talk(item)
		var effects: Array = d.get("do", []) if d.get("do") is Array else []
		for e: Variant in effects:
			if e is Dictionary:
				var effect: Dictionary = e
				if effect.has("flag"):
					_flags[str(effect["flag"])] = true


## Flags that a script sets by name: `set_flag(&"x"` and constants named for a flag.
func _flags_of_scripts(dir_path: String) -> void:
	for sub: String in DirAccess.get_directories_at(dir_path):
		_flags_of_scripts(dir_path.path_join(sub))
	var pattern: RegEx = RegEx.create_from_string("(?:set_flag\\(|const (?:\\w*FLAG\\w*|MET_\\w+): StringName = )&\"(\\w+)\"")
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".gd"):
			for found: RegExMatch in pattern.search_all(FileAccess.get_file_as_string(dir_path.path_join(f))):
				_flags[found.get_string(1)] = true
