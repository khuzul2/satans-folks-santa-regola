class_name TalkService
extends Node
## Opens and closes talks in the game (studio/talk/plan.md). A child of GameMain, never of the streamed world, so that it runs
## while the world stands still (the dream). Everything a talk takes (the clock's speed, the player's state, the speaker's day)
## is given back in one place, `_on_closed`, whatever ends it. StateDialogue hands it the player's commands.

signal opened(talk: Talk)
signal ended(npc_id: StringName, reason: StringName)

const CHECK: StringName = &"dialogue"        # Soul: a provoked temptation waits for the end of the talk
const LAST_REACTION: int = VillageRules.Reaction.STARE     # who only looks or listens can still be spoken to

static var _current: TalkService = null
static var _table: Dictionary[StringName, StringName] = {}   # npc id -> their talk of the waking world
static var _table_stamp: Vector2i = Vector2i(-1, -1)

var talk: Talk = null
var tuning: TalkTuning = load(TalkTuning.PATH) as TalkTuning

var _npc: StringName = &""
var _reach_m: float = 0.0
var _dream: bool = false
var _box: bool = false                        # a voice in the confessional: a Node3D speaks, the player sits
var _speaker: Node3D = null
var _brain: VillagerBrain = null
var _player: Player = null
var _health: float = 0.0
var _wounds: int = 0
var _open_frame: int = 0
var _hold_s: float = 0.0
var _cede_armed: bool = false                # the Cede key has been up since this line appeared
var _turn_s: float = 0.0
var _yaw_from: float = 0.0
var _pitch_from: float = 0.0
var _waited_s: float = 0.0                   # for the speaker of a saved talk
var _shut_wait_s: Dictionary[StringName, float] = {}   # npc id -> until their `shut` words can be had again


static func current() -> TalkService:
	return _current if is_instance_valid(_current) else null


## The conversation of this person in the waking world, or &"".
static func dialogue_for(npc_id: StringName) -> StringName:
	var stamp: Vector2i = Vector2i(Content.revision, Content.count())     # the count: definitions put in by hand (tests)
	if stamp != _table_stamp:
		_table_stamp = stamp
		_table.clear()
		for res: Resource in Content.all_of(DialogueDef):
			var def: DialogueDef = res as DialogueDef
			if not def.dream and def.box == &"" and not _table.has(def.npc_id):
				_table[def.npc_id] = def.id
	return _table.get(npc_id, &"")


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	# The game is being left: the talk is dropped, not closed, so that the last save still holds it.
	if talk != null:
		_disconnect()
		talk = null
		Clock.set_dialogue(false)
		Soul.withdraw_cede()
		Soul.set_check_blocked(CHECK, false)
	if _current == self:
		_current = null


func _ready() -> void:
	Bus.run_ended.connect(_on_run_ended)
	Bus.player_wounded.connect(_on_wounded)


## Whether this person has had enough of the player: they will not talk until the next bell.
static func is_shut(npc_id: StringName) -> bool:
	if not Game.state.npcs.has(npc_id):
		return false
	var until: float = Game.state.npcs[npc_id].shut_until
	return until >= 0.0 and Clock.absolute_hours() < until


## Whether the prompt on this person's body would open a talk now.
func can_open(npc_id: StringName) -> bool:
	return not is_shut(npc_id) and can_address(npc_id)


## Whether this person can be turned to now: they have a talk and are near and calm, shut or not.
func can_address(npc_id: StringName) -> bool:
	var id: StringName = dialogue_for(npc_id)
	if talk != null or id == &"" or Regola.busy_with(npc_id):
		return false
	var speaker: CombatActor = _body_of(npc_id)
	var p: Player = _find_player()
	return speaker != null and p != null and _player_ready(p) and speaker_ready(speaker) and _flat(p, speaker) <= tuning.reach_m


## The press on somebody who has had enough: a few words, no talk.
func say_shut(npc_id: StringName) -> void:
	var id: StringName = dialogue_for(npc_id)
	if id == &"" or not is_shut(npc_id) or _shut_wait_s.get(npc_id, 0.0) > 0.0:
		return
	var key: StringName = (Content.get_def(id) as DialogueDef).shut_key
	if key == &"":
		return
	_shut_wait_s[npc_id] = tuning.shut_again_s
	Bus.line_said.emit(npc_id, key)


## Whether this person is in a state to be spoken to: awake, up, calm, and not on the way through a door.
func speaker_ready(a: CombatActor) -> bool:
	if a.dormant or a.body != CombatActor.Body.LIVE or a.bleed_left_s > 0.0 or a.is_in_group(GroupNames.HOSTILE):
		return false
	var brain: VillagerBrain = a.brain as VillagerBrain
	if brain == null or brain.provoked or brain.coming_out or brain.state == Brain.S.FLEE or brain.state == Brain.S.COWER:
		return false
	var mood: VillageMood = brain.mood as VillageMood
	if mood != null and (mood.is_fighting() or mood.finding_left_s > 0.0 or mood.reaction > LAST_REACTION):
		return false
	var director: VillageDirector = VillageDirector.current()
	return director == null or director.body_of(a.actor_id) != a or director.may_talk(a.actor_id)


## Null = refused. A talk of the dream or of the box takes any Node3D for a speaker; its owner opens and closes it.
func open(dialogue_id: StringName, speaker: Node3D) -> Talk:
	return _open(dialogue_id, speaker, &"")


## A talk made at runtime (an exchange of the Regola): from as far as one answers there, whatever the speaker has had of
## the player before. Null = refused.
func open_def(def: DialogueDef, speaker: Node3D) -> Talk:
	return _begin(def, speaker, &"")


func close(reason: StringName = &"forced") -> void:
	if talk != null:
		talk.close(reason)


## 0 to 1: how much of the hold the Cede key has made.
func cede_fraction() -> float:
	if talk == null or talk.line == null or talk.line.cede_sin < 0:
		return 0.0
	return clampf(_hold_s / maxf(tuning.cede_hold_s, 0.01), 0.0, 1.0)


func _open(dialogue_id: StringName, speaker: Node3D, at_node: StringName) -> Talk:
	return _begin(Content.get_def(dialogue_id) as DialogueDef, speaker, at_node) if Content.has_def(dialogue_id) else null


func _begin(def: DialogueDef, speaker: Node3D, at_node: StringName) -> Talk:
	var p: Player = _find_player()
	if talk != null or p == null or speaker == null or not speaker.is_inside_tree():
		return null
	var bodiless: bool = def != null and (def.dream or def.box != &"")
	if def == null or not _player_ready(p) or (not bodiless and not def.assembly and is_shut(def.npc_id)):
		return null
	var actor: CombatActor = speaker as CombatActor
	if not bodiless and (actor == null or actor.actor_id != def.npc_id or not speaker_ready(actor) or _flat(p, speaker) > _reach(def)):
		return null
	var first: StringName = at_node if at_node != &"" else def.start_id
	if DialogueRules.resolve(def, first, TalkFacts.gather(def.npc_id)) == null:
		return null
	if p.combat.weapon != null and not p.combat.put_away():
		return null
	p.ire.withdraw()
	if not p.request_state(PlayerFsm.Id.DIALOGUE):
		return null
	_player = p
	_speaker = speaker
	_npc = def.npc_id
	_dream = def.dream
	_box = def.box != &""
	_wounds = Game.state.player.wound_points
	_open_frame = Engine.get_physics_frames()
	_turn_s = 0.0
	_yaw_from = p.rotation.y
	_pitch_from = p.head.rotation.x
	_waited_s = 0.0
	_reach_m = _reach(def)
	var opening: Talk = Talk.new(def, speaker.global_position)
	var regola: Regola = Regola.current()
	if at_node == &"" and not bodiless and not def.assembly and regola != null:
		opening.preface = regola.preface_for(def.npc_id)
		if opening.preface != &"":
			regola.prefaced(opening.preface)
	talk = opening
	opening.line_shown.connect(_on_line)
	opening.closed.connect(_on_closed)
	opening.served.connect(_on_served)
	opening.silence_begun.connect(_on_silence)
	if actor != null:
		_health = actor.health
		actor.damaged.connect(_on_speaker_hurt)
		actor.died.connect(_on_speaker_died)
		_hold_speaker(actor.brain as VillagerBrain)
	if not _dream:
		Clock.set_dialogue(true)
	Soul.set_check_blocked(CHECK, true)
	Bus.dialogue_started.emit(_npc)
	opened.emit(opening)
	opening.begin(at_node)
	return opening


func _reach(def: DialogueDef) -> float:
	return Regola.tuning().answer_m + 1.0 if def.assembly else tuning.reach_m


func _hold_speaker(brain: VillagerBrain) -> void:
	_brain = brain
	if brain == null:
		return
	var mood: VillageMood = brain.mood as VillageMood
	if mood != null and mood.reaction != VillageRules.Reaction.NONE:
		mood.end()
	brain.routine_paused = true
	brain.talking = true


## The speaker's day goes on, unless a fright or a fight has them now.
func _release_speaker() -> void:
	if _brain == null:
		return
	_brain.talking = false
	var mood: VillageMood = _brain.mood as VillageMood
	if not _brain.provoked and (mood == null or (mood.reaction == VillageRules.Reaction.NONE and not mood.is_fighting())):
		_brain.resume_routine()
	_brain = null


func _on_line(line: TalkLine) -> void:
	_hold_s = 0.0
	_cede_armed = false
	Soul.withdraw_cede()                     # another line, another temptation or none
	if line.cede_sin >= 0:
		Soul.offer_cede(line.cede_sin as Enums.Sin, talk.cede_context())


## No temptation is offered in a silence; the next line needs a fresh hold.
func _on_silence() -> void:
	_hold_s = 0.0
	_cede_armed = false
	Soul.withdraw_cede()


func _on_closed(reason: StringName) -> void:
	if talk == null:
		return
	var npc: StringName = _npc
	_disconnect()
	_release_speaker()
	talk = null
	_speaker = null
	_hold_s = 0.0
	Soul.withdraw_cede()
	if not _dream:
		Clock.set_dialogue(false)
	if is_instance_valid(_player):
		_player.attack_wanted = false
		_player.input.buffer.clear()         # the press that ended it does nothing else
		if _player.state_id == PlayerFsm.Id.DIALOGUE:
			_player.request_state(PlayerFsm.Id.CONFESS if _box else PlayerFsm.Id.FREE)
	Soul.set_check_blocked(CHECK, false)
	Log.info(&"social", &"talk_closed", {"npc": npc, "reason": reason})
	Bus.dialogue_ended.emit(npc)
	ended.emit(npc, reason)


func _disconnect() -> void:
	if talk != null:
		talk.line_shown.disconnect(_on_line)
		talk.closed.disconnect(_on_closed)
		talk.served.disconnect(_on_served)
		talk.silence_begun.disconnect(_on_silence)
	if not is_instance_valid(_speaker):
		return
	var actor: CombatActor = _speaker as CombatActor
	if actor != null:
		actor.damaged.disconnect(_on_speaker_hurt)
		actor.died.disconnect(_on_speaker_died)


## StateDialogue is being left by somebody else (the player went down, a scripted state).
func state_left(to_id: int) -> void:
	close(&"harm" if to_id == PlayerFsm.Id.DOWN else &"forced")


func _on_run_ended(_cause: Enums.RunEnd) -> void:
	close(&"forced")


func _on_speaker_hurt(_info: HitInfo, _result: HitResult) -> void:
	close(&"harm")


func _on_speaker_died(_actor: CombatActor, _info: HitInfo) -> void:
	close(&"harm")


func _on_wounded(points: int, _tier: Enums.WoundTier) -> void:
	if points > _wounds:
		close(&"harm")


## The herbalist is done: Unhurt (GD 8.3, true healing).
func _on_served(service: StringName) -> void:
	if service == Shop.HEAL and is_instance_valid(_player):
		_player.wounds.apply_true_healing(0)
		_wounds = 0                          # a new wound, however small, ends the talk


## Whether the talk that is on is heard through the lattice: the player sits.
func in_box() -> bool:
	return talk != null and _box


## True while the talk keeps the player where they are (a service).
func holds_player() -> bool:
	return talk != null and talk.healing_left_s > 0.0


## 0 to 1: how much of the service that holds the player is done.
func service_fraction() -> float:
	if not holds_player():
		return 0.0
	return clampf(1.0 - talk.healing_left_s / maxf(Shop.economy().heal_herbalist_s, 0.01), 0.0, 1.0)


## One physics frame of the player's command, from StateDialogue. The press that opened the talk is not an answer.
func drive(cmd: PlayerCommand, delta: float) -> void:
	if talk == null or talk.line == null or talk.line.paused or Engine.get_physics_frames() <= _open_frame:
		return
	if talk.line.cede_sin >= 0:
		if not cmd.is_held(InputActions.CEDE):
			_cede_armed = true
			_hold_s = 0.0
		elif _cede_armed:
			_hold_s += delta
			if _hold_s >= tuning.cede_hold_s - 0.0001:
				_hold_s = 0.0
				_cede_armed = false
				talk.cede()
				return
	if cmd.nav != 0:
		talk.select(cmd.nav)
	elif cmd.cycle != 0:
		talk.select(cmd.cycle)
	if cmd.slot > 0 and not cmd.from_pad:
		talk.choose(cmd.slot - 1)
	elif cmd.is_pressed(InputActions.INTERACT) or cmd.is_pressed(InputActions.ATTACK):
		talk.confirm()


func _physics_process(delta: float) -> void:
	for npc_id: StringName in _shut_wait_s:
		_shut_wait_s[npc_id] -= delta
	if talk == null:
		_take_up_saved(delta)
		return
	var why: StringName = _reason_to_end()
	if why != &"":
		close(why)
		return
	_ease_look(delta)
	talk.tick(delta)
	if talk == null:
		return
	if talk.line != null and talk.line.cede_sin >= 0 and not talk.line.paused:
		Soul.offer_cede(talk.line.cede_sin as Enums.Sin, talk.cede_context())


func _reason_to_end() -> StringName:
	# A speaker taken out of the world is seen here and not by a signal: while the game is being left no tick runs, so
	# that the talk is still in the last save.
	if not is_instance_valid(_player) or not is_instance_valid(_speaker) or not _speaker.is_inside_tree():
		return &"forced"
	if _player.wounds.dead or _player.wounds.in_combat() or _player.state_id != PlayerFsm.Id.DIALOGUE:
		return &"harm"                       # in_combat: somebody has set on the player
	var actor: CombatActor = _speaker as CombatActor
	if actor != null:
		if actor.is_dead() or actor.health < _health:
			return &"harm"
		if _brain != null:
			var mood: VillageMood = _brain.mood as VillageMood
			if _brain.provoked or actor.brain != _brain \
					or (mood != null and (mood.is_fighting() or mood.reaction != VillageRules.Reaction.NONE)):
				return &"harm"
		var director: VillageDirector = VillageDirector.current()
		if director != null and director.body_of(actor.actor_id) == actor and director.is_called_away(actor.actor_id):
			return &"forced"
	return &"left" if not _box and _flat(_player, _speaker) > _reach_m else &""


func _ease_look(delta: float) -> void:
	if _turn_s >= tuning.turn_s:
		return
	_turn_s += delta
	var face: Vector3 = _speaker.global_position if _box else _face_of(_speaker)     # the box's speaker is the head itself
	var to: Vector3 = face - _player.camera.global_position
	var k: float = smoothstep(0.0, 1.0, _turn_s / maxf(tuning.turn_s, 0.01))
	# A little under the face, so that it stands above the middle, where the plate and Satan's sentence don't reach: at the end
	# of TalkFraming's push-in.
	var fov: float = Settings.fov * StagingRules.fov_factor(1.0, _player.framing.tuning)
	var under: float = 0.0 if _box else atan((1.0 - 2.0 * tuning.face_at) * tan(deg_to_rad(fov) * 0.5))
	var pitch: float = atan2(to.y, Vector2(to.x, to.z).length()) - under
	_player.set_look(lerp_angle(_yaw_from, atan2(-to.x, -to.z), k), lerpf(_pitch_from, pitch, k))


## Where the person who is being talked to has their mouth, for TalkVoice and TalkFraming; Vector3.INF without one.
func speaker_face() -> Vector3:
	if not is_instance_valid(_speaker) or not _speaker.is_inside_tree():
		return Vector3.INF
	return _speaker.global_position if _box else _face_of(_speaker)


## The head bone of a speaker that has a `skeleton` (a CombatActor, a figure of the dream: one may sit), or a standing height.
func _face_of(speaker: Node3D) -> Vector3:
	var held: Variant = speaker.get(&"skeleton")
	if held is Skeleton3D:
		var skeleton: Skeleton3D = held
		var bone: int = skeleton.find_bone("Head")
		if bone >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
	return speaker.global_position + Vector3.UP * tuning.face_height_m


## After a load in the middle of a talk: the same line again, once the speaker stands near; after a while it is let go.
func _take_up_saved(delta: float) -> void:
	var saved: DialogueState = Game.state.dialogue
	var p: Player = _find_player()
	if saved.npc_id == &"" or p == null or not p.can_process():
		_waited_s = 0.0
		return
	var id: StringName = dialogue_for(saved.npc_id)
	var speaker: CombatActor = _body_of(saved.npc_id)
	if id != &"" and speaker != null and _open(id, speaker, saved.node_id) != null:
		return
	_waited_s += delta
	if id == &"" or _waited_s >= tuning.resume_wait_s:
		_waited_s = 0.0
		Game.state.dialogue = DialogueState.new()


func _player_ready(p: Player) -> bool:
	return not p.wounds.dead and not p.wounds.in_combat() and not Soul.is_in_ire() and not p.is_mantling() \
			and PlayerFsm.allowed(p.state_id, PlayerFsm.Id.DIALOGUE)


func _find_player() -> Player:
	return get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player


func _body_of(npc_id: StringName) -> CombatActor:
	var director: VillageDirector = VillageDirector.current()
	if director != null and director.body_of(npc_id) != null:
		return director.body_of(npc_id)
	for n: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == npc_id and not a.is_dead():
			return a
	return null


static func _flat(a: Node3D, b: Node3D) -> float:
	return Vector2(a.global_position.x - b.global_position.x, a.global_position.z - b.global_position.z).length()
