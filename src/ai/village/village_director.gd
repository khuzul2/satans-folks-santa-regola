class_name VillageDirector
extends Node3D
## The people of the village and their day (M3-06, M3-09). Interface; the insides follow.

const GROUP: StringName = &"village_director"

static var _current: VillageDirector = null


static func current() -> VillageDirector:
	return _current


func _enter_tree() -> void:
	add_to_group(GROUP)
	_current = self


func _exit_tree() -> void:
	if _current == self:
		_current = null


func people() -> Array[StringName]:
	return []


func body_of(_id: StringName) -> CombatActor:
	return null


func slot_of(_id: StringName) -> PlaceSlot:
	return null


func position_of(_id: StringName) -> Vector3:
	return Vector3.ZERO


func is_indoors(_id: StringName) -> bool:
	return false


func is_asleep(_id: StringName) -> bool:
	return false
