class_name FightRing
extends Node
## The bodies that wait round the player share a ring (game-design.md 8.6): each has a bearing of its own, spread evenly and
## slowly turning as a whole (the way round changes now and then), with about a third on a wider second ring, so that a group
## encircles. It also deals each body of a new fight its FightManner, from a shuffled bag per archetype.

const GROUP: StringName = &"fight_ring"
const SPIN_RAD_S: float = 0.28
const FLIP_MIN_S: float = 6.0
const FLIP_MAX_S: float = 11.0
const STALE_S: float = 0.4                  # a body that has not asked for its place this long has left the ring
const WIDE_FROM: int = 4                    # with this many places or more, every third is on the wider ring
const WIDE_M: float = 1.5
const PAIR_SIDE_RAD: float = 0.22
const SWAY_S: float = 2.4
const STREAM: StringName = &"ai_manner"

class Seat:
	var seen_s: float = 0.0
	var at: float = 0.0               # the bearing it has now
	var offset: float = 0.0           # its place in the ring
	var wide: bool = false
	var pair: int = 0                 # 0 = alone
	var phase: float = 0.0


var _clock: float = 0.0
var _base: float = 0.0
var _turn: float = 1.0
var _flip_left_s: float = FLIP_MIN_S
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
		return                      # nobody waits: nothing turns, and nothing is drawn from the stream
	_clock += delta
	_base += _turn * SPIN_RAD_S * delta
	_flip_left_s -= delta
	if _flip_left_s <= 0.0:
		_turn = -_turn
		_flip_left_s = Rng.stream(STREAM).randf_range(FLIP_MIN_S, FLIP_MAX_S)
	var stale: bool = false
	for id: int in _seats:
		if _clock - _seats[id].seen_s > STALE_S:
			stale = true
	if stale:
		for id: int in _seats.keys():
			if _clock - _seats[id].seen_s > STALE_S:
				_seats.erase(id)
		_arrange()


## The bearing (atan2(x, z) from the player) of the place of `a`, which stands at bearing `at` now.
func seat(a: CombatActor, at: float) -> float:
	var id: int = a.get_instance_id()
	var s: Seat = _seats.get(id)
	if s == null:
		s = Seat.new()
		s.pair = a.pair_key
		s.phase = fposmod(float(a.swing_id + _seats.size()) * 2.399, TAU)
		s.at = at
		s.seen_s = _clock
		_seats[id] = s
		_arrange()
	s.at = at
	s.seen_s = _clock
	return _base + s.offset


## How much farther out this body's place lies.
func wide_m(a: CombatActor) -> float:
	var s: Seat = _seats.get(a.get_instance_id())
	return WIDE_M if s != null and s.wide else 0.0


## -1..1, the sway of this body in and out.
func sway(a: CombatActor) -> float:
	var s: Seat = _seats.get(a.get_instance_id())
	return sin(_clock * TAU / SWAY_S + (s.phase if s != null else 0.0))


func seated() -> int:
	return _seats.size()


## Places spread evenly, given out in the order the bodies stand round the player now, so that nobody crosses another.
func _arrange() -> void:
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
		units.append([fposmod(s.at, TAU), [s]])
	if units.is_empty():
		return
	units.sort_custom(func(l: Array, r: Array) -> bool: return l[0] < r[0])
	var n: int = units.size()
	var mean: Vector2 = Vector2.ZERO
	for i: int in range(n):
		var bearing: float = units[i][0]
		mean += Vector2.from_angle(bearing - TAU * float(i) / float(n))
	_base = mean.angle()
	for i: int in range(n):
		var pair: Array = units[i][1]
		for k: int in range(pair.size()):
			var s: Seat = pair[k]
			s.offset = TAU * float(i) / float(n) + (0.0 if pair.size() < 2 else PAIR_SIDE_RAD * (2.0 * float(k) - 1.0))
			s.wide = n >= WIDE_FROM and i % 3 == 2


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
	_base = 0.0
	_turn = 1.0
	_clock = 0.0
	_flip_left_s = FLIP_MIN_S
