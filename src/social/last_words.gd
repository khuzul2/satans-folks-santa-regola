class_name LastWords
extends Node
## What the dying say (studio/talk/plan.md): when somebody with a talk dies with a body in the world, one line of their talk
## file's `last`, a moment later, if the player is near, conscious, and their head is still on and whole. Whoever killed them;
## once per person. A child of GameMain.

const PLAYER_ID: StringName = &"player"
const BODIES: StringName = &"combat_actor"
const SMASHING: Array[Enums.MoveKind] = [Enums.MoveKind.LIGHT, Enums.MoveKind.HEAVY, Enums.MoveKind.RIPOSTE]

var tuning: TalkTuning = load(TalkTuning.PATH) as TalkTuning

var _dying: Array[Dying] = []
var _heard: Dictionary[StringName, bool] = {}        # who has had their moment, in this run
var _run: RunState = null


class Dying:
	var npc_id: StringName
	var body: CombatActor
	var by_hand: bool
	var left_s: float


func _ready() -> void:
	Bus.actor_died.connect(_on_died)


func _exit_tree() -> void:
	if Bus.actor_died.is_connected(_on_died):
		Bus.actor_died.disconnect(_on_died)


func _on_died(npc_id: StringName, killer_id: StringName, _witnesses: int) -> void:
	_new_run()
	var id: StringName = TalkService.dialogue_for(npc_id)
	if id == &"" or _heard.has(npc_id) or (Content.get_def(id) as DialogueDef).last.is_empty():
		return
	_heard[npc_id] = true
	var body: CombatActor = _body_of(npc_id)
	if body == null:
		return                                       # nobody is near a death without a body
	var dying: Dying = Dying.new()
	dying.npc_id = npc_id
	dying.body = body
	dying.by_hand = killer_id == PLAYER_ID
	dying.left_s = tuning.last_words_after_s
	_dying.append(dying)


func _physics_process(delta: float) -> void:
	_new_run()
	for i: int in range(_dying.size() - 1, -1, -1):
		var dying: Dying = _dying[i]
		dying.left_s -= delta
		if dying.left_s > 0.0001:
			continue
		_dying.remove_at(i)
		_speak(dying)


func _new_run() -> void:
	if _run != Game.state.run:
		_run = Game.state.run
		_heard.clear()
		_dying.clear()


func _speak(dying: Dying) -> void:
	if not is_instance_valid(dying.body) or not dying.body.is_inside_tree() or not head_whole(dying.body):
		return
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if player == null or player.wounds.dead or player.state_id == PlayerFsm.Id.DOWN \
			or player.global_position.distance_to(dying.body.global_position) > tuning.last_words_m:
		return
	var facts: TalkFacts = TalkFacts.gather(dying.npc_id)
	facts.by_hand = dying.by_hand
	var words: DialogueChoice = DialogueRules.last_words(Content.get_def(TalkService.dialogue_for(dying.npc_id)) as DialogueDef, facts)
	if words != null:
		Bus.line_said.emit(dying.npc_id, words.text_key)


## False when the head is off, or the blow that killed was a blunt one to the head: that skull is broken, whether or not this
## body's mesh shows the dent.
static func head_whole(body: CombatActor) -> bool:
	var cutter: Dismemberment = body.get_node_or_null("Dismemberment") as Dismemberment
	if cutter != null and (cutter.severed_mask & DismemberRules.bit(DismemberRules.HEAD)) != 0:
		return false
	var info: HitInfo = body.last_info
	var result: HitResult = body.last_result
	return info == null or result == null or not (result.killed and result.part == Enums.BodyPart.HEAD
			and (info.tags & Enums.TAG_BLUNT) != 0 and SMASHING.has(info.kind))


func _body_of(npc_id: StringName) -> CombatActor:
	var director: VillageDirector = VillageDirector.current()
	var body: CombatActor = director.body_of(npc_id) if director != null else null
	if body == null:
		for n: Node in get_tree().get_nodes_in_group(BODIES):
			var a: CombatActor = n as CombatActor
			if a != null and a.actor_id == npc_id:
				body = a
				break
	return body if body != null and body.is_inside_tree() and not body.dormant else null
