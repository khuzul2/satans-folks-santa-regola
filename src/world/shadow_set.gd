class_name ShadowSet
extends Resource
## The shadow meshes of one baked building (ShadowPieces), as bake_buildings.gd writes them next to its mesh: <id>_shadow.res.
## Cutting them when the game starts took close to a second with the finer houses.

@export var pieces: Array[ArrayMesh] = []
@export var whole: int = -1        # which piece kept its distance levels and the bounds of the whole mesh; -1: none
