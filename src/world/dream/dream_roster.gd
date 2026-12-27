class_name DreamRoster
extends RefCounted
## Who sleeps in the dream village (content_src/village/dream_sleepers.json), read and checked. Everybody wears there
## what they wear by day (VillageLooks). How many lines each says is counted from the text, so the csv alone adds or removes them.

const PATH: String = "res://content_src/village/dream_sleepers.json"


class Entry extends RefCounted:
	var who: StringName = &""           # actor id
	var says: StringName = &""          # DREAM_<says>_1 ...
	var act: DreamSleeperPose.Act = DreamSleeperPose.Act.GATHER
	var at: Vector2 = Vector2.ZERO      # town xz
	var turn: float = 0.0               # from facing the well
	var wear: VillageLooks.Look = null  # what `dress` chose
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
		var act: String = JsonUtil.get_string(d, "act").to_upper()
		if e.who == &"" or e.says == &"" or not DreamSleeperPose.Act.has(act) or xz.size() != 2:
			errors.append("who, says, a known act and at [x, z] are needed: %s" % str(d))
			continue
		if seen.has(e.who):
			errors.append("twice: %s" % e.who)
			continue
		seen[e.who] = true
		e.act = DreamSleeperPose.Act[act]
		e.at = Vector2(JsonUtil.to_float(xz[0]), JsonUtil.to_float(xz[1]))
		e.turn = JsonUtil.get_float(d, "turn")
		out.append(e)
	return out


static func lines_of(says: StringName) -> int:
	var n: int = 0
	while true:
		var key: StringName = StringName("DREAM_%s_%d" % [says, n + 1])
		if TranslationServer.translate(key) == key:
			break
		n += 1
	return n


## Fills `wear`; who has nothing to wear is left out of `list` and told. `wear_of`: VillageDirector.wear_of; without a village one of the looks each could have.
static func dress(list: Array[Entry], wear_of: Callable = Callable()) -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	for i: int in range(list.size() - 1, -1, -1):
		var e: Entry = list[i]
		if wear_of.is_valid():
			e.wear = wear_of.call(e.who)
		if e.wear != null:
			continue
		var could: Array = looks.looks_for(e.who)
		if could.is_empty():
			push_error("DreamRoster: no body for %s" % e.who)
			list.remove_at(i)
		else:
			e.wear = could[absi(hash(e.who)) % could.size()]


## A few stand-ins that between them wear every body and do every act of the village (the prewarm builds these).
static func samples(list: Array[Entry]) -> Array[Entry]:
	var wears: Dictionary[StringName, VillageLooks.Look] = {}
	var acts: Array[DreamSleeperPose.Act] = [DreamSleeperPose.Act.AWAKE]
	for look: VillageLooks.Look in VillageLooks.load_default().all_looks():
		if not wears.has(look.body):
			wears[look.body] = look
	for e: Entry in list:
		if not acts.has(e.act):
			acts.append(e.act)
	var bodies: Array[StringName] = wears.keys()
	var out: Array[Entry] = []
	for i: int in range(maxi(bodies.size(), acts.size())):
		var e: Entry = Entry.new()
		e.who = list[i].who
		e.says = list[i].says
		e.at = list[i].at
		e.turn = list[i].turn
		e.act = acts[i % acts.size()]
		e.wear = wears[bodies[i % bodies.size()]]
		out.append(e)
	return out
