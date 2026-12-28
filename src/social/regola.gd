class_name Regola
extends Node
## The Regola (studio/talk/plan.md step 7, rules in RegolaRules): at Sext of the fourth day the village comes to the well, those
## who have something to say say it, the player may answer one of them, and hands decide whether this is a guest or a
## stranger. Only words come of it. A child of GameMain. What must outlive a load is in RunState.regola.

enum Phase { OFF, GATHER, SPEAK, WINDOW, ANSWER, LEAVE }

const STREAM: StringName = &"regola"
const INNKEEPER: StringName = &"npc_innkeeper"
const MET_INNKEEPER: StringName = &"met_innkeeper"
const OLD_CALLER: StringName = &"old"
const HIDING_STAGE: int = 2                  # of the Obsessed: they do not show themselves
const SPOT_R: float = 0.3                    # a body, where somebody is to stand
const PLAYER_ROOM_M: float = 1.0             # round the player: nobody is sent to where they stand
const FLOOR_UP_M: float = 1.2
const ON_MESH_M: float = 0.35
const EYE_M: float = 1.5
const HURRY_SHARE: float = 0.75              # of `wait_s`: who lives far walks briskly, so as to be there by then
const LAST_STEPS_M: float = 18.0             # the caller this near when the wait is over is waited for...
const LAST_STEPS_WAIT: float = 1.25          # ...this share of `wait_s` at most
const SUMMON_PER_TICK: int = 1
const RESUME_WAIT_S: float = 10.0            # a load in the middle: this long for the village to be there

# the flags that the words wait for (small talk and greetings), set and taken back here
const FLAG_EVE: StringName = &"regola_eve"
const FLAG_EVE_SAID: StringName = &"regola_eve_said"
const FLAG_NONE: StringName = &"regola_none"
const FLAG_GUEST: StringName = &"regola_guest"
const FLAG_STRANGER: StringName = &"regola_stranger"
const FLAG_WHY: StringName = &"regola_why"
const FLAG_WHY_INN: StringName = &"regola_why_inn"
const FLAG_GONE: StringName = &"regola_gone"

static var _current: Regola = null
static var _tuning: RegolaTuning

var phase: Phase = Phase.OFF
var attendees: Array[StringName] = []            # who is called to the square, the caller among them
var caller: StringName = &""
var statements: Array[RegolaStatement] = []
var speakers: Array[StringName] = []             # ...and who says each
var at: int = 0                                  # the step: 0 the opening, then the statements, the hands, after, the verdict
var speaking: StringName = &""
var raised: Array[StringName] = []               # whose hands are up
var centre: Vector3 = Vector3.ZERO               # the middle of those who listen
var last_usec: int = 0
var max_usec: int = 0

var _ceded: StringName = &""
var _answered: bool = false
var _near: bool = false
var _spots: Dictionary[StringName, Vector3] = {}
var _to_call: Array[StringName] = []
var _arms: Array[RaisedArm] = []
var _left_s: float = 0.0
var _gathered_s: float = 0.0
var _murmured: bool = false
var _prompted: bool = false
var _resume_s: float = 0.0
var _arrived: bool = false                       # summoned as already there (a load)
var _run: RunState = null
var _looks: VillageLooks = VillageLooks.load_default()


static func current() -> Regola:
	return _current if is_instance_valid(_current) else null


## Held: Godot reads a resource nobody holds from the disk each time it is loaded.
static func tuning() -> RegolaTuning:
	if _tuning == null:
		_tuning = load(RegolaTuning.PATH) as RegolaTuning
	return _tuning


static func def() -> RegolaDef:
	return Content.get_def(RegolaDef.ID) as RegolaDef if Content.has_def(RegolaDef.ID) else null


## True from the bell until the last one has been let go.
static func is_on() -> bool:
	var r: Regola = current()
	return r != null and r.phase != Phase.OFF


## Whether this person is at the assembly: nothing is got out of them in passing.
static func busy_with(npc_id: StringName) -> bool:
	var r: Regola = current()
	return r != null and r.phase != Phase.OFF and r.attendees.has(npc_id)


## Whether a place is on the square while it meets: nobody greets there.
static func on_square(at_point: Vector3) -> bool:
	var r: Regola = current()
	return r != null and r.phase != Phase.OFF and at_point.distance_to(r.centre) <= tuning().hear_m


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	for pair: Array in _wiring():
		var sig: Signal = pair[0]
		var call: Callable = pair[1]
		if sig.is_connected(call):
			sig.disconnect(call)
	if _current == self:
		_current = null


func _ready() -> void:
	process_physics_priority = 10                # after the player: the press is read in the tick it is made
	for pair: Array in _wiring():
		var sig: Signal = pair[0]
		var call: Callable = pair[1]
		sig.connect(call)
	var talks: TalkService = TalkService.current()
	if talks != null:
		talks.ended.connect(_on_talk_ended)


func _wiring() -> Array[Array]:
	return [[Bus.bell_rang, _on_bell], [Bus.line_said, _on_line], [Bus.player_wounded, _on_wounded],
			[Bus.actor_damaged, _on_damaged], [Bus.actor_died, _on_died], [Bus.evidence_found, _on_evidence]]


func _on_bell(bell: Enums.Bell) -> void:
	if bell == Enums.Bell.SEXT and RegolaRules.is_day(ValleyCalendar.run_day_of(Game.state), tuning()):
		start()


## The bell of the day. Once a run.
func start() -> void:
	var words: RegolaDef = def()
	if words == null or phase != Phase.OFF or not Game.state.run.regola.is_empty():
		return
	Game.set_flag(FLAG_EVE, false)
	var watch: WitnessService = WitnessService.current()
	var muster: bool = watch != null and watch.watch != null and watch.watch.muster.active
	var why: StringName = RegolaRules.reason(Game.state.run.seen_deeds, muster, _fight(_hub()), false, Soul.shadow(), tuning())
	if why != &"":
		_not_held(why)
		return
	var director: VillageDirector = VillageDirector.current()
	if director == null or director.place_def(tuning().hub_place) == null:
		_by_rules_alone()
		return
	_gather_attendees(director)
	_cast(director)
	if caller == &"":
		_by_rules_alone()
		return
	at = 0
	_answered = false
	_near = false
	_ceded = &""
	_arrived = false
	_call_them(director)
	_keep()


## --- who and what ------------------------------------------------------------------------------------------------

func _gather_attendees(director: VillageDirector) -> void:
	attendees.clear()
	for id: StringName in director.people():
		if _may_come(director, id):
			attendees.append(id)


func _may_come(director: VillageDirector, id: StringName) -> bool:
	if Rumours.is_dead(id) or director.is_called_away(id) or not director.in_village(id) or director.is_asleep(id):
		return false
	if director.carries(id):                       # a mother with her infant in her arms stays at her door
		return false
	var slot: PlaceSlot = director.slot_of(id)
	if slot == null or slot.activity == ScheduleRules.ACTIVITY_STAY_HOME:
		return false
	if director.on_watch(id) and String(slot.to_place).contains("gate"):
		return false
	if Game.state.npcs.has(id) and Game.state.npcs[id].obsessed_stage >= HIDING_STAGE:
		return false
	var body: CombatActor = director.body_of(id)
	if body == null:
		return true
	if body.bleed_left_s > 0.0 or body.is_in_group(GroupNames.HOSTILE):
		return false
	var brain: VillagerBrain = body.brain as VillagerBrain
	if brain == null:
		return true
	var mood: VillageMood = brain.mood as VillageMood
	return not brain.provoked and brain.errand == null and (mood == null or (not mood.is_fighting() and not mood.busy()))


static func _grown(id: StringName) -> bool:
	return Content.has_def(id) and Content.actor(id).age_group != Enums.AgeGroup.CHILD


func _classes(id: StringName) -> Array[StringName]:
	var row: Dictionary = _looks.people.get(String(id), {})
	return SmallTalkRules.classes_of(Content.actor(id), StringName(str(row.get("stage", ""))),
			StringName(str(row.get("sex", _looks.child_sex.get(String(id), "")))))


## Picks the statements, who says each and who calls it, from those who are coming.
func _cast(director: VillageDirector) -> void:
	var grown: Array[StringName] = []
	for id: StringName in attendees:
		if _grown(id):
			grown.append(id)
	var present: Dictionary[StringName, bool] = {}
	for id: StringName in grown:
		present[id] = true
	var cast: Dictionary[StringName, StringName] = {}
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	for cls: StringName in RegolaRules.CLASSES:
		var open: Array[StringName] = []
		for id: StringName in grown:
			if String(id).begins_with("amb_") and not director.is_watch(id) and not cast.values().has(id) and _classes(id).has(cls):
				open.append(id)
		if not open.is_empty():
			cast[cls] = RegolaRules.cast(open, dice.randf())
			present[cls] = true
	statements = RegolaRules.pick(def().statements, TalkFacts.gather(&""), present, tuning())
	speakers.clear()
	for s: RegolaStatement in statements:
		speakers.append(cast[s.who] if RegolaRules.is_class_who(s.who) else s.who)
	caller = &""
	for who: StringName in def().callers:
		if who == OLD_CALLER:
			for id: StringName in grown:
				if _classes(id).has(SmallTalkRules.OLD):
					caller = id
					break
		elif grown.has(who):
			caller = who
		if caller != &"":
			break


## --- the square ---------------------------------------------------------------------------------------------------

func _hub() -> Vector3:
	var director: VillageDirector = VillageDirector.current()
	var place: PlaceDef = director.place_def(tuning().hub_place) if director != null else null
	return place.position if place != null else Vector3.ZERO


## Sets where each stands, and gives each their leg there.
func _call_them(director: VillageDirector) -> void:
	var t: RegolaTuning = tuning()
	var world: World3D = director.get_world_3d()
	var stand: Vector3 = _on_floor(world, _hub() + t.caller_offset, _hub().y)
	var listeners: Array[StringName] = []
	for id: StringName in speakers:            # in front, where they are heard
		if id != caller and not listeners.has(id):
			listeners.append(id)
	for id: StringName in attendees:
		if id != caller and not listeners.has(id):
			listeners.append(id)
	var free: PackedVector3Array = PackedVector3Array()
	var rows: int = t.rows
	var first_m: float = RegolaRules.first_row(listeners.size(), t)
	while free.size() < listeners.size() and rows <= t.rows * 2:
		free.clear()
		for spot: Vector3 in RegolaRules.ring_spots(stand, t.toward_crowd, first_m, rows, t):
			var floor_spot: Vector3 = _on_floor(world, spot, stand.y)
			if floor_spot != Vector3.INF and _free(world, floor_spot) and not _on_player(floor_spot):
				free.append(floor_spot)
		rows += 1
	_spots.clear()
	_spots[caller] = stand
	centre = Vector3.ZERO
	var count: int = mini(free.size(), listeners.size())
	for i: int in range(count):
		_spots[listeners[i]] = free[i]
		centre += free[i]
	centre = centre / float(count) if count > 0 else stand
	for i: int in range(listeners.size() - 1, count - 1, -1):       # no room: they go on with their day
		attendees.erase(listeners[i])
	_to_call = attendees.duplicate()
	_to_call.erase(caller)
	_to_call.push_front(caller)            # the farthest of them: not the last to set out
	phase = Phase.GATHER
	_gathered_s = 0.0
	speaking = &""


## The floor at `spot`, not far above or below `level`, else INF.
func _on_floor(world: World3D, spot: Vector3, level: float) -> Vector3:
	var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(spot.x, level + FLOOR_UP_M, spot.z),
			Vector3(spot.x, level - FLOOR_UP_M, spot.z), Layers.WORLD)
	var hit: Dictionary = world.direct_space_state.intersect_ray(down)
	if hit.is_empty():
		return Vector3.INF
	var point: Vector3 = hit["position"]
	return point


func _on_player(spot: Vector3) -> bool:
	var player: Player = _player()
	return player != null and Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length() < PLAYER_ROOM_M


## Nothing solid where a body would stand (wall, stall, well), and somewhere one can walk to.
func _free(world: World3D, spot: Vector3) -> bool:
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = SPOT_R
	shape.height = 1.4
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = shape
	query.collision_mask = Layers.WORLD | Layers.DOOR
	query.transform = Transform3D(Basis.IDENTITY, spot + Vector3.UP * 1.05)
	if not world.direct_space_state.intersect_shape(query, 1).is_empty():
		return false
	if NavigationServer3D.map_get_regions(world.navigation_map).is_empty():
		return true                              # a world without a mesh (tests on flat ground)
	var mesh: Vector3 = NavigationServer3D.map_get_closest_point(world.navigation_map, spot)
	return Vector2(mesh.x - spot.x, mesh.z - spot.z).length() <= ON_MESH_M


## A few a tick: each way is searched on the navigation mesh, and all at once would be felt.
func _summon(director: VillageDirector) -> void:
	var called: int = 0
	for id: StringName in _to_call.duplicate():
		if called >= SUMMON_PER_TICK:
			return
		var spot: Vector3 = _spots.get(id, Vector3.ZERO)
		if director.summon(id, spot, _yaw(spot, centre if id == caller else _spots[caller]), _arrived, tuning().wait_s * HURRY_SHARE):
			_to_call.erase(id)
			called += 1


static func _yaw(from: Vector3, to: Vector3) -> float:
	return atan2(from.x - to.x, from.z - to.z)


## Everybody turns to who speaks; who speaks, to the others.
func _face(who: StringName) -> void:
	var director: VillageDirector = VillageDirector.current()
	if director == null or not _spots.has(who):
		return
	var there: Vector3 = _spots[who]
	for id: StringName in attendees:
		if _spots.has(id):
			var to: Vector3 = there if id != who else (centre if who == caller else (centre + _spots[caller]) * 0.5)
			director.face_summoned(id, _yaw(_spots[id], to))


## --- how it runs --------------------------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	var from_usec: int = Time.get_ticks_usec()
	_tick(delta)
	if phase != Phase.OFF:
		last_usec = Time.get_ticks_usec() - from_usec
		max_usec = maxi(max_usec, last_usec)


func _tick(delta: float) -> void:
	if _run != Game.state.run:                   # another valley or a load
		_run = Game.state.run
		_clear()
		_resume_s = 0.0
	_keep_flags()
	if Clock.is_held():
		return
	if phase == Phase.OFF:
		if Game.state.run.regola.get("state", "") == "on":
			_take_up(delta)
		return
	var director: VillageDirector = VillageDirector.current()
	if director == null:
		_clear()
		return
	if phase == Phase.LEAVE:
		_leave(director, delta)
		return
	if _broken(director):
		break_off()
		return
	match phase:
		Phase.GATHER:
			_summon(director)
			_gathered_s += delta
			var come: int = 0
			for id: StringName in attendees:
				if id != caller and director.has_come(id):
					come += 1
			if _waited(director) or (director.has_come(caller) and come >= mini(tuning().needed, attendees.size() - 1)):
				_to_call.clear()
				_stand_in(director)
				_step()
		Phase.SPEAK:
			_left_s -= delta
			if _left_s <= 0.0:
				_after_line()
		Phase.WINDOW:
			_left_s -= delta
			_offer()
			if phase == Phase.WINDOW and _left_s <= 0.0:
				_prompt(false)
				_pause()


## The wait is over: with `wait_s`, unless the caller is all but there (then a quarter longer at most).
func _waited(director: VillageDirector) -> bool:
	if _gathered_s < tuning().wait_s:
		return false
	return _gathered_s >= tuning().wait_s * LAST_STEPS_WAIT or director.position_of(caller).distance_to(_spots[caller]) > LAST_STEPS_M


## The caller has not come: the first of the callers who does stand there opens it, from where they stand.
func _stand_in(director: VillageDirector) -> void:
	if director.has_come(caller):
		return
	for who: StringName in def().callers:
		for id: StringName in attendees:
			if director.has_come(id) and (id == who or (who == OLD_CALLER and _grown(id) and _classes(id).has(SmallTalkRules.OLD))):
				caller = id
				return


## The step `at`: somebody says something, and it stands for as long as it takes to read.
func _step() -> void:
	var words: RegolaDef = def()
	_murmured = false
	var n: int = statements.size()
	var facts: TalkFacts = TalkFacts.gather(&"")
	if at == 0:
		_say(caller, _line(words.open, facts))
	elif at <= n:
		var i: int = at - 1
		if not attendees.has(speakers[i]) or Rumours.is_dead(speakers[i]):
			_advance()
			return
		_say(speakers[i], statements[i].text_key)
	elif at == n + 1:
		_say(caller, words.hands_key)
		_vote()
		_left_s += tuning().hands_s
	elif at == n + 2:
		if _ceded == &"" or not attendees.has(_ceded):
			_advance()
			return
		_say(_ceded, words.cede_after_key)
	elif at == n + 3:
		_say(caller, _line(words.consent if RegolaRules.consents(Soul.status()) else words.refusal, facts))
	else:
		_verdict()
		_finish(true)


func _line(lines: Array[RegolaLine], facts: TalkFacts) -> StringName:
	var line: RegolaLine = RegolaRules.line_for(lines, caller, facts)
	return line.text_key if line != null else &""


func _say(who: StringName, key: StringName) -> void:
	phase = Phase.SPEAK
	speaking = who
	_keep()
	_face(who)
	_left_s = seconds_for(who, key)
	_emit(who, key)


## How long a line stands: long enough to be read, and to be said aloud.
static func seconds_for(who: StringName, key: StringName) -> float:
	return maxf(RegolaRules.line_seconds(String(TranslationServer.translate(key)), tuning()), TalkVoice.seconds_of(who, key))


## Heard only from near enough.
func _emit(who: StringName, key: StringName) -> void:
	var player: Player = _player()
	if key != &"" and player != null and _spots.has(who) and player.global_position.distance_to(_spots[who]) <= tuning().hear_m:
		_near = true
		Bus.line_said.emit(who, key)


## After a line: a while to answer it, or a murmur, or a breath; then the next.
func _after_line() -> void:
	var n: int = statements.size()
	if at >= 1 and at <= n and not _answered and not _murmured and _may_answer(at - 1):
		phase = Phase.WINDOW
		_left_s = tuning().answer_s
		return
	_pause()


func _pause() -> void:
	if not _murmured and at >= 1 and at <= statements.size():
		_murmured = true
		var key: StringName = _murmur()
		if key != &"":
			return
	phase = Phase.SPEAK
	if _left_s <= -tuning().gap_s:
		_advance()


func _advance() -> void:
	at += 1
	_left_s = 0.0
	_step()


func _murmur() -> StringName:
	var keys: Array[StringName] = def().murmur_keys
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	if keys.is_empty() or dice.randf() >= tuning().murmur_chance:
		return &""
	var open: Array[StringName] = []
	for id: StringName in attendees:
		if id != caller and id != speaking and _grown(id):
			open.append(id)
	if open.is_empty():
		return &""
	var key: StringName = keys[dice.randi_range(0, keys.size() - 1)]
	phase = Phase.SPEAK
	var who: StringName = open[dice.randi_range(0, open.size() - 1)]
	_left_s = seconds_for(who, key)
	_emit(who, key)
	return key


## --- the one answer -----------------------------------------------------------------------------------------------

## A statement with an exchange of its own, or any of a grown person's (only the common rows then).
func _may_answer(i: int) -> bool:
	var player: Player = _player()
	var who: StringName = speakers[i]
	return player != null and _grown(who) and _spots.has(who) and player.global_position.distance_to(_spots[who]) <= tuning().answer_m


func _offer() -> void:
	var player: Player = _player()
	var director: VillageDirector = VillageDirector.current()
	var body: CombatActor = director.body_of(speaking) if director != null else null
	var talks: TalkService = TalkService.current()
	var looking: bool = false
	if player != null and body != null and talks != null and talks.talk == null and player.state_id == PlayerFsm.Id.FREE \
			and player.global_position.distance_to(body.global_position) <= tuning().answer_m:
		var to: Vector3 = body.global_position + Vector3.UP * EYE_M - player.camera.global_position
		looking = (-player.camera.global_basis.z).angle_to(to) <= deg_to_rad(tuning().look_deg) and not _other_focus(player)
	_prompt(looking)
	if looking and player.last_command.is_pressed(InputActions.INTERACT):
		answer()


## Something else in front of the player takes the key.
func _other_focus(player: Player) -> bool:
	for child: Node in player.get_children():
		var interactor: PlayerInteractor = child as PlayerInteractor
		if interactor != null:
			var spot: Interactable = interactor.focused()
			return spot != null and spot.is_available(player)
	return false


func _prompt(on: bool) -> void:
	if on == _prompted:
		return
	_prompted = on
	Bus.focus_changed.emit(def().prompt_key if on else &"")


## Opens the exchange with who has just spoken, in the window after their line. False when it cannot be opened.
func answer() -> bool:
	var director: VillageDirector = VillageDirector.current()
	var talks: TalkService = TalkService.current()
	if phase != Phase.WINDOW or director == null or talks == null or director.body_of(speaking) == null:
		return false
	var facts: TalkFacts = TalkFacts.gather(speaking)
	var body: CombatActor = director.body_of(speaking)
	var sin_id: int = DialogueRules.speaking_sin(facts)
	var lust: bool = CedeRules.lust_target_allowed(body.actor_def)
	if sin_id == Enums.Sin.LUST and not lust:
		sin_id = -1
	var talk_def: DialogueDef = RegolaRules.talk_for(def(), statements[at - 1], speaking, sin_id,
			RegolaRules.cede_sin(facts.sins, lust), lust)
	_prompt(false)
	phase = Phase.ANSWER
	if talks.open_def(talk_def, body) == null:
		phase = Phase.WINDOW
		return false
	_answered = true
	_keep()
	return true


func _on_talk_ended(npc_id: StringName, _reason: StringName) -> void:
	if phase != Phase.ANSWER or npc_id != speaking:
		return
	var said: Array[Dictionary] = Game.state.run.said
	var last: Dictionary = {} if said.is_empty() else said[said.size() - 1]
	if str(last.get("npc", "")) == String(npc_id) and str(last.get("key", "")) == String(def().cede_key):
		_ceded = npc_id
	phase = Phase.SPEAK
	_murmured = true
	_left_s = 0.0
	_keep()


## --- the hands ----------------------------------------------------------------------------------------------------

## Who spoke, by what they said (who was ceded to is for it now); the rest as the Status has it. Never the watch.
func _vote() -> void:
	var director: VillageDirector = VillageDirector.current()
	raised.clear()
	var against: Array[StringName] = []
	for i: int in range(speakers.size()):
		var side: StringName = RegolaRules.FOR if speakers[i] == _ceded else statements[i].side
		if not attendees.has(speakers[i]) or director.is_watch(speakers[i]):
			continue
		if side == RegolaRules.FOR:
			raised.append(speakers[i])
		else:
			against.append(speakers[i])
	var others: Array[StringName] = []
	for id: StringName in attendees:
		if _grown(id) and not director.is_watch(id) and not raised.has(id) and not against.has(id):
			others.append(id)
	var voters: int = raised.size() + against.size() + others.size()
	var more: int = clampi(RegolaRules.hands(voters, Soul.status(), tuning()) - raised.size(), 0, others.size())
	var dice: RandomNumberGenerator = Rng.stream(STREAM)
	for i: int in range(more):
		var k: int = dice.randi_range(0, others.size() - 1)
		raised.append(others[k])
		others.remove_at(k)
	for id: StringName in raised:
		var body: CombatActor = director.body_of(id)
		var arm: RaisedArm = RaisedArm.raise(body, tuning().arm_rise_s * dice.randf_range(0.7, 1.8)) if body != null else null
		if arm != null:
			_arms.append(arm)


func _lower_arms() -> void:
	for arm: RaisedArm in _arms.filter(func(a: Variant) -> bool: return is_instance_valid(a)):
		arm.lower()
	_arms.clear()
	raised.clear()


## --- the end ------------------------------------------------------------------------------------------------------

func _verdict() -> void:
	var guest: bool = RegolaRules.consents(Soul.status())
	Game.set_flag(FLAG_GUEST if guest else FLAG_STRANGER)
	if not guest:
		Game.set_flag(FLAG_WHY)
		Game.set_flag(FLAG_WHY_INN)
	if not _near:
		Game.set_flag(FLAG_GONE)


func _finish(held: bool) -> void:
	_prompt(false)
	_lower_arms()
	Game.state.run.regola = {"state": "done", "held": held}
	phase = Phase.LEAVE
	speaking = &""
	_left_s = 0.0
	_to_call.clear()


func _leave(director: VillageDirector, delta: float) -> void:
	_left_s -= delta
	while _left_s <= 0.0 and not attendees.is_empty():
		var next: StringName = attendees.pop_back()
		director.dismiss(next)
		_left_s += tuning().release_gap_s
	if attendees.is_empty():
		_clear()


## A fight, a blow, a murder or a corpse: everybody does what they do today, and it is not held again.
func break_off() -> void:
	if phase == Phase.OFF or phase == Phase.LEAVE:
		return
	var talks: TalkService = TalkService.current()
	var answering: bool = phase == Phase.ANSWER
	_finish(false)
	_none_today()
	if answering and talks != null:
		talks.close(&"harm")
	var director: VillageDirector = VillageDirector.current()
	while director != null and not attendees.is_empty():
		var next: StringName = attendees.pop_back()
		director.dismiss(next)
	_clear()


func _not_held(_why: StringName) -> void:
	Game.state.run.regola = {"state": "done", "held": false}
	_none_today()


func _none_today() -> void:
	Game.state.run.regola["none_day"] = ValleyCalendar.run_day_of(Game.state)
	Game.set_flag(FLAG_NONE)


## Nobody sees it: the same pick, no answer, and the hands by the Status.
func _by_rules_alone() -> void:
	_clear()
	Game.state.run.regola = {"state": "done", "held": true}
	_near = false
	_verdict()


func _clear() -> void:
	_prompt(false)
	_lower_arms()
	phase = Phase.OFF
	attendees.clear()
	_to_call.clear()
	_spots.clear()
	statements.clear()
	speakers.clear()
	caller = &""
	speaking = &""
	_arrived = false


func _broken(director: VillageDirector) -> bool:
	var watch: WitnessService = WitnessService.current()
	if watch != null and watch.watch != null and watch.watch.muster.active:
		return true
	if _fight(_hub()):
		return true
	for id: StringName in attendees:
		var body: CombatActor = director.body_of(id)
		var brain: VillagerBrain = body.brain as VillagerBrain if body != null else null
		if brain != null and (brain.provoked or (brain.mood != null and (brain.mood as VillageMood).is_fighting())):
			return true
	return false


func _fight(square: Vector3) -> bool:
	for n: Node in get_tree().get_nodes_in_group(GroupNames.HOSTILE):
		var foe: CombatActor = n as CombatActor
		if foe != null and foe.is_alive() and not foe.dormant and foe.global_position.distance_to(square) <= tuning().fight_m:
			return true
	return false


func _on_wounded(_points: int, _tier: Enums.WoundTier) -> void:
	break_off()


func _on_damaged(actor_id: StringName, _hit: HitInfo) -> void:
	if attendees.has(actor_id):
		break_off()


func _on_died(actor_id: StringName, _killer_id: StringName, _witnesses: Array[StringName]) -> void:
	var id: String = String(actor_id)
	if id.begins_with("amb_") or id.begins_with("npc_"):
		break_off()


func _on_evidence(evidence: Evidence, _finder_id: StringName) -> void:
	if evidence.kind == Enums.EvidenceKind.BODY and evidence.position.distance_to(_hub()) <= tuning().corpse_m:
		break_off()


## --- save and load ------------------------------------------------------------------------------------------------

func _keep() -> void:
	var ids: Array[String] = []
	for s: RegolaStatement in statements:
		ids.append(String(s.id))
	var who: Array[String] = []
	for id: StringName in speakers:
		who.append(String(id))
	Game.state.run.regola = {"state": "on", "ids": ids, "who": who, "caller": String(caller), "at": at,
			"answered": _answered, "near": _near, "ceded": String(_ceded)}


## A load in the middle: everybody stands there again, and it goes on with the statement it was at. Where that cannot be
## (the hour is gone, no village, no caller) it is held by the rules alone.
func _take_up(delta: float) -> void:
	var words: RegolaDef = def()
	var director: VillageDirector = VillageDirector.current()
	_resume_s += delta
	var late: bool = not RegolaRules.is_day(ValleyCalendar.run_day_of(Game.state), tuning()) \
			or Clock.now_hours() >= tuning().afternoon_end_hour or _resume_s >= RESUME_WAIT_S
	if words == null:
		return
	if late:
		_by_rules_alone()
		return
	if director == null or director.place_def(tuning().hub_place) == null or _player() == null or director.people().is_empty() \
			or director.slot_of(director.people()[0]) == null:
		return
	var saved: Dictionary = Game.state.run.regola.duplicate(true)
	_gather_attendees(director)
	caller = StringName(str(saved.get("caller", "")))
	if not attendees.has(caller):
		_by_rules_alone()
		return
	var ids: Array = saved.get("ids", [])
	var who: Array = saved.get("who", [])
	statements.clear()
	speakers.clear()
	for i: int in range(mini(ids.size(), who.size())):
		for s: RegolaStatement in words.statements:
			if String(s.id) == str(ids[i]):
				statements.append(s)
				speakers.append(StringName(str(who[i])))
	at = int(float(str(saved.get("at", 0))))
	_answered = saved.get("answered", false) == true
	_near = saved.get("near", false) == true
	_ceded = StringName(str(saved.get("ceded", "")))
	_arrived = true
	_call_them(director)


## --- the words that wait for a flag -------------------------------------------------------------------------------

func _keep_flags() -> void:
	var flags: Dictionary[StringName, int] = Game.state.run.flags
	var today: int = ValleyCalendar.run_day_of(Game.state)
	var hour: float = Clock.now_hours()
	if flags.has(FLAG_NONE) and (int(float(str(Game.state.run.regola.get("none_day", -1)))) != today
			or hour >= tuning().afternoon_end_hour):
		Game.set_flag(FLAG_NONE, false)
	var folk: bool = _eve_due() and (Rumours.is_dead(INNKEEPER) or not Game.flag(MET_INNKEEPER))
	if folk != flags.has(FLAG_EVE):
		Game.set_flag(FLAG_EVE, folk)


func _eve_due() -> bool:
	return Game.state.run.regola.is_empty() and not Game.flag(FLAG_EVE_SAID) and RegolaRules.eve_due(
			ValleyCalendar.run_day_of(Game.state), Clock.now_hours(), Clock.tuning.bell_hours[Enums.Bell.SEXT],
			Clock.tuning.day_start_hour, tuning())


## What the innkeeper says before anything else when a talk with them is opened, or &"".
func preface_for(npc_id: StringName) -> StringName:
	var words: RegolaDef = def()
	if words == null or npc_id != INNKEEPER:
		return &""
	if _eve_due():
		return words.eve_key
	return words.why_innkeeper_key if Game.flag(FLAG_WHY_INN) else &""


## The preface has been said: once.
func prefaced(key: StringName) -> void:
	if key == def().eve_key:
		Game.set_flag(FLAG_EVE_SAID)
		Game.set_flag(FLAG_EVE, false)
	else:
		Game.set_flag(FLAG_WHY, false)
		Game.set_flag(FLAG_WHY_INN, false)


func _on_line(_npc_id: StringName, key: StringName) -> void:
	var words: RegolaDef = def()
	if words == null:
		return
	if key == words.eve_folk_key:
		Game.set_flag(FLAG_EVE_SAID)
		Game.set_flag(FLAG_EVE, false)
	elif key == words.why_folk_key:
		Game.set_flag(FLAG_WHY, false)
		Game.set_flag(FLAG_WHY_INN, false)
	elif key == words.gone_key:
		Game.set_flag(FLAG_GONE, false)


func _player() -> Player:
	return get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
