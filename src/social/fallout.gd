class_name Fallout
extends Node
## The humbled, the robbed and the Obsessed are heard (game-design.md 4): when Soul says somebody has something to say, or a
## theft comes out (flag `robbed_<npc without npc_>`, the trade's side), they say the line of their talk file's `fallout` to
## whoever stands near. It is said only if the player is near enough to hear it, and nothing is kept for later. A child of GameMain.

const ROBBED: String = "robbed_"
const NPC: String = "npc_"
const BODIES: StringName = &"combat_actor"

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var _heard_robbed: Dictionary[StringName, bool] = {}
var _run: RunState = null


func _ready() -> void:
	Soul.fallout_due.connect(say_fallout)
	Bus.bell_rang.connect(_on_bell)
	_mark_known()


func _exit_tree() -> void:
	if Soul.fallout_due.is_connected(say_fallout):
		Soul.fallout_due.disconnect(say_fallout)
	if Bus.bell_rang.is_connected(_on_bell):
		Bus.bell_rang.disconnect(_on_bell)


## The thefts that were out before (a loaded save, a new run) are not news.
func _mark_known() -> void:
	_run = Game.state.run
	_heard_robbed.clear()
	for flag: StringName in _run.flags:
		if String(flag).begins_with(ROBBED):
			_heard_robbed[flag] = true


func _physics_process(_delta: float) -> void:
	if _run != Game.state.run:
		_mark_known()


func _on_bell(_bell: Enums.Bell) -> void:
	_say_robbed.call_deferred()               # after the bell's own business, whoever's it is


func _say_robbed() -> void:
	if _run != Game.state.run:
		_mark_known()
		return
	for flag: StringName in _run.flags:
		if String(flag).begins_with(ROBBED) and not _heard_robbed.has(flag):
			_heard_robbed[flag] = true
			_say_line(StringName(NPC + String(flag).trim_prefix(ROBBED)), DialogueDef.ROBBED)


## The line of this person about `what` was done to them (Enums.Sin, or DialogueDef.ROBBED), &"" when their talk file has none.
static func line_key(npc_id: StringName, what: int) -> StringName:
	var id: StringName = TalkService.dialogue_for(npc_id)
	if id == &"":
		return &""
	var def: DialogueDef = Content.get_def(id) as DialogueDef
	return def.fallout.get(what, &"")


func say_fallout(npc_id: StringName, sin_id: Enums.Sin) -> void:
	if sin_id == Enums.Sin.LUST and not CedeRules.lust_target_allowed(ChildRules.def_of(npc_id)):
		return
	_say_line(npc_id, sin_id)


func _say_line(npc_id: StringName, what: int) -> void:
	var key: StringName = line_key(npc_id, what)
	if key != &"":
		say(npc_id, key)


## True when the words were heard: the speaker has a living body and the player stands near it.
func say(npc_id: StringName, key: StringName) -> bool:
	var speaker: CombatActor = body_of(get_tree(), npc_id)
	var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
	if speaker == null or player == null or speaker.global_position.distance_to(player.global_position) > tuning.hear_m:
		return false
	Bus.line_said.emit(npc_id, key)
	return true


static func body_of(tree: SceneTree, npc_id: StringName) -> CombatActor:
	var director: VillageDirector = VillageDirector.current()
	if director != null and director.body_of(npc_id) != null:
		return director.body_of(npc_id) if director.body_of(npc_id).is_alive() else null
	for n: Node in tree.get_nodes_in_group(BODIES):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == npc_id and a.is_alive():
			return a
	return null
