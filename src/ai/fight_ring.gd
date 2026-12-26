class_name FightRing
extends Node
## The bodies that wait round the player share a ring (game-design.md 8.6): their places fill the free arcs between the bodies
## that are not waiting (striking, coming in, stepping out), so that a group encircles; each weaves about its place at its own
## pace, and places are traded only when that closes the ring. About a third waits on a wider second ring. It also deals each
## body of a new fight its FightManner, from a shuffled bag per archetype.

const GROUP: StringName = &"fight_ring"
const STALE_S: float = 0.4                  # a body that has not asked for its place this long has left the ring
const ARRANGE_S: float = 0.4                # the places follow the fight this often
const AROUND_M: float = 8.0                 # a fighting body this near the player takes up its side of the ring
const SWAP_RAD: float = 0.6                 # a place that moves more than this is a change of places...
const SWAP_GAIN_RAD: float = 0.35           # ...made only when the largest gap gets this much smaller
const FRONT_RAD: float = 0.55               # half the arc before the player's eyes that a way round rather not cross
const FRONT_COST_RAD: float = 1.6           # ...counted as this much more way
const WIDE_FROM: int = 4                    # with this many places or more, every third is on the wider ring
const WIDE_M: float = 1.5
const PAIR_SIDE_RAD: float = 0.22
const WEAVE_RAD: float = 0.26               # each body moves this far to both sides of its place...
const WEAVE_S: float = 3.0                  # ...once in this long, or up to WEAVE_SPREAD_S longer
const WEAVE_SPREAD_S: float = 2.0
const SWAY_S: float = 2.4
const STREAM: StringName = &"ai_manner"

class Seat:
	var seen_s: float = 0.0
	var at: float = 0.0               # the bearing it has now
	var place: float = 0.0            # the bearing it is to wait at
	var placed: bool = false
	var wide: bool = false
	var stuck_until: float = 0.0      # until then its place stays where it got to: the way to another is shut
	var pair: int = 0                 # 0 = alone
	var phase: float = 0.0


var _clock: float = 0.0
var _arrange_left_s: float = ARRANGE_S
var _joined: int = 0
var _player: Node3D
var _seats: Dictionary[int, Seat] = {}
var _bags: Dictionary[StringName, Array] = {}
var _dealt: Array[int] = []       # instance ids of this fight's bodies
var _open_pair: int = 0
var _pairs: int = 0


static func of(node: Node) -> FightRing:
	var tree: SceneTree = node.get_tree()
	var found: Node = tree.get_first_node_in_group(GROUP)
	if found != null:
		return found as FightRing
	var r: FightRing = FightRing.new()
	r.name = "FightRing"
	r.process_physics_priority = -10       # before the bodies, whenever it was made: a fight is the same from run to run
	r.add_to_group(GROUP)
	tree.root.add_child(r)
	return r


func _physics_process(delta: float) -> void:
	if _seats.is_empty():
		return                      # nobody waits: nothing moves
	_clock += delta
	_arrange_left_s -= delta
	var stale: bool = false
	for id: int in _seats:
		if _clock - _seats[id].seen_s > STALE_S:
			stale = true
	if stale:
		for id: int in _seats.keys():
			if _clock - _seats[id].seen_s > STALE_S:
				_seats.erase(id)
	if stale or _arrange_left_s <= 0.0:
		_arrange()


## The bearing (atan2(x, z) from the player) that `a`, which stands at bearing `at` now, makes for: its place and its weave about it.
func seat(a: CombatActor, at: float) -> float:
	var id: int = a.get_instance_id()
	var s: Seat = _seats.get(id)
	_player = a.target()
	if s == null:
		s = Seat.new()
		s.pair = a.pair_key
		_joined += 1
		s.phase = fposmod(float(a.swing_id + _joined) * 2.399, TAU)
		s.at = at
		s.seen_s = _clock
		_seats[id] = s
		_arrange()
	s.at = at
	s.seen_s = _clock
	var period: float = WEAVE_S + fposmod(s.phase * 1.7, WEAVE_SPREAD_S)
	return s.place + sin(_clock * TAU / period + s.phase) * WEAVE_RAD


## `a` cannot get to its place: the bearing `at` it has reached is its place for `for_s` seconds, and the others fill round it.
func settle(a: CombatActor, at: float, for_s: float) -> void:
	var s: Seat = _seats.get(a.get_instance_id())
	if s == null:
		return
	s.place = at
	s.stuck_until = _clock + for_s
	_arrange()


## The middle of the widest arc round the player that no other fighting body stands in: where one that steps out should drift.
func open_bearing(a: CombatActor, at: float) -> float:
	_player = a.target()
	var others: Array[float] = _around({a.get_instance_id(): true})
	for id: int in _seats:
		if id != a.get_instance_id():
			others.append(fposmod(_seats[id].place, TAU))
	if others.is_empty():
		return at
	others.sort()
	var best: float = 0.0
	var middle: float = at
	for i: int in range(others.size()):
		var arc: float = _arc(others, i)
		if arc > best:
			best = arc
			middle = others[i] + arc * 0.5
	return middle


## How much farther out this body's place lies.
func wide_m(a: CombatActor) -> float:
	var s: Seat = _seats.get(a.get_instance_id())
	return WIDE_M if s != null and s.wide else 0.0


## -1..1, the sway of this body in and out.
func sway(a: CombatActor) -> float:
	var s: Seat = _seats.get(a.get_instance_id())
	var phase: float = s.phase if s != null else 0.0
	return sin(_clock * TAU / (SWAY_S * (0.8 + fposmod(phase, 0.5))) + phase)


## The way the player looks, as a bearing.
func front() -> float:
	if not is_instance_valid(_player):
		return 0.0
	var fwd: Vector3 = -_player.global_transform.basis.z
	return atan2(fwd.x, fwd.z)


func seated() -> int:
	return _seats.size()


## The bearings of the fighting bodies near the player that are not in `skip` (instance ids).
func _around(skip: Dictionary) -> Array[float]:
	var out: Array[float] = []
	if not is_instance_valid(_player):
		return out
	for node: Node in get_tree().get_nodes_in_group(&"combat_actor"):
		var o: CombatActor = node as CombatActor
		if o == null or skip.has(o.get_instance_id()) or o.brain == null or not o.is_alive():
			continue
		if o.brain.state in [Brain.S.IDLE, Brain.S.FLEE, Brain.S.COWER, Brain.S.DEAD]:
			continue
		var d: Vector3 = o.global_position - _player.global_position
		if Vector2(d.x, d.z).length() <= AROUND_M:
			out.append(fposmod(atan2(d.x, d.z), TAU))
	return out


## The arc from the i-th of the sorted bearings to the next one round.
static func _arc(sorted: Array[float], i: int) -> float:
	if sorted.size() == 1:
		return TAU
	return fposmod(sorted[(i + 1) % sorted.size()] - sorted[i], TAU)


static func _largest_gap(bearings: Array[float]) -> float:
	var sorted: Array[float] = []
	for b: float in bearings:
		sorted.append(fposmod(b, TAU))
	sorted.sort()
	var best: float = 0.0
	for i: int in range(sorted.size()):
		best = maxf(best, _arc(sorted, i))
	return best


## `n` places in the free arcs between the `fixed` bearings, one by one into the arc that has the most room for it. In order round.
static func _places(fixed: Array[float], n: int) -> Array[float]:
	var counts: Array[int] = []
	counts.resize(fixed.size())
	counts.fill(0)
	for k: int in range(n):
		var best: int = 0
		for i: int in range(1, fixed.size()):
			if _arc(fixed, i) / float(counts[i] + 1) > _arc(fixed, best) / float(counts[best] + 1):
				best = i
		counts[best] += 1
	var out: Array[float] = []
	for i: int in range(fixed.size()):
		for k: int in range(counts[i]):
			out.append(fposmod(fixed[i] + _arc(fixed, i) * float(k + 1) / float(counts[i] + 1), TAU))
	out.sort()
	return out


## The way from `from` to `to`, longer when its short way passes before the player's eyes.
func _way(from: float, to: float, eyes: float) -> float:
	var turn: float = angle_difference(from, to)
	var eye: float = angle_difference(from, eyes)
	var crosses: bool = absf(eye) > FRONT_RAD and absf(angle_difference(to, eyes)) > FRONT_RAD \
			and signf(eye) == signf(turn) and absf(eye) < absf(turn)
	return absf(turn) + (FRONT_COST_RAD if crosses else 0.0)


## Places in the free arcs, given out in the order the bodies stand round the player now, so that nobody crosses another, and by
## the shortest ways. Places held already are kept unless a change of places closes the ring.
func _arrange() -> void:
	_arrange_left_s = ARRANGE_S
	var units: Array[Array] = []           # [bearing, seats]
	var by_pair: Dictionary[int, int] = {}
	var waiting: Dictionary = {}
	var shut_in: Array[float] = []         # places of those that cannot get on: they stand there like fighting bodies
	for id: int in _seats:
		var s: Seat = _seats[id]
		waiting[id] = true
		if s.stuck_until > _clock:
			shut_in.append(fposmod(s.place, TAU))
			continue
		if s.pair != 0 and by_pair.has(s.pair):
			var mates: Array = units[by_pair[s.pair]][1]
			mates.append(s)
			continue
		if s.pair != 0:
			by_pair[s.pair] = units.size()
		units.append([fposmod(s.at, TAU), [s]])
	if units.is_empty():
		_deal_wide()
		return
	units.sort_custom(func(l: Array, r: Array) -> bool: return l[0] < r[0])
	var n: int = units.size()
	var fixed: Array[float] = _around(waiting)
	fixed.append_array(shut_in)
	fixed.sort()
	var places: Array[float] = []
	if fixed.is_empty():                   # everybody waits: spread evenly round from where they stand
		var mean: Vector2 = Vector2.ZERO
		for i: int in range(n):
			var bearing: float = units[i][0]
			mean += Vector2.from_angle(bearing - TAU * float(i) / float(n))
		for i: int in range(n):
			places.append(fposmod(mean.angle() + TAU * float(i) / float(n), TAU))
		places.sort()
	else:
		places = _places(fixed, n)
	var turn: int = 0
	var shortest: float = INF
	var eyes: float = front()
	for r: int in range(n):
		var cost: float = 0.0
		for i: int in range(n):
			var from: float = units[i][0]
			var way: float = _way(from, places[(i + r) % n], eyes)
			cost += way * way
		if cost < shortest:
			shortest = cost
			turn = r
	var held: Array[float] = []
	var offered: Array[float] = []
	var all_placed: bool = true
	var swaps: bool = false
	var targets: Array[float] = []
	var seats: Array[Seat] = []
	for i: int in range(n):
		var pair: Array = units[i][1]
		for k: int in range(pair.size()):
			var s: Seat = pair[k]
			var place: float = places[(i + turn) % n] + (0.0 if pair.size() < 2 else PAIR_SIDE_RAD * (2.0 * float(k) - 1.0))
			seats.append(s)
			targets.append(place)
			offered.append(place)
			held.append(s.place)
			all_placed = all_placed and s.placed
			swaps = swaps or (s.placed and absf(angle_difference(s.place, place)) > SWAP_RAD)
	held.append_array(fixed)
	offered.append_array(fixed)
	if all_placed and swaps and _largest_gap(offered) > _largest_gap(held) - SWAP_GAIN_RAD:
		_deal_wide()
		return
	for i: int in range(seats.size()):
		seats[i].place = targets[i]
		seats[i].placed = true
	_deal_wide()


## About a third of the places lie on the wider ring. A body keeps its ring: only when the number of waiting bodies asks for one
## more or one fewer out there does one change, the one that leaves the wide ones best spread round. Pair mates share a ring.
func _deal_wide() -> void:
	var units: Array[Array] = []           # [bearing, seats]
	var by_pair: Dictionary[int, int] = {}
	for id: int in _seats:
		var s: Seat = _seats[id]
		if s.pair != 0 and by_pair.has(s.pair):
			var mates: Array = units[by_pair[s.pair]][1]
			mates.append(s)
			continue
		if s.pair != 0:
			by_pair[s.pair] = units.size()
		units.append([fposmod(s.place, TAU), [s]])
	units.sort_custom(func(l: Array, r: Array) -> bool: return l[0] < r[0])
	var n: int = units.size()
	var wide: Array[bool] = []
	for unit: Array in units:
		var mates: Array = unit[1]
		wide.append(mates.any(func(s: Seat) -> bool: return s.wide))
	@warning_ignore("integer_division")
	var want: int = n / 3 if n >= WIDE_FROM else 0
	while wide.count(true) != want:
		var add: bool = wide.count(true) < want
		var pick: int = -1
		var best: int = -1
		for i: int in range(n):
			if wide[i] == add:
				continue
			var near: int = n                  # places round to the nearest other wide one
			for j: int in range(n):
				if j != i and wide[j]:
					near = mini(near, mini(absi(i - j), n - absi(i - j)))
			var score: int = near if add else n - near
			if score > best:
				best = score
				pick = i
		wide[pick] = add
	for i: int in range(n):
		for s: Seat in units[i][1]:
			s.wide = wide[i]


## The manner of a body that joins the fight (null: its archetype has none). A new fight, with nobody of the last one left, starts anew.
func deal(a: CombatActor) -> FightManner:
	var on: bool = false
	for w: int in _dealt:
		var o: CombatActor = instance_from_id(w) as CombatActor if is_instance_id_valid(w) else null
		if o != null and o.is_inside_tree() and o.is_alive() and not o.is_queued_for_deletion():
			on = true
			break
	if not on:
		_reset()
	_dealt.append(a.get_instance_id())
	if a.archetype.manners.is_empty():
		return null
	var bag: Array = _bags.get_or_add(a.archetype.id, [])
	if bag.is_empty():
		bag.append_array(a.archetype.manners)
		var rng: RandomNumberGenerator = Rng.stream(STREAM)
		for i: int in range(bag.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var kept: Variant = bag[i]
			bag[i] = bag[j]
			bag[j] = kept
	var manner: FightManner = bag.pop_back()
	if manner.paired:
		if _open_pair == 0:
			_pairs += 1
			_open_pair = _pairs
			a.pair_key = _open_pair
		else:
			a.pair_key = _open_pair
			_open_pair = 0
	return manner


func _reset() -> void:
	_seats.clear()
	_bags.clear()
	_dealt.clear()
	_open_pair = 0
	_pairs = 0
	_clock = 0.0
	_arrange_left_s = ARRANGE_S
	_joined = 0
