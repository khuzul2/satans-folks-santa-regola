class_name DialogueBuild
extends RefCounted
## Turns content_src/dialogue/*.json into dlg_*.tres and one dialogue.csv (studio/talk/plan.md). Pure: text in, text out, so
## that a test can compare with the committed files. The files are written as text, without uid lines.
## The `said` conditions name answers of other files, so every talk is read before any is built.
## The rules of a conversation (a way out, at most four answers, nothing done in a dream) are content_check.gd's, on the
## built resources; here only what cannot be built is refused.

const SOURCE_DIR: String = "res://content_src/dialogue"
const OUT_DIR: String = "res://content/dialogue"
const CSV_PATH: String = "res://content_src/text/dialogue.csv"
const CONTRACTS: String = "res://src/contracts/"
const SINS: Dictionary[String, int] = {"ire": Enums.Sin.IRE, "lust": Enums.Sin.LUST, "avarice": Enums.Sin.AVARICE, "pride": Enums.Sin.PRIDE}

const SMALL_TALK_FILE: String = "small_talk.json"      # beside the folder of the talks
const SMALL_CSV_PATH: String = "res://content_src/text/small_talk.csv"
const VOICE_FILE: String = "voice.json"                # beside the folder of the talks
const VOICE_CSV_PATH: String = "res://content_src/text/voice.csv"
const RUMOURS_FILE: String = "rumours.json"            # beside the folder of the talks
const RUMOURS_CSV_PATH: String = "res://content_src/text/rumours.csv"
const REGOLA_FILE: String = "regola.json"              # beside the folder of the talks
const REGOLA_CSV_PATH: String = "res://content_src/text/regola.csv"
const REGOLA_CLASSES: Array[String] = ["man", "woman", "old"]
const BOX_KINDS: Array[String] = ["guilt", "stain", "sins", "brink", "penance"]        # conditions of the confessional
const BOX_EFFECTS: Array[String] = ["confess", "grace", "penance", "unburden", "by_morning"]
const STARTED_OTHERWISE: Array[String] = ["rum_flour"]     # a rumour about the player that no deed starts
const WEATHERS: Array[String] = ["clear", "fog", "rain", "storm", "drizzle"]     # order of Enums.Weather

var errors: Array[String] = []
var files: Dictionary[String, String] = {}      # "<dialogue id>.tres" -> text
var csv: String = ""
var small_csv: String = ""                      # "" = no small talk source beside the folder
var voice_csv: String = ""                      # "" = no voice source beside the folder
var rumours_csv: String = ""                    # "" = no rumour source beside the folder
var regola_csv: String = ""                     # "" = no Regola source beside the folder

var _rows: Dictionary[String, String] = {}      # text key -> words
var _subs: Array[String] = []
var _scripts: Array[String] = []                # contract scripts the file in hand needs, by file name
var _where: String = ""
var _n: int = 0
var _by_id: Dictionary[String, Dictionary] = {}      # node id -> its source, of the talk in hand
var _answers: Dictionary[String, Array] = {}         # node id -> the sub ids of its choices, built once
var _talks: Dictionary[String, Dictionary] = {}      # file name without .json -> its source, for `said`
var _spoken: Array[String] = []                      # the truths the talk in hand speaks, for `truth: any`
var _rumour_about: Dictionary[String, String] = {}   # rumour id -> `about`
var _regola_talk: Array[Dictionary] = []             # the small talk that the Regola brings
var _dream: bool = false                             # the talk in hand is one of the dream
var _box: bool = false                               # ...or one heard in the confessional


## Every .json of a folder. Returns false when something was refused (`errors`).
func build_dir(dir_path: String) -> bool:
	var sources: Dictionary[String, String] = {}
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".json"):
			sources[f] = FileAccess.get_file_as_string(dir_path.path_join(f))
	return build(sources, _beside(dir_path, SMALL_TALK_FILE), _beside(dir_path, VOICE_FILE), _beside(dir_path, RUMOURS_FILE),
			_beside(dir_path, REGOLA_FILE))


static func _beside(dir_path: String, file_name: String) -> String:
	var path: String = dir_path.get_base_dir().path_join(file_name)
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


## `sources`: file name -> JSON text. `small_talk`, `voice`, `rumours` and `regola`: the text of those .json files, "" = none.
func build(sources: Dictionary[String, String], small_talk: String = "", voice: String = "", rumours: String = "",
		regola: String = "") -> bool:
	errors.clear()
	files.clear()
	_rows.clear()
	_rumour_about.clear()
	_dream = false
	rumours_csv = ""
	if not rumours.is_empty():                  # first: the talks name rumours
		_rumours(rumours)
		rumours_csv = _table()
		_rows.clear()
	var names: Array[String] = []
	names.assign(sources.keys())
	names.sort()
	_talks.clear()
	for name: String in names:
		_where = name
		var parsed: Variant = JSON.parse_string(sources[name])
		if parsed is Dictionary:
			var whole: Dictionary = parsed
			_talks[name.trim_suffix(".json")] = whole
		else:
			_fail("is not a JSON object")
	for stem: String in _talks:
		_where = stem + ".json"
		_dialogue(_talks[stem])
	csv = _table()
	_dream = false
	_box = false
	regola_csv = ""
	_regola_talk.clear()
	if not regola.is_empty():                   # before small talk: what is said after it joins that
		_rows.clear()
		_regola(regola)
		regola_csv = _table()
	small_csv = ""
	if not small_talk.is_empty():
		_rows.clear()
		_small_talk(small_talk)
		small_csv = _table()
	voice_csv = ""
	if not voice.is_empty():
		_rows.clear()
		_mouths(voice)
		voice_csv = _table()
	return errors.is_empty()


func _table() -> String:
	var keys: Array[String] = []
	keys.assign(_rows.keys())
	keys.sort()
	var out: String = "keys,en\n"
	for key: String in keys:
		out += "%s,%s\n" % [key, _cell(_rows[key])]
	return out


func _fail(what: String) -> void:
	errors.append("%s: %s" % [_where, what])


func _cell(words: String) -> String:
	if words.contains(",") or words.contains("\"") or words.contains("\n"):
		return "\"%s\"" % words.replace("\"", "\"\"")
	return words


func _only(d: Dictionary, keys: Array[String], what: String) -> void:
	for k: Variant in d:
		if not keys.has(str(k)) and not (what == "the file" and str(k) == "box"):
			_fail("%s has an unknown key `%s`" % [what, k])


func _id(value: Variant, what: String) -> String:
	var s: String = str(value)
	if not (value is String) or not s.is_valid_ascii_identifier() or s != s.to_lower():
		_fail("%s must be a snake_case id, got `%s`" % [what, s])
	return s


func _objects(d: Dictionary, key: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var list: Variant = d.get(key, [])
	if not (list is Array):
		_fail("`%s` must be a list" % key)
		return out
	for item: Variant in list:
		if item is Dictionary:
			out.append(item)
		else:
			_fail("`%s` holds something that is not an object" % key)
	return out


func _dialogue(d: Dictionary) -> void:
	_only(d, ["id", "npc", "start", "name", "dream", "nodes", "fallout", "enough", "shut", "last"], "the file")
	var id: String = _id(d.get("id", ""), "`id`")
	var npc: String = _id(d.get("npc", ""), "`npc`")
	var start: String = _id(d.get("start", ""), "`start`")
	var dream: bool = d.get("dream", false) == true
	_dream = dream
	_box = d.has("box")
	if _box and (dream or not ConfessionalRules.VOICES.has(StringName(str(d["box"])))):
		_fail("`box` is `priest`, `unholy` or `guest`, and no dream")
	if not id.begins_with("dlg_"):
		_fail("`id` must begin with dlg_")
	if files.has(id + ".tres"):
		_fail("`%s` is built twice" % id)
	_subs.clear()
	_scripts = ["dialogue_def", "dialogue_node", "dialogue_choice", "cond", "eff"]
	_n = 0
	var node_ids: Array[String] = []
	_by_id.clear()
	_answers.clear()
	for node: Dictionary in _objects(d, "nodes"):
		node_ids.append(_id(node.get("id", ""), "a node `id`"))
		_by_id[str(node.get("id", ""))] = node
	_spoken.clear()
	_collect_spoken(d)
	_spoken.sort()
	var refs: Array[String] = []
	var seen: Array[String] = []
	for node: Dictionary in _objects(d, "nodes"):
		var nid: String = str(node.get("id", ""))
		if seen.has(nid):
			_fail("node `%s` is there twice" % nid)
		seen.append(nid)
		refs.append("SubResource(\"%s\")" % _node(id, nid, node, node_ids, dream))
	if not node_ids.has(start):
		_fail("`start` names no node: `%s`" % start)
	var outside: Array[String] = _outside_the_talk(d, id, dream)      # its sub resources go before [resource]
	var out: String = "[gd_resource type=\"Resource\" script_class=\"DialogueDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"dialogue_def\")\nid = &\"%s\"\nnpc_id = &\"%s\"\nstart_id = &\"%s\"\n" % [id, npc, start]
	if dream:
		out += "dream = true\n"
	if d.has("name"):
		out += "name_key = &\"%s\"\n" % _name_key(d["name"])
	out += "nodes = Array[ExtResource(\"dialogue_node\")]([%s])\n" % ", ".join(refs)
	out += _fallout(d, id, dream)
	for field: String in outside:
		out += field + "\n"
	if _box:
		out += "box = &\"%s\"\n" % d["box"]
	files[id + ".tres"] = out


## Every `speak_truth` anywhere in the talk, into `_spoken`.
func _collect_spoken(value: Variant) -> void:
	if value is Array:
		for item: Variant in value:
			_collect_spoken(item)
	elif value is Dictionary:
		var d: Dictionary = value
		if d.has("speak_truth") and not _spoken.has(str(d["speak_truth"])):
			_spoken.append(str(d["speak_truth"]))
		for item: Variant in d.values():
			_collect_spoken(item)


## `name`: the key of the speaker's name in this talk, a word of another table; the content check looks it up.
func _name_key(value: Variant) -> String:
	var s: String = str(value)
	if not (value is String) or not s.is_valid_ascii_identifier() or s != s.to_upper():
		_fail("`name` must be a text key in capitals, got `%s`" % s)
	return s


## `enough`, `shut` and `last`: what a waking talk says besides its lines. A dream talk has none of them.
func _outside_the_talk(d: Dictionary, id: String, dream: bool) -> Array[String]:
	var out: Array[String] = []
	if dream or _box:
		for k: String in ["enough", "shut", "last"] + (["fallout"] if _box else []):
			if d.has(k):
				_fail("`%s` is not for a %s talk" % [k, "dream" if dream else "box"])
		return out
	out.append("enough_key = &\"%s\"" % _text(id.to_upper() + DialogueRules.ENOUGH_SUFFIX, d.get("enough"), "`enough`"))
	out.append("shut_key = &\"%s\"" % _text(id.to_upper() + DialogueRules.SHUT_SUFFIX, d.get("shut"), "`shut`"))
	var lines: Array[Dictionary] = _objects(d, "last")
	if lines.is_empty() or lines[lines.size() - 1].has("if"):
		_fail("`last` must be a list whose last entry has no `if`")
	var refs: Array[String] = []
	var index: int = 0
	for line: Dictionary in lines:
		index += 1
		var what: String = "`last` %d" % index
		_only(line, ["say", "if"], what)
		var key: String = "%s%s%d" % [id.to_upper(), DialogueRules.LAST_MARK, index]
		var fields: Array[String] = ["text_key = &\"%s\"" % _text(key, line.get("say"), what)]
		_conditions(line, fields, what)
		refs.append("SubResource(\"%s\")" % _sub("dialogue_choice", fields))
	out.append("last = Array[ExtResource(\"dialogue_choice\")]([%s])" % ", ".join(refs))
	return out


## Small talk (studio/talk/plan.md "Small talk"): one SmallTalkDef and its own table. A key stands for who and words, not for
## the place in the file, so that a new line does not rename the others.
func _small_talk(text: String) -> void:
	_where = SMALL_TALK_FILE
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_fail("is not a JSON object")
		return
	var d: Dictionary = parsed
	_only(d, ["_comment", "lines"], "the file")
	_subs.clear()
	_spoken.clear()
	_scripts = ["small_talk_def", "small_talk_line", "cond"]
	_n = 0
	var refs: Array[String] = []
	var said: Dictionary[String, Array] = {}      # words -> everybody who has them
	var plain: Dictionary[String, bool] = {}      # class -> has a line without conditions to be spoken to with
	var index: int = 0
	for line: Dictionary in _objects(d, "lines"):
		index += 1
		var what: String = "line %d" % index
		_only(line, ["who", "greet", "first", "if", "say"], what)
		var who: Array[String] = _who(line.get("who"), what)
		var words: String = str(line.get("say", ""))
		var others: Array = said.get_or_add(words, [])
		if who.any(func(w: String) -> bool: return others.has(w)):
			_fail("%s is there twice for the same people: %s" % [what, words])
		others.append_array(who)
		var greet: bool = _flag(line, "greet", what)
		var fields: Array[String] = ["who = Array[StringName]([%s])" % ", ".join(who.map(func(w: String) -> String: return "&\"%s\"" % w))]
		if greet:
			fields.append("greet = true")
		if _flag(line, "first", what):
			fields.append("first = true")
		var before: int = fields.size()
		_conditions(line, fields, what)
		for w: String in who:
			if greet and w.begins_with("npc_"):      # a person with a talk of their own only has remarks in passing here
				continue
			plain[w] = plain.get(w, false) or (not greet and fields.size() == before)
		var sorted: Array[String] = who.duplicate()
		sorted.sort()
		var key: String = "%s%d" % [SmallTalkRules.KEY_PREFIX, ("%s|%s" % [",".join(sorted), words]).hash()]
		fields.append("text_key = &\"%s\"" % _text(key, line.get("say"), what))
		refs.append("SubResource(\"%s\")" % _sub("small_talk_line", fields))
	for line: Dictionary in _regola_talk:       # each waits for its flag, so none of them counts as a plain line
		refs.append("SubResource(\"%s\")" % _sub("small_talk_line", _regola_line(line)))
	for w: String in plain:
		if not plain[w]:
			_fail("`%s` has no line without conditions to be spoken to with" % w)
	var out: String = "[gd_resource type=\"Resource\" script_class=\"SmallTalkDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"small_talk_def\")\nid = &\"%s\"\n" % SmallTalkDef.ID
	out += "lines = Array[ExtResource(\"small_talk_line\")]([%s])\n" % ", ".join(refs)
	files["%s.tres" % SmallTalkDef.ID] = out


## A line of small talk that the Regola brings: {"who", "say", "flag", "greet", "first"}. The key stands for who and words,
## as every small talk key does, and one said both ways is in the table once.
func _regola_line(line: Dictionary) -> Array[String]:
	var who: Array = line["who"]
	var fields: Array[String] = ["who = Array[StringName]([%s])" % ", ".join(who.map(func(w: String) -> String: return "&\"%s\"" % w))]
	if line.get("greet", false):
		fields.append("greet = true")
	if line.get("first", false):
		fields.append("first = true")
	_conditions({"if": [{"flag": line["flag"]}]}, fields, "a line of the Regola")
	var key: String = _regola_key(who, str(line["say"]))
	if not _rows.has(key):
		_rows[key] = str(line["say"])
	fields.append("text_key = &\"%s\"" % key)
	return fields


static func _regola_key(who: Array, words: String) -> String:
	var sorted: Array = who.duplicate()
	sorted.sort()
	return "%s%d" % [SmallTalkRules.KEY_PREFIX, ("%s|%s" % [",".join(sorted), words]).hash()]


## The classes and npc ids of a line. Nobody shares a line between children and grown people.
func _who(value: Variant, what: String) -> Array[String]:
	var out: Array[String] = []
	var list: Array = value if value is Array else []
	if list.is_empty():
		_fail("%s: `who` must be a list of classes or npc ids" % what)
	var young: int = 0
	for item: Variant in list:
		var w: String = str(item)
		var is_child: bool = SmallTalkRules.CHILD_CLASSES.has(StringName(w))
		if not (is_child or SmallTalkRules.GROWN_CLASSES.has(StringName(w)) \
				or (w.begins_with(SmallTalkRules.NPC) and ResourceLoader.exists("res://content/actors/%s.tres" % w))):
			_fail("%s: nobody is `%s`" % [what, w])
		young += 1 if is_child else 0
		out.append(w)
	if young > 0 and young < out.size():
		_fail("%s is said by children and by grown people" % what)
	return out


func _flag(d: Dictionary, key: String, what: String) -> bool:
	var v: Variant = d.get(key, false)
	if not (v is bool):
		_fail("%s: `%s` is true or false" % [what, key])
		return false
	return v


## The lines of the bell (studio/talk/plan.md, "The price of sin in play"): the `fallout` line of the .tres, or nothing.
func _fallout(d: Dictionary, id: String, dream: bool) -> String:
	if not d.has("fallout"):
		return ""
	if dream or not (d["fallout"] is Dictionary):
		_fail("`fallout` must be an object, and not in a dream talk")
		return ""
	var lines: Dictionary = d["fallout"]
	_only(lines, ["pride", "avarice", "lust", "robbed"], "`fallout`")
	var entries: Array[String] = []
	for sin_name: String in ["pride", "avarice", "lust", "robbed"]:
		if lines.has(sin_name):
			var key: String = "%s_F_%s" % [id.to_upper(), sin_name.to_upper()]
			entries.append("%d: &\"%s\"" % [SINS.get(sin_name, DialogueDef.ROBBED), _text(key, lines[sin_name], "`fallout` " + sin_name)])
	return "" if entries.is_empty() else "fallout = Dictionary[int, StringName]({%s})\n" % ", ".join(entries)


func _sub(script: String, fields: Array[String]) -> String:
	if not _scripts.has(script):
		_scripts.append(script)
	_n += 1
	var sid: String = "%s_%d" % [script, _n]
	var text: String = "[sub_resource type=\"Resource\" id=\"%s\"]\nscript = ExtResource(\"%s\")\n" % [sid, script]
	for f: String in fields:
		text += f + "\n"
	_subs.append(text)
	return sid


func _text(key: String, words: Variant, what: String) -> String:
	if not (words is String) or str(words).strip_edges().is_empty():
		_fail("%s has no words" % what)
	if _rows.has(key):
		_fail("text key %s is made twice" % key)
	_rows[key] = str(words)
	return key


func _target(d: Dictionary, node_ids: Array[String], what: String) -> String:
	if not d.has("to"):
		return ""
	var to: String = str(d["to"])
	if not node_ids.has(to):
		_fail("%s goes to `%s`, which is no node" % [what, to])
	return to


func _node(dialogue: String, nid: String, node: Dictionary, node_ids: Array[String], dream: bool) -> String:
	var what: String = "node `%s`" % nid
	var base: String = "%s_%s" % [dialogue.to_upper(), nid.to_upper()]
	var fields: Array[String] = ["id = &\"%s\"" % nid]
	var choices: Array[String] = []
	if node.has("fork"):
		_only(node, ["id", "fork"], what + " (a fork)")
		for branch: Dictionary in _objects(node, "fork"):
			_only(branch, ["to", "if"], what + " branch")
			var lines: Array[String] = []
			var to: String = _target(branch, node_ids, what)
			if not to.is_empty():
				lines.append("next_id = &\"%s\"" % to)
			_conditions(branch, lines, what)
			choices.append(_sub("dialogue_choice", lines))
	else:
		_only(node, ["id", "say", "do", "choices", "to", "trade", "poor", "silence", "answers_of", "voice"], what)
		if node.has("choices") and node.has("to"):
			_fail("%s has both `choices` and `to`" % what)
		fields.append("text_key = &\"%s\"" % _text(base, node.get("say"), what))
		_effects(node, fields, dream, what)
		_counter(node, fields, node_ids, dream, what)
		choices.append_array(_choices_of(dialogue, _answering(node, nid, what), node_ids, dream))
		_silence(node, fields, node_ids, dream, what)
		if _box and (node.has("voice") or node.has("trade")):
			_fail("%s: `voice` and `trade` are not for a box talk" % what)
		_voice(node, base, fields, dream, what)
		var next: String = _target(node, node_ids, what)
		if not next.is_empty():
			fields.append("next_id = &\"%s\"" % next)
	if not choices.is_empty():
		var refs: Array[String] = []
		for sid: String in choices:
			refs.append("SubResource(\"%s\")" % sid)
		fields.append("choices = Array[ExtResource(\"dialogue_choice\")]([%s])" % ", ".join(refs))
	return _sub("dialogue_node", fields)


## Whose answers this node shows: its own, or with `answers_of` another node's.
func _answering(node: Dictionary, nid: String, what: String) -> String:
	if not node.has("answers_of"):
		return nid
	var from: String = str(node["answers_of"])
	if node.has("choices") or node.has("to") or node.has("trade"):
		_fail("%s has `answers_of` and also `choices`, `to` or `trade`" % what)
	if not _by_id.has(from) or not _by_id[from].has("choices"):
		_fail("%s: `answers_of` names no node with `choices`: `%s`" % [what, from])
		return nid
	return from


func _choices_of(dialogue: String, nid: String, node_ids: Array[String], dream: bool) -> Array:
	if not _answers.has(nid):
		var base: String = "%s_%s" % [dialogue.to_upper(), nid.to_upper()]
		var out: Array[String] = []
		var index: int = 0
		var source: Dictionary = _by_id.get(nid, {})
		for choice: Dictionary in _objects(source, "choices"):
			index += 1
			out.append(_choice("%s_C%d" % [base, index], "%s_W%d" % [base, index], choice, node_ids, dream,
					"node `%s` choice %d" % [nid, index]))
		_answers[nid] = out
	return _answers[nid]


func _silence(node: Dictionary, fields: Array[String], node_ids: Array[String], dream: bool, what: String) -> void:
	if not node.has("silence"):
		return
	var to: String = str(node["silence"])
	if not (node.has("choices") or node.has("answers_of")):
		_fail("%s: `silence` is for a line with answers" % what)
	if not node_ids.has(to):
		_fail("%s: `silence` is no node: `%s`" % [what, to])
	fields.append("silence_id = &\"%s\"" % to)


## `trade` makes the node a counter of that shop; `to` is then its last row, `poor` the node for what cannot be paid.
func _counter(node: Dictionary, fields: Array[String], node_ids: Array[String], dream: bool, what: String) -> void:
	if not node.has("trade"):
		if node.has("poor"):
			_fail("%s has `poor` without `trade`" % what)
		return
	if dream:
		_fail("%s: nothing is sold in a dream talk" % what)
	if node.has("choices"):
		_fail("%s is a counter and has `choices`" % what)
	fields.append("shop_id = &\"%s\"" % _id(node["trade"], what + " `trade`"))
	if node.has("poor"):
		var poor: String = str(node["poor"])
		if not node_ids.has(poor):
			_fail("%s: `poor` is no node: `%s`" % [what, poor])
		fields.append("poor_id = &\"%s\"" % poor)


func _choice(key: String, whisper_key: String, choice: Dictionary, node_ids: Array[String], dream: bool, what: String) -> String:
	_only(choice, ["say", "to", "if", "do", "cede", "whisper", "trade", "as", "as_to"], what)
	var fields: Array[String] = ["text_key = &\"%s\"" % _text(key, choice.get("say"), what)]
	var to: String = _target(choice, node_ids, what)
	if not to.is_empty():
		fields.append("next_id = &\"%s\"" % to)
	_conditions(choice, fields, what)
	_effects(choice, fields, dream, what)
	if choice.has("cede") and _box:
		_fail("%s: `cede` is not for a box talk" % what)
	if choice.has("cede"):
		var sin_name: String = str(choice["cede"])
		if not SINS.has(sin_name):
			_fail("%s: no such sin `%s`" % [what, sin_name])
		if sin_name == "ire":
			_fail("%s: Ire tempts in a fight only (game-design.md 4)" % what)
		if dream:
			_fail("%s: nobody can be tempted in a dream talk" % what)
		fields.append("cede_sin = %d" % SINS.get(sin_name, 0))
		fields.append("whisper_key = &\"%s\"" % _text(whisper_key, choice.get("whisper"), what + " `whisper`"))
	elif choice.has("whisper"):
		_fail("%s has a `whisper` without `cede`" % what)
	if choice.has("trade"):
		if not (choice["trade"] is bool and choice["trade"] == true) or str(choice.get("cede", "")) != "avarice":
			_fail("%s: `trade` is only `true`, on a `cede` of avarice" % what)
		fields.append("buys = true")
	_wordings(key, choice, fields, node_ids, dream, what)
	return _sub("dialogue_choice", fields)


## `as`: how a sin words this answer; `as_to`: where that wording leads instead.
func _wordings(key: String, choice: Dictionary, fields: Array[String], node_ids: Array[String], dream: bool, what: String) -> void:
	if not choice.has("as"):
		if choice.has("as_to"):
			_fail("%s has `as_to` without `as`" % what)
		return
	if dream or choice.has("cede"):
		_fail("%s: `as` is for a plain answer of a waking talk" % what)
	if not (choice["as"] is Dictionary) or not (choice.get("as_to", {}) is Dictionary):
		_fail("%s: `as` and `as_to` are objects" % what)
		return
	var words: Dictionary = choice["as"]
	var ways: Dictionary = choice.get("as_to", {})
	var sins: Array[String] = []
	sins.assign(SINS.keys())
	_only(words, sins, what + " `as`")
	var keys: Array[String] = []
	var targets: Array[String] = []
	for sin_name: String in sins:
		if words.has(sin_name):
			keys.append("%d: &\"%s\"" % [SINS[sin_name], _text("%s_%s" % [key, sin_name.to_upper()], words[sin_name], what + " `as`")])
		if ways.has(sin_name):
			var to: String = str(ways[sin_name])
			if not node_ids.has(to):
				_fail("%s: `as_to` is no node: `%s`" % [what, to])
			targets.append("%d: &\"%s\"" % [SINS[sin_name], to])
	for sin_name: Variant in ways:
		if not words.has(sin_name):
			_fail("%s: `as_to` has `%s`, which `as` does not" % [what, sin_name])
	if not keys.is_empty():
		fields.append("by_sin = Dictionary[int, StringName]({%s})" % ", ".join(keys))
	if not targets.is_empty():
		fields.append("by_sin_next = Dictionary[int, StringName]({%s})" % ", ".join(targets))


## Satan's sentences over a line (`voice`): in the ear, or from memory.
func _voice(node: Dictionary, base: String, fields: Array[String], dream: bool, what: String) -> void:
	if not node.has("voice"):
		return
	if dream:
		_fail("%s: `voice` is not for a dream talk" % what)
	var refs: Array[String] = []
	var index: int = 0
	for entry: Dictionary in _objects(node, "voice"):
		index += 1
		var at: String = "%s `voice` %d" % [what, index]
		_only(entry, ["kind", "say", "if"], at)
		var kind: String = str(entry.get("kind", ""))
		if not [String(VoiceLine.EAR), String(VoiceLine.MEMORY)].has(kind):
			_fail("%s: `kind` is `ear` or `memory`" % at)
		var lines: Array[String] = ["kind = &\"%s\"" % kind, "text_key = &\"%s\"" % _text("%s_V%d" % [base, index], entry.get("say"), at)]
		_conditions(entry, lines, at)
		refs.append("SubResource(\"%s\")" % _sub("voice_line", lines))
	if not refs.is_empty():
		fields.append("voice = Array[ExtResource(\"voice_line\")]([%s])" % ", ".join(refs))


## Sentences through a mouth: one VoiceDef and its own table. Keys stand for who and words, as small talk's do.
func _mouths(text: String) -> void:
	_where = VOICE_FILE
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_fail("is not a JSON object")
		return
	var d: Dictionary = parsed
	_only(d, ["_comment", "lines"], "the file")
	_subs.clear()
	_spoken.clear()
	_scripts = ["voice_def", "voice_mouth_line", "cond"]
	_n = 0
	var refs: Array[String] = []
	var index: int = 0
	for line: Dictionary in _objects(d, "lines"):
		index += 1
		var what: String = "line %d" % index
		_only(line, ["who", "if", "before", "say", "after"], what)
		var who: Array[String] = _who(line.get("who"), what)
		var fields: Array[String] = ["who = Array[StringName]([%s])" % ", ".join(who.map(func(w: String) -> String: return "&\"%s\"" % w))]
		_conditions(line, fields, what)
		var sorted: Array[String] = who.duplicate()
		sorted.sort()
		var key: String = "%s%d" % [VoiceRules.KEY_PREFIX, ("%s|%s" % [",".join(sorted), line.get("say", "")]).hash()]
		for part: Array in [["before", VoiceRules.BEFORE], ["say", VoiceRules.SAY], ["after", VoiceRules.AFTER]]:
			var name: String = part[0]
			fields.append("%s_key = &\"%s\"" % [name, _text(key + str(part[1]), line.get(name), "%s `%s`" % [what, name])])
		refs.append("SubResource(\"%s\")" % _sub("voice_mouth_line", fields))
	var out: String = "[gd_resource type=\"Resource\" script_class=\"VoiceDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"voice_def\")\nid = &\"%s\"\n" % VoiceDef.ID
	out += "lines = Array[ExtResource(\"voice_mouth_line\")]([%s])\n" % ", ".join(refs)
	files["%s.tres" % VoiceDef.ID] = out


func _rumour(value: Variant, what: String) -> String:
	var id: String = str(value)
	if not _rumour_about.has(id):
		_fail("%s: no such rumour `%s`" % [what, id])
	return id


## Rumours (studio/talk/plan.md step 5): one RumoursDef and its own table. `ask` and `baker` are the baker's words, which
## stand in his talk; `traced` is the file's own short name for the victim.
func _rumours(text: String) -> void:
	_where = RUMOURS_FILE
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_fail("is not a JSON object")
		return
	var d: Dictionary = parsed
	_only(d, ["_comment", "rumours"], "the file")
	_subs.clear()
	_scripts = ["rumours_def", "rumour_def"]
	_n = 0
	var refs: Array[String] = []
	for r: Dictionary in _objects(d, "rumours"):
		var id: String = _id(r.get("id", ""), "a rumour `id`")
		var what: String = "rumour `%s`" % id
		var about: String = str(r.get("about", ""))
		var player: bool = about == String(RumourDef.PLAYER)
		var keys: Array[String] = ["id", "about", "tells"]
		keys.append_array(["weight", "from", "name", "greets"] if player else ["traced", "ask", "baker"])
		_only(r, keys, what)
		if not player and not (about.begins_with(SmallTalkRules.NPC) and ResourceLoader.exists("res://content/actors/%s.tres" % about)):
			_fail("%s: nobody is `%s`" % [what, about])
		if _rumour_about.has(id):
			_fail("%s is there twice" % what)
		_rumour_about[id] = about
		var key: String = id.to_upper()
		var fields: Array[String] = ["id = &\"%s\"" % id, "about = &\"%s\"" % about]
		var tells: Array = r.get("tells", []) if r.get("tells") is Array else []
		if tells.size() != RumourRules.LAST_STAGE + 1:
			_fail("%s needs %d `tells`" % [what, RumourRules.LAST_STAGE + 1])
		fields.append("tell_keys = %s" % _name_list(_texts(key + "_TELL", tells, what + " `tells`")))
		if player:
			var from: Array = r.get("from", []) if r.get("from") is Array else []
			var deeds: Array[String] = []
			for deed: Variant in from:
				if not ResourceLoader.exists("res://content/deeds/%s.tres" % deed):
					_fail("%s: no such deed `%s`" % [what, deed])
				deeds.append(str(deed))
			var greets: Array = r.get("greets", []) if r.get("greets") is Array else []
			if (deeds.is_empty() and not (STARTED_OTHERWISE.has(id) and r.has("from"))) or greets.is_empty() or not r.has("weight") or not r.has("name"):
				_fail("%s needs `name`, `greets`, `from` and `weight`" % what)
			fields.append("weight = %d" % _whole(r.get("weight", 0), what))
			fields.append("from = %s" % _name_list(deeds))
			fields.append("name_key = &\"%s\"" % _text(key + "_NAME", r.get("name"), what + " `name`"))
			fields.append("greet_keys = %s" % _name_list(_texts(key + "_GREET", greets, what + " `greets`")))
		else:
			for k: String in ["ask", "baker"]:
				if str(r.get(k, "")).strip_edges().is_empty():
					_fail("%s needs `%s`" % [what, k])
		refs.append("SubResource(\"%s\")" % _sub("rumour_def", fields))
	var out: String = "[gd_resource type=\"Resource\" script_class=\"RumoursDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"rumours_def\")\nid = &\"%s\"\n" % RumoursDef.ID
	out += "rumours = Array[ExtResource(\"rumour_def\")]([%s])\n" % ", ".join(refs)
	files["%s.tres" % RumoursDef.ID] = out


## The keys PREFIX1, PREFIX2... for a list of lines.
func _texts(prefix: String, lines: Array, what: String) -> Array[String]:
	var out: Array[String] = []
	for i: int in range(lines.size()):
		out.append(_text("%s%d" % [prefix, i + 1], lines[i], what))
	return out


func _name_list(names: Array[String]) -> String:
	return "Array[StringName]([%s])" % ", ".join(names.map(func(n: String) -> String: return "&\"%s\"" % n))


func _conditions(d: Dictionary, fields: Array[String], what: String) -> void:
	var refs: Array[String] = []
	for c: Dictionary in _objects(d, "if"):
		var sid: String = _condition(c, what)
		if not sid.is_empty():
			refs.append("SubResource(\"%s\")" % sid)
	if not refs.is_empty():
		fields.append("conditions = Array[ExtResource(\"cond\")]([%s])" % ", ".join(refs))


func _condition(c: Dictionary, what: String) -> String:
	var lines: Array[String] = []
	if c.get("not", false) == true:
		lines.append("negate = true")
	var script: String = ""
	var extra: Array[String] = ["not"]
	var kind: String = ""
	for k: String in ["flag", "item", "status", "shadow", "truth", "pennies", "blood", "hours", "npc_dead", "obsessed", "deed", "weather",
			"by_hand", "said", "unsaid", "rumour", "known_as", "may_tell_rumour", "seen_deed"] + BOX_KINDS:
		if c.has(k):
			kind = k
			break
	match kind:
		"flag":
			script = "cond_flag"
			extra.append("min")
			lines.append("flag = &\"%s\"" % _id(c[kind], what + " flag"))
			if c.has("min"):
				lines.append("min_value = %d" % _whole(c["min"], what))
		"item":
			script = "cond_item"
			extra.append("count")
			lines.append("item_id = &\"%s\"" % _id(c[kind], what + " item"))
			if c.has("count"):
				lines.append("count = %d" % _whole(c["count"], what))
		"status", "shadow":
			script = "cond_" + kind
			var range_of: Array = _pair(c[kind], what)
			var suffix: String = "status" if kind == "status" else "level"
			lines.append("min_%s = %d" % [suffix, _whole(range_of[0], what)])
			lines.append("max_%s = %d" % [suffix, _whole(range_of[1], what)])
		"truth":
			script = "cond_truth"
			if str(c[kind]) == "any":              # `spoken` beside it is refused below, as an unknown key
				lines.append("any = true")
				if not _spoken.is_empty():
					lines.append("among = Array[StringName]([%s])" % ", ".join(_spoken.map(func(t: String) -> String: return "&\"%s\"" % t)))
			else:
				extra.append("spoken")
				lines.append("truth_id = &\"%s\"" % _id(c[kind], what + " truth"))
				if c.get("spoken", false) == true:
					lines.append("spoken = true")
		"pennies":
			script = "cond_pennies"
			lines.append("amount = %d" % _whole(c[kind], what))
		"blood":
			script = "cond_blood"
			lines.append("min_amount = %s" % _number(c[kind], what))
		"hours":
			script = "cond_hours"
			var hours: Array = _pair(c[kind], what)
			lines.append("from_hour = %s" % _number(hours[0], what))
			lines.append("to_hour = %s" % _number(hours[1], what))
		"npc_dead":
			script = "cond_npc_dead"
			lines.append("npc_id = &\"%s\"" % _id(c[kind], what + " npc_dead"))
		"obsessed":
			script = "cond_obsessed"
			lines.append("min_stage = %d" % _whole(c[kind], what))
		"deed":
			script = "cond_deed"
			lines.append("deed_id = &\"%s\"" % _id(c[kind], what + " deed"))
		"by_hand":
			script = "cond_by_hand"
			if not (c[kind] is bool and c[kind] == true):
				_fail("%s: `by_hand` is only `true` (with `not` for the other way)" % what)
		"said", "unsaid":
			script = "cond_said"
			lines.append_array(_said(str(c[kind]), kind == "unsaid", what))
		"weather":
			script = "cond_weather"
			var numbers: Array[String] = []
			var names: Array = c[kind] if c[kind] is Array else []
			if names.is_empty():
				_fail("%s: `weather` must be a list of names" % what)
			for item: Variant in names:
				if not WEATHERS.has(str(item)):
					_fail("%s: no such weather `%s`" % [what, item])
				numbers.append(str(WEATHERS.find(str(item))))
			lines.append("weathers = Array[int]([%s])" % ", ".join(numbers))
		"rumour":
			script = "cond_rumour"
			extra.append("traced")
			lines.append("rumour_id = &\"%s\"" % _rumour(c[kind], what))
			if c.get("traced", false) == true:
				lines.append("traced = true")
		"seen_deed":
			script = "cond_seen_deed"
			lines.append("deed_id = &\"%s\"" % _id(c[kind], what + " seen_deed"))
			if not ResourceLoader.exists("res://content/deeds/%s.tres" % c[kind]):
				_fail("%s: no such deed `%s`" % [what, c[kind]])
		"known_as":
			script = "cond_known_as"
			if str(c[kind]) == String(CondKnownAs.ANY):
				lines.append("rumour_id = &\"%s\"" % CondKnownAs.ANY)
			else:
				lines.append("rumour_id = &\"%s\"" % _rumour(c[kind], what))
			if str(c[kind]) != String(CondKnownAs.ANY) and _rumour_about.get(str(c[kind]), "") != String(RumourDef.PLAYER):
				_fail("%s: `known_as` is a rumour about the player" % what)
		"may_tell_rumour":
			script = "cond_may_tell_rumour"
			if not (c[kind] is bool and c[kind] == true):
				_fail("%s: `may_tell_rumour` is only `true` (with `not` for the other way)" % what)
		"guilt", "stain":
			script = "cond_" + kind
			var allowed: Array[StringName] = ConfessionalRules.KINDS if kind == "guilt" else ConfessionalRules.STAINS
			var value: StringName = StringName(str(c[kind]))
			if value != ConfessionalRules.ANY and not allowed.has(value):
				_fail("%s: no such kind of %s `%s`" % [what, kind, value])
			lines.append("kind = &\"%s\"" % value)
		"sins":
			script = "cond_sins"
			var total: Array = _pair(c[kind], what)
			lines.append("min_total = %d" % _whole(total[0], what))
			lines.append("max_total = %d" % _whole(total[1], what))
		"brink", "penance":
			script = "cond_" + kind
			if not (c[kind] is bool and c[kind] == true):
				_fail("%s: `%s` is only `true` (with `not` for the other way)" % [what, kind])
		_:
			_fail("%s has a condition of no known kind: %s" % [what, str(c)])
			return ""
	if _dream and kind in ["rumour", "known_as", "may_tell_rumour", "seen_deed"] + BOX_KINDS:
		_fail("%s: `%s` is not for a dream talk" % [what, kind])
	extra.append(kind)
	_only(c, extra, what + " condition")
	return _sub(script, lines)


## "<talk file>/<node>/<answer>", the answer its number from 1, `cede` or `silence`: whose, where and which key.
func _said(ref: String, passed_over: bool, what: String) -> Array[String]:
	var none: Array[String] = []
	var parts: PackedStringArray = ref.split("/")
	if parts.size() != 3 or not _talks.has(parts[0]):
		_fail("%s: `%s` is not <talk file>/<node>/<answer> of a talk there is" % [what, ref])
		return none
	var talk: Dictionary = _talks[parts[0]]
	var nodes: Dictionary[String, Dictionary] = {}
	for node: Variant in talk.get("nodes", []):
		if node is Dictionary:
			var n: Dictionary = node
			nodes[str(n.get("id", ""))] = n
	if talk.get("dream", false) == true or not nodes.has(parts[1]):
		_fail("%s: `%s` names no line of a waking talk" % [what, ref])
		return none
	var node: Dictionary = nodes[parts[1]]
	var shared: bool = node.has("answers_of")
	var source: String = str(node.get("answers_of", parts[1]))
	var from: Dictionary = nodes.get(source, {})
	var choices: Array[Dictionary] = _objects(from, "choices")
	var number: int = 0
	if parts[2] == "cede":
		for i: int in range(choices.size()):
			if choices[i].has("cede"):
				number = i + 1
	elif parts[2].is_valid_int():
		number = parts[2].to_int()
		if number < 1 or number > choices.size() or choices[number - 1].has("cede"):
			number = 0
	var silence: bool = parts[2] == "silence" and not choices.is_empty()
	if number == 0 and not silence:
		_fail("%s: `%s` names no answer" % [what, ref])
		return none
	if passed_over and not parts[2].is_valid_int():
		_fail("%s: `unsaid` is for a numbered answer" % what)
	var out: Array[String] = ["npc_id = &\"%s\"" % str(talk.get("npc", ""))]
	if shared or silence:                                   # the key alone would not say on which line
		out.append("node_id = &\"%s\"" % parts[1])
	var key: String = String(Talk.SILENCE_KEY) if silence \
			else "%s_%s_C%d" % [str(talk.get("id", "")).to_upper(), source.to_upper(), number]
	out.append("text_key = &\"%s\"" % key)
	if passed_over:
		out.append("passed_over = true")
	return out


func _effects(d: Dictionary, fields: Array[String], dream: bool, what: String) -> void:
	var refs: Array[String] = []
	for e: Dictionary in _objects(d, "do"):
		var sid: String = _effect(e, dream, what)
		if not sid.is_empty():
			refs.append("SubResource(\"%s\")" % sid)
	if not refs.is_empty():
		fields.append("effects = Array[ExtResource(\"eff\")]([%s])" % ", ".join(refs))


func _effect(e: Dictionary, dream: bool, what: String) -> String:
	var lines: Array[String] = []
	var script: String = ""
	var extra: Array[String] = []
	var kind: String = ""
	for k: String in ["flag", "item", "standing", "deed", "pennies", "find_truth", "speak_truth", "rumour", "end_rumour"] + BOX_EFFECTS:
		if e.has(k):
			kind = k
			break
	match kind:
		"flag":
			script = "eff_flag"
			extra = ["value"]
			lines.append("flag = &\"%s\"" % _id(e[kind], what + " flag"))
			if e.has("value"):
				lines.append("value = %d" % _whole(e["value"], what))
		"item":
			script = "eff_give_item"
			extra = ["count"]
			lines.append("item_id = &\"%s\"" % _id(e[kind], what + " item"))
			if e.has("count"):
				lines.append("count = %d" % _whole(e["count"], what))
		"standing":
			script = "eff_standing"
			lines.append("delta_hundredths = %d" % _whole(e[kind], what))
		"deed":
			script = "eff_deed"
			extra = ["subject"]
			lines.append("deed_id = &\"%s\"" % _id(e[kind], what + " deed"))
			if e.has("subject"):
				lines.append("subject_id = &\"%s\"" % _id(e["subject"], what + " subject"))
		"pennies":
			script = "eff_pennies"
			lines.append("delta = %d" % _whole(e[kind], what))
		"find_truth", "speak_truth":
			script = "eff_" + kind
			lines.append("truth_id = &\"%s\"" % _id(e[kind], what + " truth"))
		"rumour", "end_rumour":
			script = "eff_" + kind
			lines.append("rumour_id = &\"%s\"" % _rumour(e[kind], what))
		"confess", "unburden", "by_morning":
			script = "eff_" + kind
			var allowed: Array[StringName] = ConfessionalRules.LIES
			if kind != "by_morning":
				allowed = ConfessionalRules.KINDS if kind == "confess" else ConfessionalRules.STAINS
			var value: StringName = StringName(str(e[kind]))
			if not allowed.has(value):
				_fail("%s: `%s` knows no `%s`" % [what, kind, value])
			lines.append("%s = &\"%s\"" % ["lie" if kind == "by_morning" else "kind", value])
		"grace":
			script = "eff_grace"
			if not (e[kind] is bool and e[kind] == true):
				_fail("%s: `grace` is only `true`" % what)
		"penance":
			script = "eff_penance"
			lines.append("masses = %d" % _whole(e[kind], what))
		_:
			_fail("%s has an effect of no known kind: %s" % [what, str(e)])
			return ""
	if dream and kind in ["standing", "deed", "find_truth", "speak_truth", "rumour", "end_rumour"] + BOX_EFFECTS:
		_fail("%s: `%s` does nothing in a dream talk" % [what, kind])
	extra.append(kind)
	_only(e, extra, what + " effect")
	return _sub(script, lines)


func _whole(v: Variant, what: String) -> int:
	if not (v is float or v is int):
		_fail("%s: `%s` is not a number" % [what, v])
		return 0
	var f: float = v
	if not is_equal_approx(f, roundf(f)):
		_fail("%s: `%s` must be a whole number" % [what, v])
	return roundi(f)


func _number(v: Variant, what: String) -> String:
	if not (v is float or v is int):
		_fail("%s: `%s` is not a number" % [what, v])
		return "0.0"
	var f: float = v
	return var_to_str(f)


func _pair(v: Variant, what: String) -> Array:
	if v is Array:
		var list: Array = v
		if list.size() == 2:
			return list
	_fail("%s: `%s` must be two numbers" % [what, v])
	return [0, 0]


## The Regola (studio/talk/plan.md step 7): one RegolaDef and its own table. The lines that are small talk (the evening
## before without the innkeeper, the day it does not meet, and what is said afterwards) are kept for `_small_talk`.
func _regola(text: String) -> void:
	_where = REGOLA_FILE
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		_fail("is not a JSON object")
		return
	var d: Dictionary = parsed
	_only(d, ["_comment", "callers", "eve", "none", "open", "hands", "consent", "refusal", "statements", "answer", "during", "afterwards"], "the file")
	_subs.clear()
	_spoken.clear()
	_scripts = ["regola_def", "regola_line", "regola_statement", "cond"]
	_n = 0
	var callers: Array[String] = []
	for c: Variant in d.get("callers", []):
		callers.append(_regola_who(c, "`callers`"))
	var fields: Array[String] = ["callers = %s" % _name_list(callers)]
	fields.append("eve_key = &\"%s\"" % _text("REG_EVE", d.get("eve"), "`eve`"))
	fields.append("eve_folk_key = &\"%s\"" % _regola_small(["folk"], d.get("eve"), "regola_eve", false, true))
	var none: Array = d.get("none", []) if d.get("none") is Array else []
	var none_keys: Array[String] = []
	for words: Variant in none:
		none_keys.append(_regola_small(["folk"], words, "regola_none", false, true))
	if none_keys.is_empty():
		_fail("`none` needs a line")
	fields.append("none_keys = %s" % _name_list(none_keys))
	fields.append("open = %s" % _regola_lines(d, "open", "REG_OPEN"))
	fields.append("hands_key = &\"%s\"" % _text("REG_HANDS", d.get("hands"), "`hands`"))
	fields.append("consent = %s" % _regola_lines(d, "consent", "REG_CONSENT"))
	fields.append("refusal = %s" % _regola_lines(d, "refusal", "REG_REFUSAL"))
	var refs: Array[String] = []
	var ids: Array[String] = []
	for s: Dictionary in _objects(d, "statements"):
		var sid: String = _id(s.get("id", ""), "a statement `id`")
		var what: String = "statement `%s`" % sid
		if ids.has(sid):
			_fail("%s is there twice" % what)
		ids.append(sid)
		_only(s, ["id", "who", "side", "weight", "if", "say", "answer"], what)
		var side: String = str(s.get("side", ""))
		if side != String(RegolaRules.FOR) and side != String(RegolaRules.AGAINST):
			_fail("%s: `side` is `for` or `against`" % what)
		var base: String = "REG_S_%s" % sid.to_upper()
		var lines: Array[String] = ["id = &\"%s\"" % sid, "who = &\"%s\"" % _regola_who(s.get("who"), what), "side = &\"%s\"" % side,
				"weight = %d" % _whole(s.get("weight", 0), what), "text_key = &\"%s\"" % _text(base, s.get("say"), what)]
		_conditions(s, lines, what)
		if s.has("answer"):
			_regola_answer(s["answer"], base, lines, what)
		refs.append("SubResource(\"%s\")" % _sub("regola_statement", lines))
	fields.append("statements = Array[ExtResource(\"regola_statement\")]([%s])" % ", ".join(refs))
	_regola_common(d, fields)
	var out: String = "[gd_resource type=\"Resource\" script_class=\"RegolaDef\" format=3]\n\n"
	for script: String in _scripts:
		out += "[ext_resource type=\"Script\" path=\"%s%s.gd\" id=\"%s\"]\n" % [CONTRACTS, script, script]
	for sub: String in _subs:
		out += "\n" + sub
	out += "\n[resource]\nscript = ExtResource(\"regola_def\")\nid = &\"%s\"\n" % RegolaDef.ID
	out += "\n".join(fields) + "\n"
	files["%s.tres" % RegolaDef.ID] = out


func _regola_answer(value: Variant, base: String, fields: Array[String], what: String) -> void:
	if not (value is Dictionary):
		_fail("%s: `answer` must be an object" % what)
		return
	var a: Dictionary = value
	_only(a, ["line", "true", "deny"], what + " `answer`")
	fields.append("line_key = &\"%s\"" % _text(base + "_LINE", a.get("line"), what + " `line`"))
	for kind: String in ["true", "deny"]:
		var row: Dictionary = a.get(kind, {}) if a.get(kind) is Dictionary else {}
		_only(row, ["say", "reply", "standing"], "%s `%s`" % [what, kind])
		var key: String = "%s_%s" % [base, kind.to_upper()]
		fields.append("%s_key = &\"%s\"" % [kind, _text(key, row.get("say"), "%s `%s`" % [what, kind])])
		fields.append("%s_reply_key = &\"%s\"" % [kind, _text(key + "_REPLY", row.get("reply"), "%s `%s` reply" % [what, kind])])
		fields.append("%s_standing = %d" % [kind, _whole(row.get("standing", 0), what)])


## `answer`, `during` and `afterwards`: what everybody shares.
func _regola_common(d: Dictionary, fields: Array[String]) -> void:
	var a: Dictionary = d.get("answer", {}) if d.get("answer") is Dictionary else {}
	_only(a, ["prompt", "as", "cede", "silence"], "`answer`")
	fields.append("prompt_key = &\"%s\"" % _text("REG_PROMPT", a.get("prompt"), "`prompt`"))
	var words: Dictionary = a.get("as", {}) if a.get("as") is Dictionary else {}
	var sins: Array[String] = []
	sins.assign(SINS.keys())
	_only(words, sins, "`as`")
	var keys: Array[String] = []
	var replies: Array[String] = []
	var standing: Array[String] = []
	for sin_name: String in sins:
		var row: Dictionary = words.get(sin_name, {}) if words.get(sin_name) is Dictionary else {}
		var key: String = "REG_AS_%s" % sin_name.to_upper()
		keys.append("%d: &\"%s\"" % [SINS[sin_name], _text(key, row.get("say"), "`as` " + sin_name)])
		replies.append("%d: &\"%s\"" % [SINS[sin_name], _text(key + "_REPLY", row.get("reply"), "`as` reply " + sin_name)])
		standing.append("%d: %d" % [SINS[sin_name], _whole(row.get("standing", 0), "`as` " + sin_name)])
	fields.append("sin_keys = Dictionary[int, StringName]({%s})" % ", ".join(keys))
	fields.append("sin_reply_keys = Dictionary[int, StringName]({%s})" % ", ".join(replies))
	fields.append("sin_standing = Dictionary[int, int]({%s})" % ", ".join(standing))
	var cede: Dictionary = a.get("cede", {}) if a.get("cede") is Dictionary else {}
	_only(cede, ["say", "reply", "after"], "`cede`")
	fields.append("cede_key = &\"%s\"" % _text("REG_CEDE", cede.get("say"), "`cede` say"))
	fields.append("cede_reply_key = &\"%s\"" % _text("REG_CEDE_REPLY", cede.get("reply"), "`cede` reply"))
	fields.append("cede_after_key = &\"%s\"" % _text("REG_CEDE_AFTER", cede.get("after"), "`cede` after"))
	fields.append("silence_key = &\"%s\"" % _text("REG_SILENCE", a.get("silence"), "`silence`"))
	var during: Dictionary = d.get("during", {}) if d.get("during") is Dictionary else {}
	_only(during, ["murmur", "gone"], "`during`")
	var murmurs: Array = during.get("murmur", []) if during.get("murmur") is Array else []
	fields.append("murmur_keys = %s" % _name_list(_texts("REG_MURMUR", murmurs, "`murmur`")))
	fields.append("gone_key = &\"%s\"" % _regola_small(["folk"], during.get("gone"), "regola_gone", true, true))
	var after: Dictionary = d.get("afterwards", {}) if d.get("afterwards") is Dictionary else {}
	_only(after, ["guest", "stranger", "why"], "`afterwards`")
	for verdict: String in ["guest", "stranger"]:
		for line: Dictionary in _objects(after, verdict):
			_only(line, ["who", "say"], "`%s`" % verdict)
			var who: Array[String] = _who(line.get("who"), "`%s`" % verdict)
			for greet: bool in [false, true]:
				_regola_talk.append({"who": who, "say": str(line.get("say", "")), "flag": "regola_" + verdict, "greet": greet})
	var why: Dictionary = after.get("why", {}) if after.get("why") is Dictionary else {}
	_only(why, ["npc_innkeeper", "folk"], "`why`")
	fields.append("why_innkeeper_key = &\"%s\"" % _text("REG_WHY_INNKEEPER", why.get("npc_innkeeper"), "`why` innkeeper"))
	fields.append("why_folk_key = &\"%s\"" % _regola_small(["folk"], why.get("folk"), "regola_why", false, true))


## One small talk line of the Regola; returns its key.
func _regola_small(who: Array, words: Variant, flag: String, greet: bool, first: bool) -> String:
	if not (words is String) or str(words).strip_edges().is_empty():
		_fail("`%s` has no words" % flag)
	_regola_talk.append({"who": who, "say": str(words), "flag": flag, "greet": greet, "first": first})
	return _regola_key(who, str(words))


## `who` of the Regola: a person with a talk, or a class that is cast.
func _regola_who(value: Variant, what: String) -> String:
	var w: String = str(value)
	if not (REGOLA_CLASSES.has(w) or (w.begins_with(SmallTalkRules.NPC) and ResourceLoader.exists("res://content/actors/%s.tres" % w))):
		_fail("%s: nobody is `%s`" % [what, w])
	return w


func _regola_lines(d: Dictionary, key: String, base: String) -> String:
	var refs: Array[String] = []
	var index: int = 0
	var last: Dictionary = {}
	for line: Dictionary in _objects(d, key):
		index += 1
		var what: String = "`%s` %d" % [key, index]
		_only(line, ["who", "if", "say"], what)
		var fields: Array[String] = ["text_key = &\"%s\"" % _text("%s_%d" % [base, index], line.get("say"), what)]
		if line.has("who"):
			fields.append("who = &\"%s\"" % _regola_who(line["who"], what))
		_conditions(line, fields, what)
		refs.append("SubResource(\"%s\")" % _sub("regola_line", fields))
		last = line
	if last.is_empty() or last.has("if") or last.has("who"):
		_fail("`%s` must end with a line without `if` and `who`" % key)
	return "Array[ExtResource(\"regola_line\")]([%s])" % ", ".join(refs)
