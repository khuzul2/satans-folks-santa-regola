class_name DreamRoster
extends RefCounted
## Who sleeps in the dream village (content_src/village/dream_sleepers.json), read and checked, and what body each
## wears there. How many lines each says is counted from the text, so the csv alone adds or removes them.

const PATH: String = "res://content_src/village/dream_sleepers.json"
const WATCH_BODY: String = "en_folk_watch"
const MEN: Array[String] = ["en_folk_lad", "en_folk_lad_b", "en_folk_lad_c", "en_folk_host", "en_folk_oldm"]
const WOMEN: Array[String] = ["en_folk_f", "en_folk_f_b", "en_folk_f_c", "en_folk_maid", "en_folk_maid_b",
		"en_folk_maid_c", "en_folk_oldw"]
const MEN_LOOKS: int = 3                # of YardFights.VILLAGER_BODIES the first are men, the rest women
const NEIGHBOURS: int = 4               # who stands this near in number should not wear the same body


class Entry extends RefCounted:
	var who: StringName = &""           # actor id
	var says: StringName = &""          # DREAM_<says>_1 ...
	var act: DreamSleeperPose.Act = DreamSleeperPose.Act.GATHER
	var at: Vector2 = Vector2.ZERO      # town xz
	var turn: float = 0.0               # from facing the well
	var body: String = ""               # the named only
	var bodies: Array[String] = []      # what `dress` chose, best first
	var awake: bool = false             # dead in the waking world (DreamTown decides)


static func load_default() -> Array[Entry]:
	var errors: Array[String] = []
	var out: Array[Entry] = parse(JSON.parse_string(FileAccess.get_file_as_string(PATH)), errors)
	for e: String in errors:
		push_error("DreamRoster: " + e)
	return out


## The entries of `data`; a faulty one is left out and told in `errors`.
static func parse(data: Variant, errors: Array[String]) -> Array[Entry]:
	var out: Array[Entry] = []
	if not data is Dictionary:
		errors.append("not a json object")
		return out
	var root: Dictionary = data
	var seen: Dictionary[StringName, bool] = {}
	for item: Variant in JsonUtil.get_array(root, "sleepers"):
		if not item is Dictionary:
			errors.append("not an object: %s" % str(item))
			continue
		var d: Dictionary = item
		var e: Entry = Entry.new()
		e.who = JsonUtil.get_sname(d, "who")
		e.says = JsonUtil.get_sname(d, "says")
		var xz: Array = JsonUtil.get_array(d, "at")
		if e.who == &"" or e.says == &"" or JsonUtil.get_string(d, "act") == "" or xz.size() != 2:
			errors.append("who, says, act and at [x, z] are needed: %s" % str(d))
			continue
		if seen.has(e.who):
			errors.append("twice: %s" % e.who)
			continue
		seen[e.who] = true
		e.act = act_of(JsonUtil.get_string(d, "act"), DreamSleeperPose.Act.GATHER)
		e.at = Vector2(JsonUtil.to_float(xz[0]), JsonUtil.to_float(xz[1]))
		e.turn = JsonUtil.get_float(d, "turn")
		e.body = JsonUtil.get_string(d, "body")
		out.append(e)
	return out


static func act_of(act_name: String, otherwise: DreamSleeperPose.Act) -> DreamSleeperPose.Act:
	var key: String = act_name.to_upper()
	if not DreamSleeperPose.Act.has(key):
		return otherwise        # REMOVE once the new acts (haul ... awake) are in DreamSleeperPose.Act: then an unknown name is an error
	var value: int = DreamSleeperPose.Act[key]
	return value as DreamSleeperPose.Act


static func lines_of(says: StringName) -> int:
	var n: int = 0
	while true:
		var key: StringName = StringName("DREAM_%s_%d" % [says, n + 1])
		if TranslationServer.translate(key) == key:
			break
		n += 1
	return n


## Fills `bodies`. The named have theirs; the watch wears the watch's; a villager the film body of their day, or one of
## their sex that the nearest do not wear. `look_of`: VillageDirector.look_of; without it the sex is drawn by name.
static func dress(list: Array[Entry], look_of: Callable = Callable()) -> void:
	var worn: Array[String] = []
	var pool: Array[int] = []           # the entries still to be given a body of their sex
	var looks: PackedInt32Array = []
	worn.resize(list.size())
	looks.resize(list.size())
	for i: int in range(list.size()):
		var e: Entry = list[i]
		var look: int = -1
		if look_of.is_valid():
			look = look_of.call(e.who)
		if look < 0:
			look = absi(hash(e.who)) % YardFights.VILLAGER_BODIES.size()
		looks[i] = look
		var day: String = YardFights.VILLAGER_BODIES[look]
		var def: ActorDef = Content.get_def(e.who) as ActorDef if Content.has_def(e.who) else null
		if e.body != "":
			worn[i] = e.body
		elif def != null and def.combat_profile == &"en_watchman":
			worn[i] = WATCH_BODY
		elif ExactBody.light_file(day) != "":
			worn[i] = day.get_file().get_basename()
		else:
			pool.append(i)
	var near: Array[PackedInt32Array] = neighbours(list)
	var used: Dictionary[String, int] = {}
	for i: int in pool:
		var choice: Array[String] = MEN if looks[i] < MEN_LOOKS else WOMEN
		var first: int = absi(hash(list[i].who)) % choice.size()
		var best: String = ""
		var best_cost: int = 1 << 30
		for n: int in range(choice.size()):
			var body: String = choice[(first + n) % choice.size()]
			var cost: int = used.get(body, 0)
			for k: int in range(list.size()):
				if worn[k] == body and (near[i].has(k) or near[k].has(i)):
					cost += 1000
			if cost < best_cost:
				best_cost = cost
				best = body
		worn[i] = best
		used[best] = used.get(best, 0) + 1
	for i: int in range(list.size()):
		var plain: String = YardFights.VILLAGER_BODIES[looks[i]].get_file().get_basename()
		list[i].bodies = [worn[i], plain]


## For each entry the indices of the nearest others.
static func neighbours(list: Array[Entry]) -> Array[PackedInt32Array]:
	var out: Array[PackedInt32Array] = []
	for i: int in range(list.size()):
		var by_far: Array[Vector2] = []             # distance, index
		for k: int in range(list.size()):
			if k != i:
				by_far.append(Vector2(list[i].at.distance_to(list[k].at), float(k)))
		by_far.sort()
		var near: PackedInt32Array = []
		for n: int in range(mini(NEIGHBOURS, by_far.size())):
			near.append(int(by_far[n].y))
		out.append(near)
	return out


## A few stand-ins that between them wear every body and do every act of the village (the prewarm builds these).
static func samples(list: Array[Entry]) -> Array[Entry]:
	var bodies: Array[String] = []
	var acts: Array[DreamSleeperPose.Act] = []
	for e: Entry in list:
		if e.body != "" and not bodies.has(e.body):
			bodies.append(e.body)
		if not acts.has(e.act):
			acts.append(e.act)
	for body: String in MEN + WOMEN + ([WATCH_BODY] as Array[String]):
		if not bodies.has(body):
			bodies.append(body)
	var out: Array[Entry] = []
	for i: int in range(mini(maxi(bodies.size(), acts.size()), list.size())):
		var e: Entry = Entry.new()
		e.who = list[i].who
		e.says = list[i].says
		e.at = list[i].at
		e.turn = list[i].turn
		e.act = acts[i % acts.size()]
		e.bodies = [bodies[i % bodies.size()]]
		out.append(e)
	return out
