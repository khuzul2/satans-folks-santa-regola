class_name BloodTrail
extends Node
## The player's blood trail (game-design.md 4: Ire leaves one for 60 s that wolves, Miclet and patrols follow; 8.3: a
## Major wound bleeds a steady trail). A child node of the Player, in group `blood_trail`.
##
## How the AI follows it (no Bus signal needed): `get_tree().get_first_node_in_group(BloodTrail.GROUP) as BloodTrail`, then
## `points()` (oldest first, world positions of drops still fresh) or `nearest_to(pos, radius)` for the closest drop that a
## tracker standing at `pos` can smell, and `newest_near(pos, radius)` for the drop to walk to next (the freshest one
## inside the radius, so the tracker follows the trail toward the player). `NONE` is returned when there is nothing.

const GROUP: StringName = &"blood_trail"
const NONE: Vector3 = Vector3(1.0e9, 1.0e9, 1.0e9)
const SOURCE_IRE: StringName = &"ire"
const SOURCE_WOUND: StringName = &"wound"

var life_s: float = 60.0
var max_points: int = 90
var _drops: Array[Dictionary] = []      # {pos: Vector3, age: float, source: StringName}


func _ready() -> void:
	add_to_group(GROUP)


func configure(life: float, cap: int) -> void:
	life_s = life
	max_points = cap


func add(pos: Vector3, source: StringName) -> void:
	_drops.append({"pos": pos, "age": 0.0, "source": source})
	while _drops.size() > max_points:
		_drops.remove_at(0)


func tick(delta: float) -> void:
	var keep: Array[Dictionary] = []
	for d: Dictionary in _drops:
		var age: float = d["age"]
		age += delta
		if age < life_s:
			d["age"] = age
			keep.append(d)
	_drops = keep


func count() -> int:
	return _drops.size()


func is_empty() -> bool:
	return _drops.is_empty()


func clear() -> void:
	_drops.clear()


func points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for d: Dictionary in _drops:
		var p: Vector3 = d["pos"]
		out.append(p)
	return out


func points_from(source: StringName) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for d: Dictionary in _drops:
		var s: StringName = d["source"]
		if s == source:
			var p: Vector3 = d["pos"]
			out.append(p)
	return out


## The closest drop within `radius` of `pos`, or NONE.
func nearest_to(pos: Vector3, radius: float) -> Vector3:
	var best: Vector3 = NONE
	var best_d: float = radius
	for d: Dictionary in _drops:
		var p: Vector3 = d["pos"]
		var dist: float = p.distance_to(pos)
		if dist <= best_d:
			best_d = dist
			best = p
	return best


## The freshest drop within `radius` of `pos`, or NONE: where a tracker goes next.
func newest_near(pos: Vector3, radius: float) -> Vector3:
	for i: int in range(_drops.size() - 1, -1, -1):
		var p: Vector3 = _drops[i]["pos"]
		if p.distance_to(pos) <= radius:
			return p
	return NONE
