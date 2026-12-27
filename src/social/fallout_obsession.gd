class_name FalloutObsession
extends Node
## What an Obsessed person does (game-design.md 4; studio/talk/plan.md): gossip at the next bell (stage 1), then follow the
## player by day at a few metres and look (stage 2), then stand at the player's door at night (stage 3, and each night after).
## Words, looks and standing about only. Nobody under 17, ever: every pick asks CedeRules.lust_target_allowed. At most one of
## these a day for each. The stage is in NpcState; the days are run flags. A child of GameMain.

const DAY_FLAG: String = "obsessed_day:"
const NIGHT_FLAG: String = "obsessed_night:"
const FOLLOW_LINE: StringName = &"FALLOUT_FOLLOW"
const DOOR_LINE: StringName = &"FALLOUT_DOOR"

enum Kind { FOLLOW, DOOR }


class Errand:
	var kind: Kind = Kind.FOLLOW
	var walk: FalloutErrand = FalloutErrand.new()
	var brain: VillagerBrain = null
	var left_s: float = 0.0
	var said: bool = false
	var arrived: bool = false


var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var errands: Dictionary[StringName, Errand] = {}
var fallout: Fallout = null                  # who says the words
var _look_s: float = 0.0


func _ready() -> void:
	Bus.bell_rang.connect(_on_bell)


func _exit_tree() -> void:
	if Bus.bell_rang.is_connected(_on_bell):
		Bus.bell_rang.disconnect(_on_bell)
	for id: StringName in errands.keys():
		_end(id)


static func allowed(npc_id: StringName) -> bool:
	return CedeRules.lust_target_allowed(ChildRules.def_of(npc_id))


## Those who are Obsessed now, living, and may be.
func obsessed() -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in Game.state.npcs:
		var n: NpcState = Game.state.npcs[id]
		if n.obsessed_stage > 0 and n.alive and not Game.state.valley.dead_npcs.has(id) and allowed(id):
			out.append(id)
	return out


func _done(flag: String, id: StringName) -> bool:
	return Game.state.run.flags.get(StringName(flag + String(id)), 0) == Clock.day() + 1


func _mark(flag: String, id: StringName) -> void:
	Game.state.run.flags[StringName(flag + String(id))] = Clock.day() + 1


func _on_bell(bell: Enums.Bell) -> void:
	if not Soul.soul_tuning.discovery_bells.has(int(bell)):
		return
	for id: StringName in obsessed():
		if Game.npc(id).obsessed_stage == 1:
			Soul.obsession_event(id)          # books deed_gossip; Soul asks for their line
			_mark(DAY_FLAG, id)


func _physics_process(delta: float) -> void:
	_look_s -= delta
	if _look_s <= 0.0:
		_look_s = tuning.look_every_s
		_start_what_is_due()
	for id: StringName in errands.keys():
		_run(id, delta)


func _night() -> bool:
	var h: float = Clock.now_hours()
	return h >= tuning.night_from_hour or h < tuning.night_to_hour


func _day() -> bool:
	var h: float = Clock.now_hours()
	return h >= tuning.day_from_hour and h < tuning.day_to_hour


## The player where they can be followed: awake and alive.
func _player() -> Node3D:
	var node: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	var player: Player = node as Player
	return null if player != null and (player.dreaming or player.wounds.dead) else node


func _start_what_is_due() -> void:
	var director: VillageDirector = VillageDirector.current()
	var player: Node3D = _player()
	if director == null or player == null:
		return
	for id: StringName in obsessed():
		if errands.has(id) or director.is_called_away(id):
			continue
		var stage: int = Game.npc(id).obsessed_stage
		if stage == 2 and _day() and not _done(DAY_FLAG, id):
			var body: CombatActor = director.body_of(id)
			if body != null and director.may_talk(id) and body.global_position.distance_to(player.global_position) <= tuning.notice_m \
					and _free(body):
				_begin_follow(id, body)
		elif stage >= Soul.soul_tuning.obsessed_max_stage and _night() and not _done(NIGHT_FLAG, id):
			var door: PlaceDef = director.place_def(tuning.door_place)
			if door != null and player.global_position.distance_to(door.outside) <= tuning.door_call_m:
				var e: Errand = Errand.new()
				e.kind = Kind.DOOR
				e.left_s = tuning.door_stand_s
				errands[id] = e
				director.turn_out(id)         # out of bed and out of their own door


## Calm, awake and not in a talk: nothing else has the body.
func _free(body: CombatActor) -> bool:
	var brain: VillagerBrain = body.brain as VillagerBrain
	if brain == null or brain.provoked or brain.talking or brain.coming_out or body.body != CombatActor.Body.LIVE:
		return false
	var mood: VillageMood = brain.mood as VillageMood
	return mood == null or (mood.reaction == VillageRules.Reaction.NONE and not mood.is_fighting())


func _begin_follow(id: StringName, body: CombatActor) -> void:
	var e: Errand = Errand.new()
	e.left_s = tuning.follow_s
	e.walk.goal = body.global_position
	errands[id] = e
	_take(e, body)
	_mark(DAY_FLAG, id)
	Soul.obsession_event(id)


func _take(e: Errand, body: CombatActor) -> void:
	e.brain = body.brain as VillagerBrain
	e.brain.errand = e.walk
	e.brain.routine_paused = true


func _run(id: StringName, delta: float) -> void:
	var e: Errand = errands[id]
	var director: VillageDirector = VillageDirector.current()
	var player: Node3D = _player()
	if director == null or player == null or not Game.npc(id).alive or not allowed(id):
		_end(id)
		return
	var body: CombatActor = director.body_of(id)
	if e.kind == Kind.DOOR and e.brain == null:
		if not _night():
			_end(id)
		elif body != null and director.is_out(id) and _free(body):
			e.walk.goal = director.place_def(tuning.door_place).outside
			e.walk.stop_m = 0.5
			_take(e, body)
		return
	if body == null or body.brain != e.brain or e.brain.provoked:
		_end(id)
		return
	if e.brain.talking:
		return
	e.brain.routine_paused = true                  # a talk or a fright gave it back
	var near: float = body.global_position.distance_to(player.global_position)
	e.walk.look_at = player
	if e.kind == Kind.FOLLOW:
		e.walk.goal = player.global_position
		e.walk.stop_m = tuning.follow_stop_m
		e.left_s -= delta
		if not e.said and near <= tuning.follow_stop_m + 1.0:
			e.said = _say(id, FOLLOW_LINE)
		if e.left_s <= 0.0 or near > tuning.follow_lose_m or not _day():
			_end(id)
		return
	if not e.arrived and e.walk.arrived(body):
		e.arrived = true
		_mark(NIGHT_FLAG, id)
		Soul.obsession_event(id)
	if e.arrived:
		e.left_s -= delta
		if not e.said:
			e.said = _say(id, DOOR_LINE)
	if e.left_s <= 0.0 or not _night():
		_end(id)


func _say(id: StringName, key: StringName) -> bool:
	return fallout != null and fallout.say(id, key)


## Back to their day.
func _end(id: StringName) -> void:
	var e: Errand = errands[id]
	errands.erase(id)
	if e.brain != null and is_instance_valid(e.brain.actor):
		e.brain.errand = null
		var mood: VillageMood = e.brain.mood as VillageMood
		if not e.brain.provoked and not e.brain.talking \
				and (mood == null or (mood.reaction == VillageRules.Reaction.NONE and not mood.is_fighting())):
			e.brain.resume_routine()
	var director: VillageDirector = VillageDirector.current()
	if e.kind == Kind.DOOR and director != null:
		director.let_go(id)
