class_name FalloutProvocations
extends Node
## The provocations of game-design.md 4 that no other system raises: Lust within 2 m of somebody Obsessed, Avarice within 2 m
## of unguarded valuables, Pride when a talk ends on a refusal the player could have overruled. Each begins a check through Soul,
## which holds the limits (cooldown, three a day, never in a talk or over a dressing). Once per coming near. A child of GameMain.
## Kneeling at Mass is not here: the player cannot kneel yet.

const BODIES: StringName = &"combat_actor"

var tuning: FalloutTuning = load(FalloutTuning.PATH) as FalloutTuning
var _near: Dictionary[int, bool] = {}          # instance ids already provoked by, while the player stays near
var _refused_by: StringName = &""
var _look_s: float = 0.0


func _ready() -> void:
	Bus.sin_ceded.connect(_on_ceded)


func _exit_tree() -> void:
	if Bus.sin_ceded.is_connected(_on_ceded):
		Bus.sin_ceded.disconnect(_on_ceded)


## Listens to the talks of this service.
func watch_talks(talks: TalkService) -> void:
	talks.opened.connect(_on_talk_opened)
	talks.ended.connect(_on_talk_ended)


func _on_talk_opened(talk: Talk) -> void:
	_refused_by = &""
	talk.line_shown.connect(_on_line)


func _on_line(line: TalkLine) -> void:
	if line.cede_sin == int(Enums.Sin.PRIDE):
		_refused_by = line.npc_id


func _on_ceded(sin_id: Enums.Sin, _value: int, _forced: bool) -> void:
	if sin_id == Enums.Sin.PRIDE:
		_refused_by = &""


func _on_talk_ended(_npc_id: StringName, reason: StringName) -> void:
	var by: StringName = _refused_by
	_refused_by = &""
	if by != &"" and (reason == &"end" or reason == &"left" or reason == &"enough"):
		var player: Node3D = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Node3D
		_provoke(Enums.Sin.PRIDE, by, player.global_position if player != null else Vector3.ZERO)


func _provoke(sin_id: Enums.Sin, target: StringName, at: Vector3) -> void:
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.EXPLORE
	ctx.target_id = target
	ctx.position = at
	Soul.begin_temptation(sin_id, ctx)


func _physics_process(delta: float) -> void:
	_look_s -= delta
	if _look_s > 0.0:
		return
	_look_s = tuning.look_every_s
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if player == null or player.dreaming or player.wounds.dead:
		return
	var still: Dictionary[int, bool] = {}
	var me: Vector3 = player.global_position
	var bodies: Array[Node] = get_tree().get_nodes_in_group(BODIES)
	for n: Node in bodies:
		var a: CombatActor = n as CombatActor
		if a == null or not a.is_alive() or not Game.state.npcs.has(a.actor_id) or Game.npc(a.actor_id).obsessed_stage <= 0:
			continue
		if not FalloutObsession.allowed(a.actor_id) or a.global_position.distance_to(me) > tuning.obsessed_near_m:
			continue
		still[a.get_instance_id()] = true
		if not _near.has(a.get_instance_id()):
			_provoke(Enums.Sin.LUST, a.actor_id, a.global_position)
	for n: Node in get_tree().get_nodes_in_group(PlayerAvarice.VALUABLE):
		var thing: Node3D = n as Node3D
		if thing == null or not thing.is_visible_in_tree() or thing.global_position.distance_to(me) > tuning.valuable_near_m \
				or _guarded(thing, bodies):
			continue
		still[thing.get_instance_id()] = true
		if not _near.has(thing.get_instance_id()):
			_provoke(Enums.Sin.AVARICE, &"", thing.global_position)
	_near = still


## Somebody alive stands by it.
func _guarded(thing: Node3D, bodies: Array[Node]) -> bool:
	for n: Node in bodies:
		var a: CombatActor = n as CombatActor
		if a != null and a.is_alive() and a.global_position.distance_to(thing.global_position) <= tuning.guard_m:
			return true
	return false
