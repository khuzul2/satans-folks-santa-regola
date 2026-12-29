class_name LyingDead
extends Resource
## How the dead of the common grave lie, made by tools/forge/forge_graves.py (common_grave_lying.tres): where each comes to rest on the floor and on
## those before him, the form of a wrapped body in slices, and how high lime and earth stand between those already covered.

@export var at: PackedFloat32Array                       # seven for each: the place, the turn as a quaternion
@export var slice_z: PackedFloat32Array                  # along the body
@export var slice_half: PackedFloat32Array               # half its width there
@export var slice_top: PackedFloat32Array                # its top over the body's middle line
@export var single: int = 12                             # so many lie to be seen, the last ones; those before them are covered
@export var levels: PackedFloat32Array                   # height of the earth with 0, 1, 2.. covered


func count() -> int:
	@warning_ignore("integer_division")
	return at.size() / 7


func place(i: int) -> Transform3D:
	var k: int = clampi(i, 0, count() - 1) * 7
	return Transform3D(Basis(Quaternion(at[k + 3], at[k + 4], at[k + 5], at[k + 6]).normalized()), Vector3(at[k], at[k + 1], at[k + 2]))


func level(covered: int) -> float:
	return levels[clampi(covered, 0, levels.size() - 1)]
