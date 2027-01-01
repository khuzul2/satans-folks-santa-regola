class_name ContentCheck
extends RefCounted
## The content rules of architecture.md 10, as pure functions over a content folder, a text folder and
## the list of required deeds. Used by tools/validate/content.tscn (real tree and fixtures).
## Every problem is one line `fail <rule> <detail>`; the rule names are the fixture names in
## tests/fixtures/validate/content/.

const MAX_PLAIN_CHOICES: int = 4
const MAX_OFFERS: int = 7                # with the way out, eight rows: the number keys 1 to 8
const SERVICES: Array[StringName] = [&"heal"]
const BODILESS_VOICES: Array[String] = ["npc_unholy", "npc_box_guest"]     # who speaks in the confessional and is no actor
## Property -> what the id refers to. A reference may name any definition (`any`).
const REF_SINGLE: Array[String] = [
	"combat_profile", "schedule_id", "weapon_id", "item_id", "truth_id", "deed_id", "place_id",
	"output_id", "ammo_item", "npc_id", "witness_id", "second_source_id", "shop_id",
]
const REF_ARRAY: Array[String] = ["loot", "move_ids", "next_moves", "among"]
const REF_DICT_KEYS: Array[String] = ["ingredients", "inputs"]
const POIS_PATH: String = "res://content_src/world/pois.json"     # a Truth's second source may be such a place
const SCRIPT_VARIABLE: int = 4096     # PROPERTY_USAGE_SCRIPT_VARIABLE

var failures: Array[String] = []
var defs: Dictionary[StringName, Resource] = {}
var text_keys: Dictionary[String, bool] = {}
var waived_keys: Array[String] = []      # patterns (`*` allowed) of text keys known to be missing
var waived_refs: Array[String] = []      # ids known to be unresolved
var waived_used: int = 0
var waived_motion: Dictionary[String, String] = {}      # "<def id>:<rule>" -> reason; owner task (art-direction.md 5.6)
var motion_used: Dictionary[String, bool] = {}
var motion_rules_path: String = "res://content/moves/motion_rules.tres"
var combat_feel_path: String = "res://content/moves/combat_feel.tres"


func fail(rule: String, detail: String) -> void:
	failures.append("fail %s %s" % [rule, detail])


## Runs every rule. `deeds_file` is a JSON with arrays of deed ids ("" = none required).
func run(content_dir: String, text_dir: String, deeds_file: String, waivers_file: String = "") -> void:
	_load_waivers(waivers_file)
	_load_text(text_dir)
	_load_defs(content_dir)
	_check_required_deeds(deeds_file)
	for id: StringName in defs:
		var res: Resource = defs[id]
		_walk(res, str(id))
	for id: StringName in defs:
		var res: Resource = defs[id]
		if res is ActorDef:
			_check_actor(res as ActorDef)
		elif res is TruthDef:
			_check_truth(res as TruthDef)
		elif res is DialogueDef:
			_check_dialogue(res as DialogueDef)
		elif res is ShopDef:
			_check_shop(res as ShopDef)
		elif res is RitualDef:
			_check_ritual(res as RitualDef)
		elif res is RegolaDef:
			_check_regola(res as RegolaDef)
	_check_motion()


# --- loading ---

func _collect(dir_path: String, ext: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	for sub: String in dir.get_directories():
		_collect(dir_path.path_join(sub), ext, out)
	for f: String in dir.get_files():
		if f.ends_with(ext):
			out.append(dir_path.path_join(f))


func _load_defs(content_dir: String) -> void:
	var files: Array[String] = []
	_collect(content_dir, ".tres", files)
	files.sort()
	var first_path: Dictionary[StringName, String] = {}
	for path: String in files:
		var res: Resource = load(path)
		if res == null:
			fail("load_failed", path)
			continue
		var raw: Variant = res.get("id")
		if raw == null:
			continue                      # tuning resources and other id-less files are not indexed
		var id: StringName = StringName(str(raw))
		if id == &"":
			fail("empty_id", path)
			continue
		if defs.has(id):
			fail("duplicate_id", "%s in %s and %s" % [id, first_path[id], path])
			continue
		defs[id] = res
		first_path[id] = path


func _load_text(text_dir: String) -> void:
	var files: Array[String] = []
	_collect(text_dir, ".csv", files)
	for path: String in files:
		var f: FileAccess = FileAccess.open(path, FileAccess.READ)
		if f == null:
			fail("text_unreadable", path)
			continue
		var header: PackedStringArray = f.get_csv_line()
		if header.is_empty() or header[0] != "keys":
			fail("text_header", "%s: first column must be `keys`" % path)
			continue
		while not f.eof_reached():
			var row: PackedStringArray = f.get_csv_line()
			if row.size() > 0 and not row[0].is_empty():
				if text_keys.has(row[0]):
					fail("text_key_duplicate", "%s in %s" % [row[0], path])
				text_keys[row[0]] = true


func _load_waivers(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var d: Dictionary = parsed
		var keys: Variant = d.get("text_keys", {})
		if keys is Dictionary:
			var kd: Dictionary = keys
			for k: Variant in kd:
				waived_keys.append(str(k))
		var refs: Variant = d.get("references", {})
		if refs is Dictionary:
			var rd: Dictionary = refs
			for k: Variant in rd:
				waived_refs.append(str(k))
		var motion: Variant = d.get("motion", {})
		if motion is Dictionary:
			var md: Dictionary = motion
			for k: Variant in md:
				if not str(k).begins_with("_"):
					waived_motion[str(k)] = str(md[k])


# --- rules ---

func _check_required_deeds(deeds_file: String) -> void:
	if deeds_file.is_empty() or not FileAccess.file_exists(deeds_file):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(deeds_file))
	if not (parsed is Dictionary):
		fail("deeds_file", "%s is not a JSON object" % deeds_file)
		return
	var d: Dictionary = parsed
	for section: Variant in d:
		var list: Variant = d[section]
		if str(section).begins_with("_") or not (list is Array):
			continue
		var ids: Array = list
		for deed_id: Variant in ids:
			var id: StringName = StringName(str(deed_id))
			if not defs.has(id):
				fail("deed_missing", "%s (%s)" % [id, section])
			elif not (defs[id] is DeedDef):
				fail("deed_wrong_type", "%s is not a DeedDef" % id)


func _walk(res: Resource, owner: String) -> void:
	for p: Dictionary in res.get_property_list():
		var usage: int = p["usage"]
		if (usage & SCRIPT_VARIABLE) == 0:
			continue
		var name: String = p["name"]
		var v: Variant = res.get(name)
		if name.ends_with("_key"):
			_check_text_key(str(v), owner, name)
		elif name in REF_SINGLE and not (name == "npc_id" and _is_bodiless(res, str(v))):
			_check_ref(str(v), owner, name)
		if v is Array:
			var arr: Array = v
			for item: Variant in arr:
				if name in REF_ARRAY:
					_check_ref(str(item), owner, name)
				if item is Resource:
					var sub: Resource = item
					_walk(sub, owner)
		elif v is Dictionary:
			var dict: Dictionary = v
			if name in REF_DICT_KEYS:
				for k: Variant in dict:
					_check_ref(str(k), owner, name)
		elif v is Resource:
			var child: Resource = v
			_walk(child, owner)


static func _is_bodiless(res: Resource, npc_id: String) -> bool:
	return res is DialogueDef and (res as DialogueDef).box != &"" and BODILESS_VOICES.has(npc_id)


func _check_text_key(key: String, owner: String, field: String) -> void:
	if key.is_empty() or text_keys.has(key):
		return
	for pattern: String in waived_keys:
		if key.match(pattern):
			waived_used += 1
			return
	fail("text_key_missing", "%s.%s = %s" % [owner, field, key])


func _check_ref(target: String, owner: String, field: String) -> void:
	if target.is_empty():
		return
	if not defs.has(StringName(target)):
		if field == "second_source_id" and _is_poi(target):
			return
		if target in waived_refs:
			waived_used += 1
			return
		fail("missing_reference", "%s.%s -> %s" % [owner, field, target])


func _is_poi(id: String) -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	if not (parsed is Dictionary):
		return false
	var file: Dictionary = parsed
	var list: Array = file.get("pois", [])
	return list.any(func(p: Dictionary) -> bool: return str(p.get("id", "")) == id)


func _check_actor(a: ActorDef) -> void:
	if a.can_lust and a.age_group != Enums.AgeGroup.ADULT:
		fail("lust_not_adult", "%s can_lust but age_group is not ADULT" % a.id)
	if ChildRules.age_error(a) != "":
		fail("child_age", "%s: %s" % [a.id, ChildRules.age_error(a)])
	if a.age_group == Enums.AgeGroup.CHILD and (a.weapon_id != &"" or a.combat_profile == VillageRules.WATCH_PROFILE \
			or String(a.id).begins_with("en_")):
		fail("child_armed", "%s is a child and is armed, of the watch or an enemy" % a.id)
	if a.age_group == Enums.AgeGroup.CHILD and not a.loot.is_empty():
		fail("child_loot", "%s is a child and has loot %s" % [a.id, str(a.loot)])
	if a.age_group == Enums.AgeGroup.CHILD:
		for id: StringName in defs:                     # no ingredient or recipe may name a child as its source
			var r: Resource = defs[id]
			if r is RecipeDef and (r as RecipeDef).inputs.has(a.id):
				fail("child_ingredient", "%s is a child used as input of %s" % [a.id, id])
			if r is RitualDef and (r as RitualDef).ingredients.has(a.id):
				fail("child_ingredient", "%s is a child used as ingredient of %s" % [a.id, id])


func _check_truth(t: TruthDef) -> void:
	if t.witness_id == &"" or t.second_source_id == &"" or t.witness_id == t.second_source_id:
		fail("truth_sources", "%s needs two different sources (witness_id, second_source_id)" % t.id)


func _check_dialogue(d: DialogueDef) -> void:
	var nodes: Dictionary[StringName, DialogueNode] = {}
	for n: DialogueNode in d.nodes:
		nodes[n.id] = n
	if not nodes.has(d.start_id):
		fail("dialogue_start", "%s start_id %s is not a node" % [d.id, d.start_id])
		return
	var reach: Dictionary[StringName, bool] = {}
	var todo: Array[StringName] = [d.start_id]
	while not todo.is_empty():
		var cur: StringName = todo.pop_back()
		if reach.has(cur):
			continue
		reach[cur] = true
		for nxt: StringName in _nexts(nodes[cur]):
			if nxt != &"" and not nodes.has(nxt):
				fail("dialogue_dangling", "%s node %s -> %s does not exist" % [d.id, cur, nxt])
			elif nxt != &"":
				todo.append(nxt)
	for id: StringName in nodes:
		if not reach.has(id):
			fail("dialogue_unreachable", "%s node %s cannot be reached from %s" % [d.id, id, d.start_id])
	# every reached node must be able to end the conversation
	var can_end: Dictionary[StringName, bool] = {}
	var changed: bool = true
	while changed:
		changed = false
		for id: StringName in reach:
			if can_end.has(id) or not nodes.has(id):
				continue
			var n: DialogueNode = nodes[id]
			var ends: bool = n.choices.is_empty() and n.next_id == &""
			for c: DialogueChoice in n.choices:
				if c.next_id == &"" or can_end.has(c.next_id):
					ends = true
			if n.choices.is_empty() and n.next_id != &"" and can_end.has(n.next_id):
				ends = true
			if n.text_key != &"" and not n.choices.is_empty():
				ends = true                      # "Leave..." stands under all answers
			if ends:
				can_end[id] = true
				changed = true
	for id: StringName in reach:
		if not can_end.has(id):
			fail("dialogue_no_exit", "%s node %s has no way to end the conversation" % [d.id, id])
	_check_talk(d)
	_check_counters(d, nodes)


## The rules of a conversation (studio/talk/plan.md): a fork always leads on, nobody is stuck or faced with more than four
## answers ("Say nothing..." and "Leave..." stand under them; in a dream, where nobody is shut out, silence always leads to a
## line), one temptation a line, and nothing is done in a dream. A node without a text is a fork.
func _check_talk(d: DialogueDef) -> void:
	var speaker: ActorDef = (defs[d.npc_id] as ActorDef) if defs.has(d.npc_id) else null
	var child: bool = speaker != null and not CedeRules.talk_target_allowed(speaker)
	for n: DialogueNode in d.nodes:
		var at: String = "%s node %s" % [d.id, n.id]
		if d.dream:
			_check_dream_effects(n.effects, at)
		if n.text_key == &"":
			var last: DialogueChoice = null if n.choices.is_empty() else n.choices[n.choices.size() - 1]
			if last == null or not last.conditions.is_empty():
				fail("dialogue_fork", "%s is a fork without a last branch that has no conditions" % at)
			continue
		if d.dream and (not n.voice.is_empty() or n.choices.any(func(c: DialogueChoice) -> bool: return not c.by_sin.is_empty())):
			fail("dialogue_dream", "%s has a voice or a sin's wording in a dream" % at)
		var plain: int = 0
		var forced: int = 0
		for c: DialogueChoice in n.choices:
			if d.dream:
				_check_dream_effects(c.effects, at)
			if c.cede_sin >= 0:
				forced += 1
				if child or (c.cede_sin == Enums.Sin.LUST and speaker != null and not CedeRules.lust_target_allowed(speaker)):
					fail("dialogue_tempts_forbidden", "%s tempts with a person who may never be part of it" % at)
			else:
				plain += 1
		if d.dream and not n.choices.is_empty() and n.silence_id == &"":
			fail("dialogue_dream_silence", "%s has answers and no line for a silence" % at)
		if plain > MAX_PLAIN_CHOICES:
			fail("dialogue_choice_count", "%s has %d answers, at most %d" % [at, plain, MAX_PLAIN_CHOICES])
		if forced > 1:
			fail("dialogue_two_cedes", "%s has %d answers that a sin forces, at most one" % [at, forced])
		if d.dream and forced > 0:
			fail("dialogue_dream", "%s tempts in a dream" % at)


func _check_dream_effects(effects: Array[Eff], at: String) -> void:
	for e: Eff in effects:
		if e is EffDeed or e is EffStanding or e is EffFindTruth or e is EffSpeakTruth:
			fail("dialogue_dream", "%s does a deed, Standing or a Truth in a dream" % at)


## A counter has a shop of its speaker and no answers of its own; only a forced avarice choice buys, and only where a counter
## sends those who cannot pay.
func _check_counters(d: DialogueDef, nodes: Dictionary[StringName, DialogueNode]) -> void:
	var poor: Dictionary[StringName, bool] = {}
	for n: DialogueNode in d.nodes:
		if n.poor_id != &"":
			poor[n.poor_id] = true
	for n: DialogueNode in d.nodes:
		var at: String = "%s node %s" % [d.id, n.id]
		if n.shop_id != &"":
			if not n.choices.is_empty() or n.text_key == &"" or d.dream:
				fail("dialogue_trade", "%s is a counter and has answers of its own, no words, or is in a dream" % at)
			if defs.has(n.shop_id) and (not (defs[n.shop_id] is ShopDef) or (defs[n.shop_id] as ShopDef).npc_id != d.npc_id):
				fail("dialogue_trade", "%s sells from %s, which is not the speaker's shop" % [at, n.shop_id])
		elif n.poor_id != &"":
			fail("dialogue_trade", "%s has a node for the poor and no counter" % at)
		for c: DialogueChoice in n.choices:
			if c.buys and (c.cede_sin != Enums.Sin.AVARICE or (nodes.has(n.id) and not poor.has(n.id) and not _branch_of(nodes, poor, n.id))):
				fail("dialogue_trade", "%s buys without Avarice, or no counter sends the poor there" % at)


## True when `id` is a branch of a fork that a counter sends the poor to.
func _branch_of(nodes: Dictionary[StringName, DialogueNode], forks: Dictionary[StringName, bool], id: StringName) -> bool:
	for f: StringName in forks:
		if nodes.has(f) and nodes[f].text_key == &"":
			for c: DialogueChoice in nodes[f].choices:
				if c.next_id == id:
					return true
	return false


func _check_shop(s: ShopDef) -> void:
	if s.offers.is_empty() or s.offers.size() > MAX_OFFERS:
		fail("shop_offer", "%s has %d offers, 1 to %d" % [s.id, s.offers.size(), MAX_OFFERS])
	for i: int in range(s.offers.size()):
		var o: ShopOffer = s.offers[i]
		var at: String = "%s offer %d" % [s.id, i + 1]
		var thing: bool = o.item_id != &"" or o.weapon_id != &"" or o.recipe_id != &""
		if thing == (o.service != &"") or (o.service != &"" and (not SERVICES.has(o.service) or o.name_key == &"")):
			fail("shop_offer", "%s must be an item, weapon or recipe, or a known service with a name" % at)
		if o.recipe_id != &"" and (o.name_key == &"" or o.item_id != &"" or o.weapon_id != &"" or not Content.has_def(o.recipe_id)):
			fail("shop_offer", "%s sells a page: a known recipe with a name, and nothing else" % at)
		if o.price < 1 or o.count < 1 or o.forced_price < 0 or o.forced_price > o.price:
			fail("shop_offer", "%s has price %d, forced %d, count %d" % [at, o.price, o.forced_price, o.count])
		if o.stock < 0 or (o.stock > 0 and o.restock_cycles < 1):
			fail("shop_offer", "%s has a stock of %d that comes back after %d days" % [at, o.stock, o.restock_cycles])


## The words of the assembly: the lists of keys, who says each statement, an answer that is whole, and a sentence for any
## caller where one is needed.
func _check_regola(d: RegolaDef) -> void:
	for key: StringName in d.none_keys + d.murmur_keys + d.sin_keys.values() + d.sin_reply_keys.values():
		_check_text_key(str(key), str(d.id), "keys")
	for npc: StringName in d.callers:
		if npc != Regola.OLD_CALLER:
			_check_ref(str(npc), str(d.id), "callers")
	for list: Array in [d.open, d.consent, d.refusal]:
		if not list.any(func(l: RegolaLine) -> bool: return l.who == &"" and l.conditions.is_empty()):
			fail("regola_caller", "%s has a sentence without one for any caller at any time" % d.id)
	for sin_id: int in [Enums.Sin.PRIDE, Enums.Sin.IRE, Enums.Sin.AVARICE, Enums.Sin.LUST]:
		if not d.sin_keys.has(sin_id) or not d.sin_reply_keys.has(sin_id):
			fail("regola_answer", "%s has no words of sin %d" % [d.id, sin_id])
	var seen: Dictionary[StringName, bool] = {}
	for st: RegolaStatement in d.statements:
		var at: String = "%s %s" % [d.id, st.id]
		if st.id == &"" or seen.has(st.id):
			fail("regola_statement", "%s: no id, or one twice" % at)
		seen[st.id] = true
		if st.side != RegolaRules.FOR and st.side != RegolaRules.AGAINST:
			fail("regola_statement", "%s is on the side '%s'" % [at, st.side])
		if not RegolaRules.is_class_who(st.who):
			_check_ref(str(st.who), at, "who")
		if st.text_key == &"" or (st.line_key != &"" and [st.true_key, st.true_reply_key, st.deny_key, st.deny_reply_key].has(&"")):
			fail("regola_statement", "%s lacks words" % at)


func _nexts(n: DialogueNode) -> Array[StringName]:
	var out: Array[StringName] = []
	if n.poor_id != &"":
		out.append(n.poor_id)
	if n.silence_id != &"":
		out.append(n.silence_id)
	for c: DialogueChoice in n.choices:
		out.append_array(c.by_sin_next.values())
	if n.choices.is_empty():
		out.append(n.next_id)
	for c: DialogueChoice in n.choices:
		out.append(c.next_id)
	return out


func _check_ritual(r: RitualDef) -> void:
	# Stub, M3: "every ritual ingredient obtainable" needs the harvest and trade data. Existence of the
	# ingredient ids is already checked by the reference rule; here the set is only checked to be non-negative.
	for k: StringName in r.ingredients:
		if r.ingredients[k] <= 0:
			fail("ritual_ingredient_count", "%s ingredient %s has count %d" % [r.id, k, r.ingredients[k]])


# --- motion (art-direction.md 5.6, architecture.md 6.5; the rules and thresholds live in MotionLint and motion_rules.tres) ---

func _check_motion() -> void:
	var rules: MotionRules = load(motion_rules_path) as MotionRules
	var feel: CombatFeel = load(combat_feel_path) as CombatFeel
	if rules == null or feel == null:
		fail("motion_rules_missing", "%s or %s does not load" % [motion_rules_path, combat_feel_path])
		return
	var lint: MotionLint = MotionLint.new(rules, feel)
	var owner_of: Dictionary[StringName, WeaponDef] = {}
	for id: StringName in defs:
		if defs[id] is WeaponDef:
			var w: WeaponDef = defs[id] as WeaponDef
			for mid: StringName in w.move_ids:
				owner_of[mid] = w
	var found: Array[Dictionary] = []
	var tracks: Dictionary[String, SwingTrack] = {}      # P3-V: the drawn swings, checked by the same peak and arc rules
	if ResourceLoader.exists(SwingTrack.PATH):
		tracks = SwingTrack.from_data((load(SwingTrack.PATH) as JSON).data)
	for id: StringName in defs:
		var res: Resource = defs[id]
		if res is MoveDef:
			var m: MoveDef = res as MoveDef
			var wpn: WeaponDef = owner_of[m.id] if owner_of.has(m.id) else null
			found.append_array(lint.check_move(m, wpn))
			found.append_array(lint.check_chain(m, defs, wpn))
			found.append_array(lint.check_tracks(m, wpn, tracks))
		elif res is ArchetypeDef:
			var arch: ArchetypeDef = res as ArchetypeDef
			var list: Array[AttackDef] = arch.attacks.duplicate()
			if arch.unarmed_attack != null:
				list.append(arch.unarmed_attack)
			for atk: AttackDef in list:
				found.append_array(lint.check_attack(arch, atk))
	for f: Dictionary in found:
		var key: String = "%s:%s" % [f["id"], f["rule"]]
		if waived_motion.has(key):
			motion_used[key] = true
			waived_used += 1
		else:
			fail(str(f["rule"]), str(f["detail"]))
	for key: String in waived_motion:
		if not motion_used.has(key):
			fail("motion_waiver_unused", "%s (%s) no longer fires: delete it from content_waivers.json" % [key, waived_motion[key]])
