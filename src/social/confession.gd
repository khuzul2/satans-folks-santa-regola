class_name Confessions
extends Node
## What is told in the box and what comes of it (studio/talk/plan.md step 6; state in RunState). The statics read and change the
## run, so that a talk without a scene can; the node, a child of GameMain before Rumours, brings them the dawns and the deeds.
## No sin is ever lowered here.

const STREAM: StringName = &"confession"
const FLOUR_BURNED: StringName = &"flour_burned"
const LIE_CAME_TRUE: StringName = &"lie_came_true"
const ROBBED_SMITH: StringName = &"robbed_blacksmith"
const FLOUR_RUMOUR: StringName = &"rum_flour"
const SMITH: StringName = &"npc_blacksmith"
const BAKER: StringName = &"npc_baker"
const PLAYER_ID: StringName = &"player"
const SEEN_BY_ONE: int = 1

static var _tuning: ConfessionalTuning


func _ready() -> void:
	Bus.day_started.connect(on_day)
	Bus.deed_committed.connect(on_deed)


func _exit_tree() -> void:
	if Bus.day_started.is_connected(on_day):
		Bus.day_started.disconnect(on_day)
		Bus.deed_committed.disconnect(on_deed)


## Held: Godot reads a resource nobody holds from the disk each time it is loaded.
static func tuning() -> ConfessionalTuning:
	if _tuning == null:
		_tuning = load(ConfessionalTuning.PATH) as ConfessionalTuning
	return _tuning


## Kinds of which something was done and not yet told to the priest.
static func guilt() -> Array[StringName]:
	var t: ConfessionalTuning = tuning()
	var out: Array[StringName] = []
	for kind: StringName in ConfessionalRules.KINDS:
		if ConfessionalRules.count_of(kind, Game.state.run.deed_counts, t) > Game.state.run.confessed.get(kind, 0):
			out.append(kind)
	return out


## Kinds of which something is said about the player, or lies to be found.
static func stains() -> Array[StringName]:
	var out: Array[StringName] = []
	for kind: StringName in ConfessionalRules.STAINS:
		if not rumours_of(kind).is_empty() or (kind == ConfessionalRules.BLOOD and unfound_victim() != null):
			out.append(kind)
	return out


## The running rumours about the player of this kind.
static func rumours_of(kind: StringName) -> Array[RumourDef]:
	var t: ConfessionalTuning = tuning()
	var out: Array[RumourDef] = []
	for d: RumourDef in Rumours.defs():
		if d.about == RumourDef.PLAYER and Rumours.is_running(d.id) and ConfessionalRules.rumour_kind(d, t) == kind:
			out.append(d)
	return out


## The oldest body of one the player killed that nobody has found, or null.
static func unfound_victim() -> Evidence:
	var t: ConfessionalTuning = tuning()
	for e: Evidence in Game.state.world.evidence:
		if e.kind != Enums.EvidenceKind.BODY or e.found:
			continue
		var base: String = String(e.subject_id).get_slice("#", 0)
		for deed: StringName in t.murder_deeds:
			if Game.state.run.deed_counts.get("%s:%s" % [deed, base], 0) > 0:
				return e
	return null


static func confess(kind: StringName) -> void:
	Game.state.run.confessed[kind] = ConfessionalRules.count_of(kind, Game.state.run.deed_counts, tuning())


static func grant_grace() -> void:
	Game.state.run.grace_day = Clock.day()


static func owe(masses: int) -> void:
	Game.state.run.penance = maxi(Game.state.run.penance, masses)


## The sin rises at once; what is said goes at dawn.
static func unburden(kind: StringName) -> void:
	var t: ConfessionalTuning = tuning()
	if t.unburden_sins.has(kind):
		Soul.add_sin(t.unburden_sins[kind] as Enums.Sin, 1)
	Game.state.run.unburdens.append(kind)


static func by_morning(lie: StringName) -> void:
	Game.state.run.lies.append(lie)


## The dawn: yesterday's fire is out, what was taken off the player is gone and what was made up has happened.
static func on_day(_day: int) -> void:
	var run: RunState = Game.state.run
	Game.set_flag(FLOUR_BURNED, false)
	var lifted: Array[StringName] = run.unburdens.duplicate()
	run.unburdens.clear()
	for kind: StringName in lifted:
		_lift(kind)
	var lies: Array[StringName] = run.lies.duplicate()
	run.lies.clear()
	for lie: StringName in lies:
		_come_true(lie)


## The heaviest rumour of the kind goes, and the name with it if it was that rumour's. Blood that nobody talks of yet: one
## body is no evidence any more.
static func _lift(kind: StringName) -> void:
	var worst: RumourDef = null
	var score: int = 0
	for d: RumourDef in rumours_of(kind):
		var here: int = d.weight * (RumourRules.stage_of(Game.state.run.rumours[d.id]) + 1)
		if here > score or (here == score and Game.state.run.known_as == d.id):
			worst = d
			score = here
	if worst != null:
		Rumours.end(worst.id)
		if Game.state.run.known_as == worst.id:
			Game.state.run.known_as = &""
	elif kind == ConfessionalRules.BLOOD:
		var body: Evidence = unfound_victim()
		if body != null:
			Game.state.world.evidence.erase(body)


static func _come_true(lie: StringName) -> void:
	var t: ConfessionalTuning = tuning()
	match lie:
		&"flour":
			if Rumours.is_dead(BAKER):
				return
			Game.set_flag(FLOUR_BURNED)
			Rumours.start(FLOUR_RUMOUR, false)
			Soul.add_standing(t.flour_standing)
		&"smith":
			if Rumours.is_dead(SMITH):
				return
			Game.set_flag(ROBBED_SMITH)
			Game.change_pennies(t.smith_pennies)
			Soul.commit_deed(Soul.soul_tuning.theft_deed, Game.state.player.position, SEEN_BY_ONE, SMITH)
		&"man":
			var who: StringName = _a_man()
			if who == &"":
				return
			Game.kill_npc(who, PLAYER_ID, SEEN_BY_ONE)
	Game.set_flag(LIE_CAME_TRUE)


## One of those who may die of it (ConfessionalRules.may_die), by the stream `confession`; &"" for none. Somebody who has a
## body in the world at this moment is left out: a death without a blow would leave them standing.
static func _a_man() -> StringName:
	var open: Array[StringName] = ConfessionalRules.may_die(people()).filter(
			func(id: StringName) -> bool: return not Rumours.is_dead(id) and not _embodied(id))
	if open.is_empty():
		return &""
	return open[Rng.stream(STREAM).randi_range(0, open.size() - 1)]


static func _embodied(id: StringName) -> bool:
	var director: VillageDirector = VillageDirector.current()
	return director != null and director.body_of(id) != null


## Everybody of the content who lives in the village, as ConfessionalRules.may_die reads them.
static func people() -> Dictionary[StringName, Dictionary]:
	var looks: VillageLooks = VillageLooks.load_default()
	var out: Dictionary[StringName, Dictionary] = {}
	for res: Resource in Content.all_of(ActorDef):
		var def: ActorDef = res as ActorDef
		if def.schedule_id == &"" or not Content.has_def(def.schedule_id):
			continue
		var row: Dictionary = looks.people.get(String(def.id), {})
		out[def.id] = {"sex": str(row.get("sex", "")), "stage": str(row.get("stage", "")), "house": _house_of(def),
				"child": ChildRules.is_child(def), "watch": def.combat_profile == VillageRules.WATCH_PROFILE}
	return out


## The roof they sleep under, by their day.
static func _house_of(def: ActorDef) -> String:
	var house: String = ""
	for entry: ScheduleEntry in (Content.get_def(def.schedule_id) as ScheduleDef).entries:
		if String(entry.place_id).begins_with(ConfessionalRules.HOUSE_HOME):
			house = VillageChildren.house_of(entry.place_id)
	return house


## A crime that was seen: where, and when. A killing is booked without a place; the player stands by it.
static func on_deed(deed: Deed) -> void:
	if deed.witnesses <= 0:
		return
	var t: ConfessionalTuning = tuning()
	for kind: StringName in t.deeds:
		if t.deeds[kind].has(deed.id):
			var at: Vector3 = deed.position if deed.position != Vector3.ZERO else Game.state.player.position
			Game.state.run.crime = {"x": at.x, "y": at.y, "z": at.z, "at": Clock.absolute_hours()}
			return
