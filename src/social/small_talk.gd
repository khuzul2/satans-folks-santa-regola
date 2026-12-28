class_name SmallTalk
extends Node
## A word from who has no talk of their own, and greetings in passing (studio/talk/plan.md "Small talk"). No talk opens: the line
## goes out on Bus.line_said, the clock and the player stay as they are, and who is spoken to stands for a moment (VillagerBrain).
## A child of GameMain. Nothing of it is saved.

const ROLL_STREAM: StringName = &"small_talk"
const PRAY: StringName = &"pray"
const BODIES: StringName = &"combat_actor"
const SAME_FLOOR_M: float = 2.0

static var _current: SmallTalk = null

var tuning: SmallTalkTuning = load(SmallTalkTuning.PATH) as SmallTalkTuning

var _speech: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning     # how long a line stands
var _looks: VillageLooks = VillageLooks.load_default()
var _recent: Array[StringName] = []                      # keys said lately in the valley, oldest first
var _last: Dictionary[StringName, StringName] = {}       # person -> their last line
var _spoken_s: Dictionary[StringName, float] = {}        # person -> when they were last spoken to
var _greeted_h: Dictionary[StringName, float] = {}       # person -> absolute game hours of their last greeting
var _now_s: float = 0.0
var _said_until_s: float = 0.0                           # something is being said until then
var _village_until_s: float = 0.0                        # no greeting of anybody before then
var _look_s: float = 0.0
var _run: RunState = null


static func current() -> SmallTalk:
	return _current if is_instance_valid(_current) else null


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)
	if _current == self:
		_current = null


func _ready() -> void:
	Bus.line_said.connect(_on_line)


func classes_of(actor: CombatActor) -> Array[StringName]:
	var id: String = String(actor.actor_id).get_slice("#", 0)
	var row: Dictionary = _looks.people.get(id, {})
	return SmallTalkRules.classes_of(actor.actor_def, StringName(str(row.get("stage", ""))),
			StringName(str(row.get("sex", _looks.child_sex.get(id, "")))))


## Whether this person has anything to say when spoken to.
func has_words(actor: CombatActor) -> bool:
	return SmallTalkRules.has_lines(_lines(), classes_of(actor), false)


## Whether the prompt on this person's body would get a word out of them now.
func can_speak(actor: CombatActor) -> bool:
	var talks: TalkService = TalkService.current()
	if talks == null or talks.talk != null or Regola.busy_with(actor.actor_id) or Regola.on_square(actor.global_position) or TalkService.dialogue_for(actor.actor_id) != &"" or not talks.speaker_ready(actor):
		return false
	var player: Player = _player()
	if player == null or player.wounds.dead or player.wounds.in_combat() or Soul.is_in_ire():
		return false
	var voice: SatanVoice = SatanVoice.current()
	if voice != null and voice.is_speaking(actor.actor_id):
		return false
	if _spoken_s.has(actor.actor_id) and _now_s - _spoken_s[actor.actor_id] < tuning.again_s:
		return false
	return has_words(actor)


## The press. False = they say nothing.
func speak(actor: CombatActor) -> bool:
	if not can_speak(actor):
		return false
	var voice: SatanVoice = SatanVoice.current()
	var his_s: float = 0.0                                  # a mouth of his takes the small talk's place
	if voice != null and not _fight_near(_player()):
		his_s = voice.through(actor, classes_of(actor))
	var line: SmallTalkLine = null if his_s > 0.0 else _pick(actor, false)
	if line == null and his_s <= 0.0:
		return false
	var told: StringName = &"" if line == null or line.first else Rumours.tell_line(classes_of(actor))
	_spoken_s[actor.actor_id] = _now_s
	var brain: VillagerBrain = actor.brain as VillagerBrain
	var mood: VillageMood = brain.mood as VillageMood
	if mood != null and mood.reaction != VillageRules.Reaction.NONE:
		mood.end()
	var key: StringName = told if told != &"" else (line.text_key if line != null else &"")
	brain.heed_left_s = maxf(tuning.heed_s, his_s if key == &"" else TalkVoice.seconds_of(actor.actor_id, key))
	if told != &"":
		Bus.line_said.emit(actor.actor_id, told)
	elif line != null:
		_say(actor.actor_id, line)
	return true


func _physics_process(delta: float) -> void:
	if _run != Game.state.run:                   # another valley or a load: nobody has said anything yet
		_run = Game.state.run
		_recent.clear()
		_last.clear()
		_spoken_s.clear()
		_greeted_h.clear()
	_now_s += delta
	_look_s -= delta
	if _look_s > 0.0:
		return
	_look_s = tuning.greet_look_every_s
	_greet_somebody()


## At most one greeting: of somebody near who sees the player walk past.
func _greet_somebody() -> void:
	if _now_s < _village_until_s or _now_s < _said_until_s:
		return
	var talks: TalkService = TalkService.current()
	var player: Player = _player()
	if talks == null or talks.talk != null or player == null or player.wounds.dead or player.wounds.in_combat() or Soul.is_in_ire():
		return
	if Vector2(player.velocity.x, player.velocity.z).length() < tuning.greet_walk_mps or _in_church(player):
		return
	if _fight_near(player):
		return
	for n: Node in get_tree().get_nodes_in_group(BODIES):
		var a: CombatActor = n as CombatActor
		if not _may_greet(a, player, talks):
			continue
		var line: SmallTalkLine = _pick(a, true)
		if line == null:
			continue
		_greeted_h[a.actor_id] = Clock.absolute_hours()
		_village_until_s = _now_s + tuning.greet_village_s
		var by_name: StringName = &"" if line.first else Rumours.greet_line(classes_of(a))
		if by_name != &"":
			Bus.line_said.emit(a.actor_id, by_name)
		else:
			_say(a.actor_id, line)
		return


func _fight_near(player: Player) -> bool:
	for n: Node in get_tree().get_nodes_in_group(GroupNames.HOSTILE):
		var foe: CombatActor = n as CombatActor
		if foe != null and foe.is_alive() and not foe.dormant and foe.global_position.distance_to(player.global_position) <= tuning.fight_near_m:
			return true
	return false


func _may_greet(a: CombatActor, player: Player, talks: TalkService) -> bool:
	if not a.civil or not a.is_alive() or Regola.busy_with(a.actor_id) or Regola.on_square(a.global_position):
		return false
	var to: Vector3 = a.global_position - player.global_position
	if absf(to.y) > SAME_FLOOR_M or Vector2(to.x, to.z).length() > tuning.greet_m:
		return false
	if _greeted_h.has(a.actor_id) and Clock.absolute_hours() - _greeted_h[a.actor_id] < tuning.greet_again_hours:
		return false
	if TalkService.is_shut(a.actor_id) or Rumours.snubs(a.actor_id):      # who has had enough does not greet either
		return false
	if not talks.speaker_ready(a) or a.perception == null or not a.perception.sees_target:
		return false
	var mood: VillageMood = (a.brain as VillagerBrain).mood as VillageMood
	if mood != null and mood.reaction != VillageRules.Reaction.NONE:
		return false
	return not _at_mass(a.actor_id)


func _at_mass(id: StringName) -> bool:
	var director: VillageDirector = VillageDirector.current()
	if director == null:
		return false
	var hour: float = Clock.now_hours()
	var slot: PlaceSlot = director.slot_of(id)
	return slot != null and slot.activity == PRAY and hour >= tuning.mass_from_hour and hour < tuning.mass_to_hour


static func _in_church(player: Player) -> bool:
	if not IndoorZone.player_is_indoors():
		return false
	for n: Node in player.get_tree().get_nodes_in_group(GroupNames.CONSECRATED):
		var area: Area3D = n as Area3D
		if area != null and area.overlaps_body(player):
			return true
	return false


func _pick(actor: CombatActor, greet: bool) -> SmallTalkLine:
	var recent: Array[StringName] = _recent.duplicate()
	if _last.has(actor.actor_id):
		recent.append(_last[actor.actor_id])
	return SmallTalkRules.pick(_lines(), classes_of(actor), TalkFacts.gather(actor.actor_id), greet, recent,
			Rng.stream(ROLL_STREAM).randf(), tuning.conditional_weight)


func _say(id: StringName, line: SmallTalkLine) -> void:
	_last[id] = line.text_key
	_recent.append(line.text_key)
	while _recent.size() > tuning.recent_lines:
		_recent.remove_at(0)
	Bus.line_said.emit(id, line.text_key)


func _on_line(npc_id: StringName, text_key: StringName) -> void:
	_said_until_s = _now_s + maxf(_speech.line_s, TalkVoice.seconds_of(npc_id, text_key))


func _lines() -> Array[SmallTalkLine]:
	var none: Array[SmallTalkLine] = []
	return (Content.get_def(SmallTalkDef.ID) as SmallTalkDef).lines if Content.has_def(SmallTalkDef.ID) else none


func _player() -> Player:
	return get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
