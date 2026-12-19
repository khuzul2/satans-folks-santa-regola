class_name AttackCoordinator
extends Node
## Attack tokens (game-design.md 8.6, architecture.md 6.1): at most 2 melee and 1 ranged attacker may strike the player
## at once; everybody else circles, threatens or waits. Actors ask `request()` before they start a windup and `release()`
## when the blow is over (or they die, flee or are staggered). A token nobody renews expires after `lease_s`, so a
## stuck brain cannot starve the rest. Waiting actors are served in the order they first asked, so nobody is starved.
## Ambush fodder (8.8) has its own pool, FODDER, of `fodder_max` (4) more melee tokens: it never takes one of the 2.

enum Kind { MELEE, RANGED, FODDER }

const GROUP: StringName = &"attack_coordinator"
const WAIT_TIMEOUT_S: float = 2.0       # somebody who stopped asking leaves the queue

@export var melee_max: int = 2
@export var ranged_max: int = 1
@export var fodder_max: int = 4
@export var lease_s: float = 5.0

var peak_melee: int = 0
var peak_ranged: int = 0
var peak_fodder: int = 0
var granted_total: int = 0

class Lease:
	var kind: Kind
	var expires: float


class Waiter:
	var seq: int
	var kind: Kind
	var last_ask: float


var _clock: float = 0.0
var _held: Dictionary[int, Lease] = {}           # instance id -> lease
var _waiting: Dictionary[int, Waiter] = {}       # instance id -> order of the first request, time of the last
var _seq: int = 0


## The coordinator of this tree; made (under the root) when there is none.
static func of(node: Node) -> AttackCoordinator:
	var tree: SceneTree = node.get_tree()
	var found: Node = tree.get_first_node_in_group(GROUP)
	if found != null:
		return found as AttackCoordinator
	var c: AttackCoordinator = AttackCoordinator.new()
	c.name = "AttackCoordinator"
	var ambush: AmbushTuning = AmbushTuning.load_default()
	if ambush != null:
		c.fodder_max = ambush.fodder_pool
	tree.root.add_child(c)
	return c


func _enter_tree() -> void:
	add_to_group(GROUP)


func _physics_process(delta: float) -> void:
	tick(delta)


func tick(delta: float) -> void:
	_clock += delta
	_purge()


func count(kind: Kind) -> int:
	_purge()
	var n: int = 0
	for id: int in _held:
		if _held[id].kind == kind:
			n += 1
	return n


func holds(who: Object) -> bool:
	var id: int = who.get_instance_id()
	return _held.has(id)


func capacity(kind: Kind) -> int:
	match kind:
		Kind.MELEE:
			return melee_max
		Kind.FODDER:
			return fodder_max
	return ranged_max


## True when `who` now holds a token of this kind. Asking again while holding renews the lease.
func request(who: Object, kind: Kind = Kind.MELEE) -> bool:
	var id: int = who.get_instance_id()
	_purge()
	if _held.has(id):
		_held[id].expires = _clock + lease_s
		return _held[id].kind == kind
	if not _waiting.has(id):
		var w: Waiter = Waiter.new()
		_seq += 1
		w.seq = _seq
		_waiting[id] = w
	_waiting[id].last_ask = _clock
	_waiting[id].kind = kind
	if count(kind) >= capacity(kind):
		return false
	# Served in order of arrival: somebody who has waited longer takes the free slot first.
	var mine: int = _waiting[id].seq
	var free_slots: int = capacity(kind) - count(kind)
	var ahead: int = 0
	for other: int in _waiting:
		if other != id and _waiting[other].kind == kind and _waiting[other].seq < mine and is_instance_valid(instance_from_id(other)):
			ahead += 1
	if ahead >= free_slots:
		return false
	var lease: Lease = Lease.new()
	lease.kind = kind
	lease.expires = _clock + lease_s
	_held[id] = lease
	_waiting.erase(id)
	granted_total += 1
	peak_melee = maxi(peak_melee, count(Kind.MELEE))
	peak_ranged = maxi(peak_ranged, count(Kind.RANGED))
	peak_fodder = maxi(peak_fodder, count(Kind.FODDER))
	return true


func release(who: Object) -> void:
	var id: int = who.get_instance_id()
	_held.erase(id)
	_waiting.erase(id)


## An actor that stops wanting to attack (flees, dies, loses the target) leaves the queue too.
func forget(who: Object) -> void:
	release(who)


func reset() -> void:
	_held.clear()
	_waiting.clear()
	peak_melee = 0
	peak_ranged = 0
	peak_fodder = 0
	granted_total = 0


func _purge() -> void:
	var gone: Array[int] = []
	for id: int in _held:
		if _held[id].expires < _clock or not is_instance_valid(instance_from_id(id)):
			gone.append(id)
	for id: int in gone:
		_held.erase(id)
	var stale: Array[int] = []
	for id: int in _waiting:
		if not is_instance_valid(instance_from_id(id)) or _clock - _waiting[id].last_ask > WAIT_TIMEOUT_S:
			stale.append(id)
	for id: int in stale:
		_waiting.erase(id)
