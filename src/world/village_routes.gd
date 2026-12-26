class_name VillageRoutes
extends Resource
## The baked walking routes between the places of the village (studio/village/plan.md part A): for every pair of places
## that some schedule joins, the points over the ground and the length. Written by tools/world/bake_routes into
## content/world/village_routes.res. Each pair is stored once, from the id that sorts first; asking the other way
## round turns it over. The points start and end at the places' positions; where a place lies behind a door the route
## runs through the doorway (opening the door is the walker's job).

const PATH: String = "res://content/world/village_routes.res"

@export var paths: Dictionary[String, PackedVector3Array] = {}
@export var lengths: Dictionary[String, float] = {}


static func pair_key(a: StringName, b: StringName) -> String:
	var first: String = String(a)
	var second: String = String(b)
	return first + "|" + second if first < second else second + "|" + first


func has_route(a: StringName, b: StringName) -> bool:
	return paths.has(pair_key(a, b))


## The points from `a` to `b`; empty when no route was baked (or when `a` is `b`).
func points(a: StringName, b: StringName) -> PackedVector3Array:
	var key: String = pair_key(a, b)
	if not paths.has(key):
		return PackedVector3Array()
	var out: PackedVector3Array = paths[key].duplicate()
	if String(b) < String(a):
		out.reverse()
	return out


## Metres along the route; 0 when `a` is `b` or no route was baked.
func length(a: StringName, b: StringName) -> float:
	var key: String = pair_key(a, b)
	return lengths[key] if lengths.has(key) else 0.0


## Stores the route from `a` to `b`.
func put(a: StringName, b: StringName, route: PackedVector3Array) -> void:
	var stored: PackedVector3Array = route.duplicate()
	if String(b) < String(a):
		stored.reverse()
	var total: float = 0.0
	for i: int in range(1, stored.size()):
		total += stored[i - 1].distance_to(stored[i])
	var key: String = pair_key(a, b)
	paths[key] = stored
	lengths[key] = total
