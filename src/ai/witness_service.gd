class_name WitnessService
extends Node
## The only source of the `witnesses` number of a deed (architecture.md 7). A node of the valley, not an autoload; where there
## is none (the yard, most tests) nobody sees anything. Stub of the living village (studio/village/plan.md): M3-05 fills it in.

static var _current: WitnessService = null


static func current() -> WitnessService:
	return _current


func _enter_tree() -> void:
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


## How many living people of the village notice something at `position` now.
func count(_position: Vector3, _kind: Enums.WitnessKind) -> int:
	return 0


## Witnesses of the death of `victim`, who is not one of them. 0 without a service, or when the player did not kill.
static func count_kill(victim: CombatActor, killer: StringName) -> int:
	if _current == null or killer != &"player":
		return 0
	return _current.count(victim.global_position, Enums.WitnessKind.SIGHT)
