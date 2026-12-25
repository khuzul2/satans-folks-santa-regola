class_name CandleWaxPieces
extends Resource
## MOOD-17: the wax round every wick, cut from the places when they are built, so that loading a place does not walk its
## whole mesh (tools/world/bake_candle_wax.tscn). Pieces made for other wicks or settings are not used.

const PATH: String = "res://content/light/candle_wax.res"

@export var pieces: Dictionary[String, Array] = {}                # place scene path -> one ArrayMesh or null per wick
@export var wicks: Dictionary[String, PackedVector3Array] = {}    # ...and the wicks they were cut for
@export var radius_m: float = 0.0
@export var fade_m: float = 0.0


## The pieces of `path`, empty if they were not cut for exactly these wicks and settings.
func matching(path: String, at: PackedVector3Array, radius: float, fade: float) -> Array[ArrayMesh]:
	var out: Array[ArrayMesh] = []
	if wicks.get(path, PackedVector3Array()) == at and is_equal_approx(radius_m, radius) and is_equal_approx(fade_m, fade):
		out.assign(pieces[path])
	return out
