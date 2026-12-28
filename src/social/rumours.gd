class_name Rumours
extends Node
## Rumours and the village's name for the player (studio/talk/plan.md step 5, rules in RumourRules, state in RunState). The
## statics read and change the run, so that a talk without a scene can; the node, a child of GameMain, only brings them the
## deeds, the bells and the days.

const STREAM: StringName = &"rumour"

static var _tuning: RumourTuning


func _ready() -> void:
	Bus.deed_committed.connect(on_deed)
	Bus.bell_rang.connect(on_bell)
	Bus.day_started.connect(on_day)


func _exit_tree() -> void:
	if Bus.deed_committed.is_connected(on_deed):
		Bus.deed_committed.disconnect(on_deed)
		Bus.bell_rang.disconnect(on_bell)
		Bus.day_started.disconnect(on_day)


func _physics_process(_delta: float) -> void:
	settle()


## Held: Godot reads a resource nobody holds from the disk each time it is loaded.
static func tuning() -> RumourTuning:
	if _tuning == null:
		_tuning = load(RumourTuning.PATH) as RumourTuning
	return _tuning


static func defs() -> Array[RumourDef]:
	var none: Array[RumourDef] = []
	return (Content.get_def(RumoursDef.ID) as RumoursDef).rumours if Content.has_def(RumoursDef.ID) else none


static func def_of(id: StringName) -> RumourDef:
	for d: RumourDef in defs():
		if d.id == id:
			return d
	return null


## Read only: a person nobody has asked about gets no state.
static func is_dead(npc_id: StringName) -> bool:
	return Game.state.valley.dead_npcs.has(npc_id) or (Game.state.npcs.has(npc_id) and not Game.state.npcs[npc_id].alive)


static func is_running(id: StringName) -> bool:
	var e: Dictionary = Game.state.run.rumours.get(id, {})
	var def: RumourDef = def_of(id)
	return not e.is_empty() and def != null and not (def.about != RumourDef.PLAYER and is_dead(def.about)) \
			and not RumourRules.is_over(e, Clock.absolute_hours(), tuning())


static func is_traced(id: StringName) -> bool:
	return is_running(id) and RumourRules.is_traced(Game.state.run.rumours[id], Clock.absolute_hours(),
			not is_dead(RumourRules.TOLD_TO), tuning())


## Starts a rumour, or renews one that runs: its stage stays.
static func start(id: StringName, by_player: bool) -> void:
	var def: RumourDef = def_of(id)
	if def == null or (def.about != RumourDef.PLAYER and is_dead(def.about)):
		return
	var rumours: Dictionary[StringName, Dictionary] = Game.state.run.rumours
	if not is_running(id):
		rumours[id] = RumourRules.entry(Clock.absolute_hours(), by_player)
		return
	rumours[id]["at"] = Clock.absolute_hours()
	if by_player:
		rumours[id]["told_by_player"] = true


## By the player. One about the player themselves (the priest's "Nothing") starts as if it had been seen: nobody told it.
static func tell(id: StringName) -> void:
	var def: RumourDef = def_of(id)
	if def != null and def.about == RumourDef.PLAYER:
		start(id, false)
		return
	Game.state.run.rumour_told_day = Clock.day()
	start(id, true)


static func may_tell() -> bool:
	return Game.state.run.rumour_told_day != Clock.day()


static func end(id: StringName) -> void:
	Game.state.run.rumours.erase(id)


## A deed that was seen starts what is told about it. A Truth is spoken to an elder, who is its witness.
static func on_deed(deed: Deed) -> void:
	if deed.witnesses <= 0 and deed.id != Soul.soul_tuning.truth_deed:
		return
	for d: RumourDef in defs():
		if d.from.has(deed.id):
			start(d.id, false)


static func on_bell(bell: Enums.Bell) -> void:
	settle()
	if bell == Enums.Bell.MIDNIGHT:
		return
	var t: RumourTuning = tuning()
	var now: float = Clock.absolute_hours()
	for e: Dictionary in Game.state.run.rumours.values():
		if RumourRules.moves(e, now, t):
			e["stage"] = RumourRules.stage_of(e) + 1
			e["at"] = now


static func on_day(_day: int) -> void:
	settle()
	Game.state.run.known_as = RumourRules.named(Game.state.run.known_as, running())


## Drops what is over, and writes down what has been traced.
static func settle() -> void:
	var rumours: Dictionary[StringName, Dictionary] = Game.state.run.rumours
	for id: StringName in rumours.keys():
		if not is_running(id):
			rumours.erase(id)
		elif is_traced(id):
			rumours[id]["traced"] = true


## The running rumours in the order of the content, as RumourRules reads them.
static func running() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if Game.state.run.rumours.is_empty():
		return out
	for d: RumourDef in defs():
		if is_running(d.id):
			var e: Dictionary = Game.state.run.rumours[d.id]
			out.append({"id": d.id, "stage": e["stage"], "heard": e["heard"], "weight": d.weight, "player": d.about == RumourDef.PLAYER})
	return out


## What somebody of these classes tells instead of their small talk, or &"". Asking marks the stage as heard.
static func tell_line(classes: Array[StringName]) -> StringName:
	if not (classes.has(SmallTalkRules.FOLK) or classes.has(SmallTalkRules.YOUTH)):
		return &""
	var open: Array[Dictionary] = running()
	if open.is_empty():
		return &""
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	if dice.randf() >= tuning().hear_chance:
		return &""
	var id: StringName = RumourRules.heard(open, dice.randf())
	if id == &"":
		return &""
	var e: Dictionary = Game.state.run.rumours[id]
	var stage: int = e["stage"]
	e["heard"] = stage
	return def_of(id).tell_keys[stage]


## The greeting with the player's name, or &"" for the usual one.
static func greet_line(classes: Array[StringName]) -> StringName:
	var def: RumourDef = def_of(Game.state.run.known_as)
	if def == null or def.greet_keys.is_empty() or not classes.has(SmallTalkRules.FOLK):
		return &""
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	if dice.randf() >= tuning().name_greet_chance:
		return &""
	return def.greet_keys[dice.randi_range(0, def.greet_keys.size() - 1)]


## A victim who has traced the player and not yet said so does not greet them.
static func snubs(npc_id: StringName) -> bool:
	for d: RumourDef in defs():
		if d.about == npc_id and not Game.flag(StringName("answered_for_" + String(d.id))) and is_traced(d.id):
			return true
	return false


## Nobody buys from who is talked about, so they give way.
static func price_factor(npc_id: StringName) -> float:
	for d: RumourDef in defs():
		if d.about == npc_id and is_running(d.id) and RumourRules.stage_of(Game.state.run.rumours[d.id]) >= 1:
			return tuning().price_factor
	return 1.0
