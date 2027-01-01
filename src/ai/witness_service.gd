class_name WitnessService
extends Node
## The only source of the `witnesses` number of a deed (architecture.md 7). A node of the valley, not an autoload; where there
## is none (the yard, most tests) nobody sees anything. Made by VillageWatch.
##
## Sight takes somebody awake, in the body, facing the spot (or very near), in range for the light there and with a clear line.
## Hearing (WitnessKind.SOUND) also takes the sleeping and those without a body; walls halve it. The number is taken when the
## deed happens: somebody who saw a murder and is killed before they meet anybody has still seen it (game-design.md books it at
## once, and the booking is not taken back).

const EYE_M: float = 1.6
const CHEST_M: float = 1.1

static var _current: WitnessService = null

var watch: VillageWatch = null             # who the people are
var last_seers: Array[StringName] = []     # who saw the death that `count_kill` last counted


static func current() -> WitnessService:
	return _current


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


## How many living people of the village notice something at `position` now.
func count(position: Vector3, kind: Enums.WitnessKind) -> int:
	return witnesses(position, kind).size()


## Who they are. `without`: the one it happens to. Children under seven are not witnesses (ChildRules).
func witnesses(position: Vector3, kind: Enums.WitnessKind, without: StringName = &"") -> Array[StringName]:
	return noticers(position, kind, without).filter(func(id: StringName) -> bool:
		return ChildRules.counts_as_witness(watch.def_of(id)))


## Everybody who notices, the small children too: they are frightened by it.
func noticers(position: Vector3, kind: Enums.WitnessKind, without: StringName = &"") -> Array[StringName]:
	var out: Array[StringName] = []
	if watch == null or not watch.is_inside_tree():
		return out
	var village: VillageTuning = watch.tuning
	var night: bool = Clock.phase() == Enums.Phase.NIGHT or Clock.phase() == Enums.Phase.DUSK
	var sight: float = DetectionRules.sight_range(night, LightProbeSampler.sample(position, watch), false, watch.detection)
	for p: VillageWatch.Person in watch.persons():
		if p.id == without or p.candled:
			continue
		var d: float = p.position.distance_to(position)
		if kind == Enums.WitnessKind.SIGHT:
			if p.body == null or p.asleep or d > sight or (d > village.all_round_m and not _facing(p.body, position)) \
					or not clear_line(p.position + Vector3.UP * EYE_M, position + Vector3.UP * CHEST_M):
				continue
		else:
			var reach: float = village.hear_kill_m
			if d <= reach and not clear_line(p.position + Vector3.UP * EYE_M, position + Vector3.UP * CHEST_M):
				reach *= watch.detection.wall_hearing_factor
			if d > reach:
				continue
		out.append(p.id)
	return out


func clear_line(from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.DOOR | Layers.SIGHT)
	return watch.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _facing(body: CombatActor, position: Vector3) -> bool:
	var to: Vector3 = position - body.global_position
	to.y = 0.0
	return body.forward().dot(to.normalized()) >= cos(deg_to_rad(watch.detection.sight_cone_deg * 0.5))


## Witnesses of the death of `victim`, who is not one of them. 0 without a service, or when the player did not kill.
static func count_kill(victim: CombatActor, killer: StringName) -> int:
	if _current == null:
		return 0
	_current.last_seers = []
	if killer != &"player":
		return 0
	_current.last_seers = _current.witnesses(victim.global_position, Enums.WitnessKind.SIGHT, victim.actor_id)
	return _current.last_seers.size()
