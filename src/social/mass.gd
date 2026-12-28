class_name Mass
extends Node
## Hearing Mass (studio/talk/plan.md step 6): from 8 to 9 by the church door or in the nave for most of the hour, there at the
## end, with no trait to be seen and nobody hurt. Then `deed_mass` is booked and one Mass owed is paid. A clock that is set counts
## as absence. A child of GameMain; what it counts is in RunState.

const DOOR_PLACE: StringName = &"plc_church_door"
const PRIEST: StringName = &"npc_priest"
const OUSTED: StringName = &"priest_ousted"
const DEED: StringName = &"deed_mass"
const PLAYER_ID: StringName = &"player"
const BODIES: StringName = &"combat_actor"
const DETECTION_PATH: String = "res://content/rules/detection.tres"

var tuning: ConfessionalTuning = load(ConfessionalTuning.PATH) as ConfessionalTuning

var _last: float = -1.0              # absolute hours at the last tick
var _run: RunState = null


func _ready() -> void:
	Bus.actor_damaged.connect(_on_hurt)


func _exit_tree() -> void:
	if Bus.actor_damaged.is_connected(_on_hurt):
		Bus.actor_damaged.disconnect(_on_hurt)


static func priest_here() -> bool:
	return not Rumours.is_dead(PRIEST) and not Game.flag(OUSTED)


func _physics_process(_delta: float) -> void:
	tick(_player_there())


## One look at the clock. `there`: the player stands where Mass is heard.
func tick(there: bool) -> void:
	var run: RunState = Game.state.run
	var now: float = Clock.absolute_hours()
	if _run != run:
		_run = run
		_last = -1.0
	var was: float = now if _last < 0.0 else _last
	_last = now
	var day: int = floori(was / 24.0)
	var from: float = day * 24.0 + tuning.mass_from_hour - Clock.tuning.day_start_hour
	var to: float = day * 24.0 + tuning.mass_to_hour - Clock.tuning.day_start_hour
	if now < from or was >= to or now < was or not priest_here():
		return
	if run.mass_day != day:
		run.mass_day = day
		run.mass_heard_h = 0.0
		run.mass_spoiled = false
	var passed: bool = now - was <= tuning.mass_jump_h
	if there and passed:
		run.mass_heard_h += maxf(minf(now, to) - maxf(was, from), 0.0)
		var detection: DetectionTuning = load(DETECTION_PATH) as DetectionTuning
		if VillageGuilt.exposed_marks(tuning.mass_trait_m, 1.0, detection) > 0:
			run.mass_spoiled = true
	if now >= to and there and passed and not run.mass_spoiled and run.mass_heard_h >= (to - from) * tuning.mass_share - 0.0001:
		_heard()


## Those who are there see it; a Mass comes off what is owed, and the last one does the player good.
func _heard() -> void:
	Soul.commit_deed(DEED, _door(), _others_there())
	var run: RunState = Game.state.run
	if run.penance > 0:
		run.penance -= 1
		if run.penance == 0:
			Soul.add_standing(tuning.mass_standing)


static func _door() -> Vector3:
	return (Content.get_def(DOOR_PLACE) as PlaceDef).position if Content.has_def(DOOR_PLACE) else Vector3.ZERO


func _player_there() -> bool:
	var player: Player = get_tree().get_first_node_in_group(GroupNames.PLAYER) as Player
	if player == null or player.wounds.dead or player.dreaming:
		return false
	return _near(player.global_position) or _in_nave(player)


func _near(at: Vector3) -> bool:
	var door: Vector3 = _door()
	return Vector2(at.x - door.x, at.z - door.z).length() <= tuning.mass_near_m


static func _in_nave(player: Player) -> bool:
	for n: Node in player.get_tree().get_nodes_in_group(GroupNames.CONSECRATED):
		var area: Area3D = n as Area3D
		if area != null and IndoorZone.player_is_indoors() and area.overlaps_body(player):
			return true
	return false


func _others_there() -> int:
	var count: int = 0
	if not is_inside_tree():
		return 0
	for n: Node in get_tree().get_nodes_in_group(BODIES):
		var a: CombatActor = n as CombatActor
		if a != null and a.civil and a.is_alive() and _near(a.global_position):
			count += 1
	return count


## Somebody hurt by the player during the hour spoils it.
func _on_hurt(actor_id: StringName, _hit: HitResult) -> void:
	var hour: float = Clock.now_hours()
	if hour < tuning.mass_from_hour or hour >= tuning.mass_to_hour or Game.state.run.mass_day != Clock.day():
		return
	for n: Node in get_tree().get_nodes_in_group(BODIES):
		var a: CombatActor = n as CombatActor
		if a != null and a.actor_id == actor_id and a.last_info != null and a.last_info.attacker_id == PLAYER_ID:
			Game.state.run.mass_spoiled = true
