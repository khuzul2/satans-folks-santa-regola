class_name DialogueBuild
extends RefCounted
## Turns content_src/dialogue/*.json into dlg_*.tres and one dialogue.csv (studio/talk/plan.md). Pure: text in, text out, so
## that a test can compare with the committed files. The files are written as text, without uid lines.
## The rules of a conversation (a way out, at most four answers, nothing done in a dream) are content_check.gd's, on the
## built resources; here only what cannot be built is refused.

const SOURCE_DIR: String = "res://content_src/dialogue"
const OUT_DIR: String = "res://content/dialogue"
const CSV_PATH: String = "res://content_src/text/dialogue.csv"
const CONTRACTS: String = "res://src/contracts/"
const SINS: Dictionary[String, int] = {"ire": Enums.Sin.IRE, "lust": Enums.Sin.LUST, "avarice": Enums.Sin.AVARICE, "pride": Enums.Sin.PRIDE}

var errors: Array[String] = []
var files: Dictionary[String, String] = {}      # "<dialogue id>.tres" -> text
var csv: String = ""

var _rows: Dictionary[String, String] = {}      # text key -> words
var _subs: Array[String] = []
var _scripts: Array[String] = []                # contract scripts the file in hand needs, by file name
var _where: String = ""
var _n: int = 0


## Every .json of a folder. Returns false when something was refused (`errors`).
func build_dir(dir_path: String) -> bool:
	var sources: Dictionary[String, String] = {}
	for f: String in DirAccess.get_files_at(dir_path):
		if f.ends_with(".json"):
			sources[f] = FileAccess.get_file_as_string(dir_path.path_join(f))
	return build(sources)


## `sources`: file name -> JSON text.
func build(sources: Dictionary[String, String]) -> bool:
	errors.clear()
	files.clear()
	_rows.clear()
	var names: Array[String] = []
	names.assign(sources.keys())
	names.sort()
	for name: String in names:
		_where = name
		var parsed: Variant = JSON.parse_string(sources[name])
		if parsed is Dictionary:
			var whole: Dictionary = parsed
			_dialogue(whole)
		else:
			_fail("is not a JSON object")
	var keys: Array[String] = []
	keys.assign(_rows.keys())
	keys.sort()
	csv = "keys,en\n"
	for key: String in keys:
		csv += "%s,%s\n" % [key, _cell(_rows[key])]
	return errors.is_empty()


func _fail(what: String) -> void:
	errors.append("%s: %s" % [_where, what])


func _cell(words: String) -> String:
	if words.contains(",") or words.contains("\"") or words.contains("\n"):
		return "\"%s\"" % words.replace("\"", "\"\"")
	return words


func _only(d: Dictionary, keys: Array[String], what: String) -> void:
	for k: Variant in d:
		if not keys.has(str(k)):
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
	_only(d, ["id", "npc", "start", "name", "dream", "nodes", "fallout"], "the file")
	var id: String = _id(d.get("id", ""), "`id`")
	var npc: String = _id(d.get("npc", ""), "`npc`")
	var start: String = _id(d.get("start", ""), "`start`")
	var dream: bool = d.get("dream", false) == true
	if not id.begins_with("dlg_"):
		_fail("`id` must begin with dlg_")
	if files.has(id + ".tres"):
		_fail("`%s` is built twice" % id)
	_subs.clear()
	_scripts = ["dialogue_def", "dialogue_node", "dialogue_choice", "cond", "eff"]
	_n = 0
	var node_ids: Array[String] = []
	for node: Dictionary in _objects(d, "nodes"):
		node_ids.append(_id(node.get("id", ""), "a node `id`"))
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
	files[id + ".tres"] = out


## `name`: the key of the speaker's name in this talk, a word of another table; the content check looks it up.
func _name_key(value: Variant) -> String:
	var s: String = str(value)
	if not (value is String) or not s.is_valid_ascii_identifier() or s != s.to_upper():
		_fail("`name` must be a text key in capitals, got `%s`" % s)
	return s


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
		_only(node, ["id", "say", "do", "choices", "to", "trade", "poor"], what)
		if node.has("choices") and node.has("to"):
			_fail("%s has both `choices` and `to`" % what)
		fields.append("text_key = &\"%s\"" % _text(base, node.get("say"), what))
		_effects(node, fields, dream, what)
		_counter(node, fields, node_ids, dream, what)
		var index: int = 0
		for choice: Dictionary in _objects(node, "choices"):
			index += 1
			choices.append(_choice("%s_C%d" % [base, index], "%s_W%d" % [base, index], choice, node_ids, dream, "%s choice %d" % [what, index]))
		var next: String = _target(node, node_ids, what)
		if not next.is_empty():
			fields.append("next_id = &\"%s\"" % next)
	if not choices.is_empty():
		var refs: Array[String] = []
		for sid: String in choices:
			refs.append("SubResource(\"%s\")" % sid)
		fields.append("choices = Array[ExtResource(\"dialogue_choice\")]([%s])" % ", ".join(refs))
	return _sub("dialogue_node", fields)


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
	_only(choice, ["say", "to", "if", "do", "cede", "whisper", "trade"], what)
	var fields: Array[String] = ["text_key = &\"%s\"" % _text(key, choice.get("say"), what)]
	var to: String = _target(choice, node_ids, what)
	if not to.is_empty():
		fields.append("next_id = &\"%s\"" % to)
	_conditions(choice, fields, what)
	_effects(choice, fields, dream, what)
	if choice.has("cede"):
		var sin_name: String = str(choice["cede"])
		if not SINS.has(sin_name):
			_fail("%s: no such sin `%s`" % [what, sin_name])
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
	return _sub("dialogue_choice", fields)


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
	for k: String in ["flag", "item", "status", "shadow", "truth", "pennies", "blood", "hours", "npc_dead", "obsessed", "deed"]:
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
		_:
			_fail("%s has a condition of no known kind: %s" % [what, str(c)])
			return ""
	extra.append(kind)
	_only(c, extra, what + " condition")
	return _sub(script, lines)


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
	for k: String in ["flag", "item", "standing", "deed", "pennies", "find_truth", "speak_truth"]:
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
		_:
			_fail("%s has an effect of no known kind: %s" % [what, str(e)])
			return ""
	if dream and kind in ["standing", "deed", "find_truth", "speak_truth"]:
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
