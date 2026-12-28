class_name InsideVolume
extends Node3D
## MOOD-16: the space inside a building's walls, all storeys and stairs. It only says where the inside colours are
## (InsideColours) and where no wind moves cloaks (ClothSway); no sound, weather or rule reads it. The builders place one per building.

const GROUP: StringName = &"inside_volume"

@export var size: Vector3 = Vector3.ZERO


func _enter_tree() -> void:
	add_to_group(GROUP)


## How far `point` (world) is inside the walls, in metres along the floor; negative outside. Height only has to fit:
## the floor and the ceiling are no doorway.
func depth(point: Vector3) -> float:
	var p: Vector3 = global_transform.affine_inverse() * point
	var half: Vector3 = size * 0.5
	if absf(p.y) > half.y:
		return -INF
	return minf(half.x - absf(p.x), half.z - absf(p.z))
