class_name Journal
extends Node
## The player's journal (game-design.md 14): what was seen and when. The statics read the run and write into RunState; the
## node, a child of GameMain, looks a few times a second and hears the Bus. Nothing is written in the yard, in a dream or
## after the run is over. Flags, Truths, Shadow and the village's name are read from the run itself, so that a loaded save
## is noted like any other.

## Something new stands in the book: the page it is on (a JournalPage kind, or &"places").
signal changed(page: StringName)

const FIRST: StringName = &"first"
const NEXT: StringName = &"next"
const TRUTHS: StringName = &"truths"
const STORIES: StringName = &"stories"
const NOTES: StringName = &"notes"
const FORMULAS: StringName = &"formulas"
const PEOPLE: StringName = &"people"
const DAYS: StringName = &"days"
const PLACES: StringName = &"places"
const ARRIVAL_PLACE: StringName = &"poi_arrival"      # the road the player came by: the arrival's own line says it
const POIS_PATH: String = "res://content_src/world/pois.json"
const EYE_M: float = 1.6
const BODY_M: float = 0.4

static var _current: Journal = null
static var _tuning: JournalTuning
static var _spots: Dictionary[StringName, Vector3] = {}      # POI id -> (x, z, radius)

var _wait_s: float = 0.0
var _shown: Dictionary[StringName, bool] = {}     # "page:key" on the pages at the last look
var _run: RunState = null                         # whose pages `_shown` holds
var _stamp: int = 0                               # of what the run held at that look


static func current() -> Journal:
	return _current if is_instance_valid(_current) else null


static func tuning() -> JournalTuning:
	if _tuning == null:
		_tuning = load(JournalTuning.PATH) as JournalTuning
	return _tuning


static func def() -> JournalDef:
	return Content.get_def(JournalDef.ID) as JournalDef


func _enter_tree() -> void:
	_current = self


func _ready() -> void:
	Bus.actor_died.connect(_on_actor_died)
	Bus.truth_spoken.connect(_on_truth_spoken)
	Bus.day_started.connect(_on_day)


func _exit_tree() -> void:
	if Bus.actor_died.is_connected(_on_actor_died):
		Bus.actor_died.disconnect(_on_actor_died)
		Bus.truth_spoken.disconnect(_on_truth_spoken)
		Bus.day_started.disconnect(_on_day)
	if _current == self:
		_current = null


func _physics_process(delta: float) -> void:
	_wait_s -= delta
	if _wait_s > 0.0:
		return
	_wait_s = tuning().check_s
	look()


## One look: where the player is, what lies before their eyes, what the run holds, and what is new on the pages.
func look() -> void:
	if not is_writing():
		return
	var main: GameMain = get_parent() as GameMain
	if main != null and main.player != null:
		see_place(main.player.global_position)
		if main.player.camera != null:
			see_bodies(main.player.camera)
	var stamp: int = _stamp_of_run()
	if stamp == _stamp and _run == Game.state.run:
		return                                   # nothing has happened: the pages are not gone through again
	_stamp = stamp
	sync()
	_tell()


## A number that changes with anything that can change what is written: far cheaper than finding out what.
static func _stamp_of_run() -> int:
	var run: RunState = Game.state.run
	var dead: int = Game.state.valley.dead_npcs.size()
	for id: StringName in Game.state.npcs:
		if not Game.state.npcs[id].alive:
			dead += 1
	return hash([run.flags.hash(), run.deed_counts.hash(), run.cap_totals.hash(), run.truths_found.size(), run.truths_spoken.size(),
			run.places_seen.size(), run.day_notes.hash(), run.known_as, run.shadow_points, Soul.shadow(), Soul.status(),
			Game.state.time.day, dead, run.recipes.hash(), run.formula_halves.hash()])


## What the conditions of the journal may ask (flags, Truths, deeds and the dead), read in place and not copied. A death counts
## once the journal knows of it, so that no page gives away one that happened out of sight; who died before this run is gone.
static func _facts() -> TalkFacts:
	var facts: TalkFacts = TalkFacts.new()
	var run: RunState = Game.state.run
	facts.flags = run.flags                  # read only
	facts.truths_found.assign(run.truths_found)
	facts.truths_spoken.assign(run.truths_spoken)
	facts.status = Soul.status()
	facts.shadow = Soul.shadow()
	for key: String in run.deed_counts:      # "deed_id:subject_id"
		if run.deed_counts[key] > 0:
			facts.deeds[StringName(key.get_slice(":", 0))] = true
	var start: int = run.flags.get(ValleyCalendar.RUN_START, 0)
	for id: StringName in Game.state.valley.dead_npcs:
		if Game.state.valley.dead_npcs[id] < start or knows_dead(id):
			facts.dead[id] = true
	for id: StringName in Game.state.npcs:
		if not Game.state.npcs[id].alive and (_died_day(id) < start or knows_dead(id)):
			facts.dead[id] = true
	return facts
## Whether the journal is being written: in the valley, awake, alive.
func is_writing() -> bool:
	if Game.state.run.ending >= 0 or Game.state.run.flags.has(NextRun.RUN_OVER):
		return false
	var main: GameMain = get_parent() as GameMain
	if main != null and (not main.is_ready_to_play or main.in_yard or main.curtain != null \
			or (main.visit != null and main.visit.is_active())):
		return false
	var dream: DreamWorld = DreamWorld.active(get_tree())
	return dream == null or not dream.inside


func _on_day(_day: int) -> void:
	if is_writing():
		sync()


func _on_truth_spoken(truth_id: StringName, elder_id: StringName) -> void:
	if not is_writing():
		return
	Game.state.run.truth_elder[truth_id] = elder_id
	sync()


func _on_actor_died(actor_id: StringName, killer_id: StringName, _witnesses: int) -> void:
	if not is_writing() or killer_id != Soul.soul_tuning.player_id or not VillageRules.of_the_village(actor_id):
		return
	note_killing(actor_id)


## Somebody of the village died by the player's hand.
static func note_killing(actor_id: StringName) -> void:
	var base: StringName = StringName(String(actor_id).get_slice("#", 0))
	if JournalRules.is_key_person(def(), base):
		if not knows_dead(base):
			_write(JournalRules.DEATH_BY_ME, base)
	else:
		_write(JournalRules.DEATH_FOLK, base)


## A rite at the crossing is over: done (`id`: the home that sleeps) or spoiled (`id`: the ritual).
static func note_rite(done: bool, id: StringName) -> void:
	_write(JournalRules.RITE if done else JournalRules.RITE_SPOILED, id)


## A key person is known to be dead once their death is written.
static func knows_dead(npc_id: StringName) -> bool:
	var notes: Array[Dictionary] = Game.state.run.day_notes
	return JournalRules.has_note(notes, JournalRules.DEATH, npc_id) or JournalRules.has_note(notes, JournalRules.DEATH_BY_ME, npc_id)


## The player has seen the body of a key person.
static func note_body(npc_id: StringName) -> void:
	if JournalRules.is_key_person(def(), npc_id) and Rumours.is_dead(npc_id) and not knows_dead(npc_id):
		_write(JournalRules.DEATH, npc_id)


## The named stones that never move and have been near enough to (Pontirol is NamedStones' own to remember).
static func stones_seen() -> Array[StringName]:
	var out: Array[StringName] = []
	for spot: JournalMap.Spot in JournalMap.spots():
		if spot.id != JournalMap.PONTIROL and spot.number < 0 and String(spot.id).begins_with("stone_") \
				and Game.state.run.places_seen.has(spot.id):
			out.append(spot.id)
	return out


## The dead key persons before the player's eyes: near enough, on screen, nothing of the world in between.
func see_bodies(camera: Camera3D) -> void:
	if not camera.is_inside_tree():
		return
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var actor: CombatActor = n as CombatActor
		if actor == null or not actor.is_dead() or not JournalRules.is_key_person(def(), actor.actor_id) or knows_dead(actor.actor_id):
			continue
		var at: Vector3 = actor.global_position + Vector3.UP * BODY_M
		if camera.global_position.distance_to(at) > tuning().body_seen_m or not camera.is_position_in_frustum(at):
			continue
		var ray: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(camera.global_position, at, Layers.WORLD | Layers.DOOR)
		if camera.get_world_3d().direct_space_state.intersect_ray(ray).is_empty():
			note_body(actor.actor_id)


## The places the player now stands at are seen. `at`: the player's position in the valley.
static func see_place(at: Vector3) -> void:
	var seen: Dictionary[StringName, int] = Game.state.run.places_seen
	for place: JournalPlace in def().places:
		if seen.has(place.id):
			continue
		var spot: Vector3 = _spot(place.id)
		if Vector2(at.x - spot.x, at.z - spot.y).length() > spot.z + tuning().place_margin_m:
			continue
		seen[place.id] = Clock.day()
		if place.id != ARRIVAL_PLACE:
			_write(JournalRules.PLACE, place.id)
	for spot: JournalMap.Spot in JournalMap.spots():
		if spot.id == JournalMap.PONTIROL or not String(spot.id).begins_with("stone_") or seen.has(spot.id):
			continue
		if Vector2(at.x - spot.world.x, at.z - spot.world.y).length() <= tuning().stone_near_m:
			seen[spot.id] = Clock.day()


static func _spot(id: StringName) -> Vector3:
	if _spots.is_empty():
		var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
		for entry: Variant in JsonUtil.get_array(root, "pois"):
			var poi: Dictionary = entry
			_spots[StringName(JsonUtil.get_string(poi, "id"))] = Vector3(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"),
					JsonUtil.get_float(poi, "radius"))
	return _spots.get(id, Vector3.ZERO)


## Writes down, once, what the run holds and the book does not.
static func sync() -> void:
	var run: RunState = Game.state.run
	var notes: Array[Dictionary] = run.day_notes
	var start: int = run.flags.get(ValleyCalendar.RUN_START, 0)
	if not JournalRules.has_note(notes, JournalRules.ARRIVED):
		notes.push_front(JournalRules.note(start, JournalRules.ARRIVED))
		_say_days()
	for person: JournalPerson in def().people:
		var id: StringName = person.npc_id
		if Game.flag(JournalRules.met_flag(id)) and not JournalRules.has_note(notes, JournalRules.MET, id):
			_write(JournalRules.MET, id)
		# Dead unseen: the news is there the next morning. Who died before this run is nobody the player knew.
		var died: int = _died_day(id)
		if died >= start and died < Clock.day() and not knows_dead(id):
			_write(JournalRules.DEATH, id)
	for id: StringName in run.truths_found:
		if not JournalRules.has_note(notes, JournalRules.TRUTH_FOUND, id):
			_write(JournalRules.TRUTH_FOUND, id)
	for id: StringName in run.truths_spoken:
		if not JournalRules.has_note(notes, JournalRules.TRUTH_SPOKEN, id):
			_write(JournalRules.TRUTH_SPOKEN, id)
	var level: int = Soul.shadow()
	var last: int = maxi(run.shadow_start, String(JournalRules.newest(notes, JournalRules.SHADOW)).to_int())
	if level > last:
		_write(JournalRules.SHADOW, StringName(str(level)))
	if run.known_as != &"" and run.known_as != JournalRules.newest(notes, JournalRules.NAMED):
		_write(JournalRules.NAMED, run.known_as)


static func _write(kind: StringName, id: StringName) -> void:
	JournalRules.add_note(Game.state.run.day_notes, JournalRules.note(Clock.day(), kind, id), tuning().ordinary_kept)
	_say_days()


static func _say_days() -> void:
	if current() != null:
		current().changed.emit(DAYS)


static func _died_day(npc_id: StringName) -> int:
	if Game.state.valley.dead_npcs.has(npc_id):
		return Game.state.valley.dead_npcs[npc_id]
	var npc: NpcState = Game.state.npcs.get(npc_id)
	return npc.died_day if npc != null and not npc.alive else -1


## Says which pages hold something that was not there at the last look. The first look of a run only remembers.
func _tell() -> void:
	var now: Dictionary[StringName, bool] = {}
	var pages_new: Array[StringName] = []
	var fresh: bool = _run != Game.state.run
	_run = Game.state.run
	for entry: Array in _keys():
		var page: StringName = entry[0]
		var mark: StringName = StringName("%s:%s" % entry)
		now[mark] = true
		if not fresh and not _shown.has(mark) and not pages_new.has(page):
			pages_new.append(page)
	_shown = now
	for page: StringName in pages_new:
		changed.emit(page)


## [page, key] of everything that is derived from the run (the days say for themselves).
static func _keys() -> Array[Array]:
	var d: JournalDef = def()
	var facts: TalkFacts = _facts()
	var out: Array[Array] = [[FIRST, JournalRules.status_key(d, facts.status)], [FIRST, JournalRules.suns_key(d, facts.shadow)],
			[NEXT, JournalRules.lead_key(d, facts)]]
	for key: StringName in _deed_keys(d):
		out.append([FIRST, key])
	for id: StringName in Game.state.run.truths_found:
		out.append([TRUTHS, id])
	for id: StringName in Game.state.run.truths_spoken:
		out.append([TRUTHS, "spoken_" + String(id)])
	for story: JournalStory in JournalRules.stories(d, facts):
		out.append([STORIES, story.id])
	for key: StringName in JournalRules.note_keys(d, facts):
		out.append([NOTES, key])
	for id: StringName in Game.state.run.recipes:
		out.append([FORMULAS, id])
	if _rite_known() != null:
		out.append([FORMULAS, Rites.SMALL_HOURS])
	for person: JournalPerson in JournalRules.met_people(d, facts):
		out.append([PEOPLE, person.npc_id])
		if knows_dead(person.npc_id):
			out.append([PEOPLE, "dead_" + String(person.npc_id)])
	for place: JournalPlace in d.places:
		var state: JournalRules.PlaceState = JournalRules.place_state(place, Game.state.run.places_seen.has(place.id), facts)
		if state != JournalRules.PlaceState.UNKNOWN:
			out.append([PLACES, "%s_%d" % [place.id, state]])
	for id: StringName in stones_seen():
		out.append([PLACES, id])
	return out


static func _deed_keys(d: JournalDef) -> Array[StringName]:
	var defs: Dictionary[StringName, DeedDef] = {}
	for line: JournalDeed in d.deeds:
		defs[line.deed_id] = Content.deed(line.deed_id)
	return JournalRules.deed_keys(d, defs, Game.state.run.deed_counts, Game.state.run.cap_totals)


## Every place of the map: {"id", "state": JournalRules.PlaceState, "name", "short"}.
static func places() -> Array[Dictionary]:
	var facts: TalkFacts = _facts()
	var out: Array[Dictionary] = []
	for place: JournalPlace in def().places:
		var name: String = _tr(place.name_key)
		out.append({"id": place.id, "state": JournalRules.place_state(place, Game.state.run.places_seen.has(place.id), facts),
				"name": name, "short": name if place.short_key == &"" else _tr(place.short_key)})
	return out


## The pages in their order; "first" and "next" are always there, the others once they hold something.
## Styles: "text" (status), "suns" (with "count"), "deed", "lead", "truth" and "aside" (spoken or not), "name", "story",
## "note", "person", "dead", "day" (the date; "day" = the run's day from 0, "date" = Vector2i(month, day)), "line";
## "truth" also holds "truth" = its id. The days go from the latest back.
static func pages() -> Array[JournalPage]:
	var d: JournalDef = def()
	var facts: TalkFacts = _facts()
	var run: RunState = Game.state.run
	var out: Array[JournalPage] = []
	var first: JournalPage = JournalPage.new(FIRST, _key(d.head_keys, &"first"))
	_line(first, &"text", JournalRules.status_key(d, facts.status))
	var suns: StringName = JournalRules.suns_key(d, facts.shadow)
	first.add(&"suns", _tr(suns), {"count": facts.shadow, "id": suns})
	var deeds: Array[StringName] = _deed_keys(d)
	for key: StringName in deeds:
		_line(first, &"deed", key)
	if deeds.is_empty() and run.shadow_points == 0:
		_line(first, &"deed", d.deeds_none_key)
	out.append(first)
	var next: JournalPage = JournalPage.new(NEXT, _key(d.head_keys, &"next"))
	_line(next, &"lead", JournalRules.lead_key(d, facts))
	out.append(next)
	var truths: JournalPage = JournalPage.new(TRUTHS, _key(d.head_keys, &"truths"))
	for id: StringName in JournalRules.truth_ids(run.truths_found, run.truths_spoken):
		var words: StringName = Content.truth(id).journal_key
		truths.add(&"truth", _tr(words), {"truth": id, "id": words})
		if not run.truths_spoken.has(id):
			truths.add(&"aside", _tr(_key(d.head_keys, &"unspoken")), {"id": "unspoken|%s" % id})
		elif run.truth_elder.has(id):
			var elder: StringName = run.truth_elder[id]
			truths.add(&"aside", _named(_key(d.head_keys, &"spoken"), _called(elder)), {"id": "spoken|%s|%s" % [id, elder]})
	_add_if_any(out, truths)
	var stories: JournalPage = JournalPage.new(STORIES, _key(d.head_keys, &"stories"))
	for story: JournalStory in JournalRules.stories(d, facts):
		stories.add(&"name", _person_name(story.npc_id), {"id": story.npc_id})
		_line(stories, &"story", story.one_key)
		_line(stories, &"story", story.two_key)
	_add_if_any(out, stories)
	var notes: JournalPage = JournalPage.new(NOTES, _key(d.head_keys, &"notes"))
	for key: StringName in JournalRules.note_keys(d, facts):
		_line(notes, &"note", key)
	_add_if_any(out, notes)
	_add_if_any(out, _formulas_page(d))
	var people: JournalPage = JournalPage.new(PEOPLE, _key(d.head_keys, &"people"))
	for person: JournalPerson in JournalRules.met_people(d, facts):
		people.add(&"name", _person_name(person.npc_id), {"id": person.npc_id})
		_line(people, &"person", person.met_key)
		if knows_dead(person.npc_id):
			people.add(&"dead", _tr(_key(d.head_keys, &"dead")), {"id": "dead|%s" % person.npc_id})
	_add_if_any(out, people)
	_add_if_any(out, _days_page(d))
	return out


## The potions known, in the player's words, and R1's rite once its page is held (studio/craft/plan.md).
static func _formulas_page(d: JournalDef) -> JournalPage:
	var page: JournalPage = JournalPage.new(FORMULAS, _key(d.head_keys, &"formulas"))
	for id: StringName in Game.state.run.recipes:
		var recipe: RecipeDef = Content.recipe(id)
		if recipe == null:
			continue
		page.add(&"name", _tr(recipe.name_key), {"id": id})
		var upper: String = String(id).to_upper()
		_line(page, &"note", StringName("FORMULA_%s_IN" % upper))
		_line(page, &"note", StringName("FORMULA_%s_DOES" % upper))
	var rite: RitualDef = _rite_known()
	if rite != null:
		page.add(&"name", _tr(rite.name_key), {"id": rite.id})
		var names: PackedStringArray = PackedStringArray()
		for item: StringName in rite.lay_order:
			names.append(_tr(Content.item(item).name_key).to_lower())
		var order: String = _tr(&"FORMULA_RITE_ORDER").format({"items": _tr(&"FORMULA_RITE_THEN").join(names)})
		page.add(&"note", order, {"id": "order|%s" % rite.id})
		_line(page, &"note", StringName("FORMULA_%s_DOES" % String(rite.id).to_upper()))
	return page


## R1's formula when the run holds its half (CR-3 makes the RitualDef).
static func _rite_known() -> RitualDef:
	if not Content.has_def(Rites.SMALL_HOURS):
		return null
	var rite: RitualDef = Content.ritual(Rites.SMALL_HOURS)
	for half: StringName in rite.formula_halves:
		if Game.state.run.formula_halves.has(half):
			return rite
	return null


## A line that is one text key: the key is what makes it the same line in any language (JournalSheet.sig_of).
static func _line(page: JournalPage, style: StringName, key: StringName) -> void:
	page.add(style, _tr(key), {"id": key})


static func _days_page(d: JournalDef) -> JournalPage:
	var page: JournalPage = JournalPage.new(DAYS, _key(d.head_keys, &"days"))
	var start: int = Game.state.run.flags.get(ValleyCalendar.RUN_START, 0)
	var days: Array[Array] = JournalRules.by_day(Game.state.run.day_notes)
	days.reverse()                          # the latest day first
	for day_notes: Array in days:
		var head: Dictionary = day_notes[0]
		var written: int = head["day"]
		var day: int = ValleyCalendar.run_day(written, start)
		var date: Vector2i = ValleyCalendar.month_day(day)
		var month_key: StringName = d.date_keys.get(date.x, &"")
		page.add(&"day", _tr(month_key).format({"day": date.y}), {"day": day, "date": date, "id": written})
		for n: Dictionary in day_notes:
			var line: String = _day_line(d, StringName(str(n["kind"])), StringName(str(n["id"])))
			if not line.is_empty():
				page.add(&"line", line, {"id": "%s|%s" % [n["kind"], n["id"]]})
	return page


## "" for a note of something that the content no longer has.
static func _day_line(d: JournalDef, kind: StringName, id: StringName) -> String:
	match kind:
		JournalRules.TRUTH_FOUND:
			return _tr(_key(d.truth_found_keys, id))
		JournalRules.MET, JournalRules.DEATH, JournalRules.DEATH_BY_ME:
			return _named(_key(d.day_keys, kind), _called(id))
		JournalRules.TRUTH_SPOKEN:
			var elder: StringName = _key(Game.state.run.truth_elder, id)
			return "" if elder == &"" else _named(_key(d.day_keys, kind), _called(elder))
		JournalRules.NAMED:
			var rumour: RumourDef = Rumours.def_of(id)
			return "" if rumour == null else _named(_key(d.day_keys, kind), _tr(rumour.name_key))
		JournalRules.RITE:
			return _named(_key(d.day_keys, kind), _tr(Rites.home_name_key(id)))
		JournalRules.PLACE:
			for place: JournalPlace in d.places:
				if place.id == id:
					var name: String = _tr(place.name_key)
					return _named(_key(d.day_keys, kind), _in_a_sentence(name))
			return ""
	return _tr(_key(d.day_keys, kind))


## A place's name within a sentence: only a leading "The " is written small, a name keeps its capital.
static func _in_a_sentence(name: String) -> String:
	return "the " + name.substr(4) if name.begins_with("The ") else name


static func _key(table: Dictionary[StringName, StringName], name: StringName) -> StringName:
	return table[name] if table.has(name) else &""


static func _add_if_any(out: Array[JournalPage], page: JournalPage) -> void:
	if not page.blocks.is_empty():
		out.append(page)


static func _tr(key: StringName) -> String:
	return "" if key == &"" else String(TranslationServer.translate(key))


static func _named(key: StringName, name: String) -> String:
	return _tr(key).format({"name": name})


static func _person_name(npc_id: StringName) -> String:
	return _tr(Content.actor(npc_id).name_key) if Content.has_def(npc_id) else ""


## Within a sentence: "the smith". Somebody the book has no page for goes by the full name.
static func _called(npc_id: StringName) -> String:
	for person: JournalPerson in def().people:
		if person.npc_id == npc_id and person.called_key != &"":
			return _tr(person.called_key)
	return _person_name(npc_id)
