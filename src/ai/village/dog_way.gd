class_name DogWay
extends RefCounted
## One dog's way over free ground (VillageDogs), found a little at a time. A guide (the walking mesh's way, or the straight
## line) is followed where a dog fits; the mesh runs closer by walls and posts than that, so round each stretch where it does not
## an A* over a grid of the dog's own finds the way. A wide way keeps a quarter metre more to everything, so that the nose stays
## out of walls; near its two ends any free ground will do.

const CELL_M: float = 0.5
const OFFSET_M: float = 0.125                 # the nodes lie in the middle of the ground cells (VillageDogsTuning.cell_m)
const SIDE_M: float = 0.25
const ENDS_NODES: int = 3                     # this near an end a narrow place will do
const OUT_NODES: int = 2                      # this near is the free ground for a dog caught where none can be
const MOST_NODES: int = 500                   # of one search round a stretch
const GREED: float = 1.3
const MOST_SKIPPED: int = 16                  # samples of the guide looked past at once
const SHUT: int = 0
const FREE: int = 1
const ROOMY: int = 2
const BY_FOLK: int = 4                        # added to FREE or ROOMY: somebody stands within the distance kept
const STEPS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]

var done: bool = false
var points: PackedVector3Array = PackedVector3Array()     # empty when done: there is no way
var wide: bool = true                                     # of the search in hand

var _free: Callable                           # (Vector3) -> bool
var _to: Vector3
var _samples: PackedVector3Array = PackedVector3Array()   # along the guide, CELL_M apart, the end last
var _next: int = 0                            # the first sample not yet in the way
var _last: Vector3                            # ...and where the way has come to
var _apart: bool = false                      # that sample is not the next one from there: a way to it has to be found
var _searching: bool = false
var _start: Vector2i
var _goal: Vector2i
var _goal_at: Vector3
var _came: Dictionary[Vector2i, Vector2i] = {}
var _cost: Dictionary[Vector2i, float] = {}
var _keys: PackedFloat32Array = PackedFloat32Array()      # a heap of what is still to be looked at, cheapest first
var _heap: Array[Vector2i] = []
var _avoid: PackedVector3Array
var _avoid_m: float
var _expanded: int = 0
var _ground: Dictionary[Vector2i, int] = {}               # by node: SHUT, FREE or ROOMY, with BY_FOLK
var _way: PackedVector3Array = PackedVector3Array()


## `guide`: a way from `from` to `to` to keep to where it can be kept to; empty: the straight line. `avoid`: who stands about
## just now, kept `avoid_m` off.
func _init(from: Vector3, to: Vector3, guide: PackedVector3Array, free: Callable, avoid: PackedVector3Array, avoid_m: float) -> void:
	_to = to
	_free = free
	_avoid = avoid
	_avoid_m = avoid_m
	_last = from
	var line: PackedVector3Array = guide.duplicate()
	if line.is_empty():
		line = PackedVector3Array([from, to])
	var was: Vector3 = from
	for p: Vector3 in line:
		var n: int = ceili(Vector2(p.x - was.x, p.z - was.z).length() / CELL_M)
		for k: int in range(1, n + 1):
			_samples.append(was.lerp(p, float(k) / float(n)))
		was = p
	_samples.append(to)


## Works on for about `usec`, and on a slow computer for `least` steps, so that it does not keep a dog standing; but no step is
## begun after `most_usec` (ground nobody asked about before takes long).
func work(usec: int, least: int = 1, most_usec: int = 1000000) -> void:
	var from: int = Time.get_ticks_usec()
	var spent: int = 0
	while not done and (spent < usec or (least > 0 and spent < most_usec)):
		least -= 1
		if _searching:
			_search_step()
		elif _apart:
			_search_round()
		elif _next >= _samples.size() - 1:
			_way.append(_to)
			points = _way
			done = true
		elif _fits(_samples[_next], _last, (_samples[_next] + _last) * 0.5):
			_last = _samples[_next]
			_way.append(_last)
			_next += 1
		else:
			_search_round()
		spent = Time.get_ticks_usec() - from


## The stretch from here to the next place of the guide where there is room.
func _search_round() -> void:
	var j: int = _next + 1
	while j < _samples.size() - 1 and j < _next + MOST_SKIPPED and not _roomy(_samples[j]):
		j += 1
	_next = j
	_apart = true
	if j < _samples.size() - 1 and not _roomy(_samples[j]):
		return                                        # still in a house, say: on along the guide
	_goal_at = _samples[mini(j, _samples.size() - 1)]
	_start = _node(_last)
	_goal = _node(_goal_at)
	wide = true
	_searching = true
	_begin()


func _begin() -> void:
	_came.clear()
	_cost.clear()
	_keys.clear()
	_heap.clear()
	_expanded = 0
	_cost[_start] = 0.0
	if _ground_at(_start) != SHUT:
		_push(_start, 0.0)
		return
	# its node is no ground: on from the free ones close by that it can walk to, or, caught where nobody can be, from any
	var caught: bool = not _free.call(_last)
	for x: int in range(-OUT_NODES, OUT_NODES + 1):
		for z: int in range(-OUT_NODES, OUT_NODES + 1):
			var n: Vector2i = _start + Vector2i(x, z)
			if _ground_at(n) != SHUT and (caught or _straight(_last, _flat_point(n))):
				_cost[n] = 2.0 * Vector2(x, z).length()
				_came[n] = _start
				_push(n, _cost[n])


func _search_step() -> void:
	if _heap.is_empty() or _expanded >= MOST_NODES:
		if wide:                                      # no way with room to spare: through the narrow places then
			wide = false
			_begin()
		elif _next < _samples.size() - 1:
			_searching = false                        # that place of the guide cannot be come to: a way to a later one,
			                                          # never straight on, which may be through a fence
			_next = mini(_next + 6, _samples.size() - 1)
		else:
			done = true
		return
	var n: Vector2i = _pop()
	_expanded += 1
	if (n - _goal).length_squared() <= 2:
		_finish(n)
		return
	var was: Vector3 = _flat_point(n)
	for step: Vector2i in STEPS:
		var next: Vector2i = n + step
		var cost: float = _cost[n] + (1.4142 if step.x != 0 and step.y != 0 else 1.0)
		if _cost.has(next) and _cost[next] <= cost:
			continue
		var ground: int = _ground_at(next)
		if ground == SHUT or (wide and ground & ROOMY == 0 and not (_near(next, _start) or _near(next, _goal))):
			continue
		var at: Vector3 = _flat_point(next)
		if (ground & BY_FOLK != 0 and not _clear_of_folk(at, was)) or not _free.call((at + was) * 0.5):
			continue
		_cost[next] = cost
		_came[next] = n
		var left: Vector2i = (next - _goal).abs()
		_push(next, cost + GREED * (float(maxi(left.x, left.y)) + 0.4142 * float(mini(left.x, left.y))))


## Free ground all the way.
func _straight(from: Vector3, to: Vector3) -> bool:
	var n: int = ceili(Vector2(to.x - from.x, to.z - from.z).length() / SIDE_M)
	for k: int in range(1, n):
		if not _free.call(from.lerp(to, float(k) / float(n))):
			return false
	return true


static func _near(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) <= ENDS_NODES and absi(a.y - b.y) <= ENDS_NODES


## Free ground at `at` and at `between`, and nobody standing there who is farther from `was`.
func _fits(at: Vector3, was: Vector3, between: Vector3) -> bool:
	return _free.call(at) and _free.call(between) and _clear_of_folk(at, was)


func _clear_of_folk(at: Vector3, was: Vector3) -> bool:
	for who: Vector3 in _avoid:
		var d: float = Vector2(at.x - who.x, at.z - who.z).length()
		if d < _avoid_m and d < Vector2(was.x - who.x, was.z - who.z).length():
			return false
	return true


func _roomy(at: Vector3) -> bool:
	for side: Vector3 in [Vector3.ZERO, Vector3(SIDE_M, 0.0, 0.0), Vector3(-SIDE_M, 0.0, 0.0), Vector3(0.0, 0.0, SIDE_M), Vector3(0.0, 0.0, -SIDE_M)]:
		if not _free.call(at + side):
			return false
	return true


## What the ground is at a node: asked once, though the search comes by from eight sides.
func _ground_at(n: Vector2i) -> int:
	if _ground.has(n):
		return _ground[n]
	var at: Vector3 = _flat_point(n)
	var ground: int = SHUT
	if _free.call(at):
		ground = ROOMY if _roomy(at) else FREE
		for who: Vector3 in _avoid:
			if absf(at.x - who.x) < _avoid_m and absf(at.z - who.z) < _avoid_m:
				ground += BY_FOLK
				break
	_ground[n] = ground
	return ground


static func _node(at: Vector3) -> Vector2i:
	return Vector2i(roundi((at.x - OFFSET_M) / CELL_M), roundi((at.z - OFFSET_M) / CELL_M))


func _flat_point(n: Vector2i) -> Vector3:
	return Vector3(float(n.x) * CELL_M + OFFSET_M, 0.0, float(n.y) * CELL_M + OFFSET_M)


func _point(n: Vector2i) -> Vector3:
	var x: float = float(n.x) * CELL_M + OFFSET_M
	var z: float = float(n.y) * CELL_M + OFFSET_M
	return Vector3(x, HeightField.shared().height_at(x, z), z)


func _finish(n: Vector2i) -> void:
	var back: PackedVector3Array = PackedVector3Array()
	while n != _start:
		back.append(_point(n))
		n = _came[n]
	back.reverse()
	_way.append_array(back)
	_last = _way[_way.size() - 1] if not _way.is_empty() else _last
	_searching = false
	_apart = false


func _push(n: Vector2i, key: float) -> void:
	var i: int = _heap.size()
	_heap.append(n)
	_keys.append(key)
	while i > 0:
		var up: int = (i - 1) >> 1
		if _keys[up] <= key:
			break
		_heap[i] = _heap[up]
		_keys[i] = _keys[up]
		i = up
	_heap[i] = n
	_keys[i] = key


func _pop() -> Vector2i:
	var top: Vector2i = _heap[0]
	var last: Vector2i = _heap.pop_back()
	var key: float = _keys[_keys.size() - 1]
	_keys.resize(_keys.size() - 1)
	var n: int = _heap.size()
	if n == 0:
		return top
	var i: int = 0
	while i * 2 + 1 < n:
		var low: int = i * 2 + 1
		if low + 1 < n and _keys[low + 1] < _keys[low]:
			low += 1
		if _keys[low] >= key:
			break
		_heap[i] = _heap[low]
		_keys[i] = _keys[low]
		i = low
	_heap[i] = last
	_keys[i] = key
	return top
