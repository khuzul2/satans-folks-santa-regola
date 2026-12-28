class_name VillageLight
extends RefCounted
## The light level of the village (studio/village/plan-66.md part A, architecture.md 7): a calm person who is not near, not looked at along
## the weapon and at no door has their own physics tick asleep, and this moves them along their route, sets them on the ground, poses them a
## few times a second (less the farther, least out of view) and lets them see and hear in turns. Full again in the same tick for a blow, a
## noise or a death near, a reaction, a door, a fight or the player. The limit of full bodies counts every actor: villagers give way to others.
## A blow, a fight, a door, a bench and the player's aim are never refused; who only minds something (flees, cowers, stares, listens) or
## stands near is full as far as the limit reaches, the nearest first. The others mind it light: their brain ticks a few times a second and
## the body is moved over the ground, clear of walls, with the clip the brain plays.
## VillageDirector calls `begin_tick` once and `step` for every body.

const NEAR_IN_M: float = 5.0              # the player this near: full...
const NEAR_OUT_M: float = 6.5            # ...until this far (hysteresis)
const AIM_IN_M: float = 0.9               # the middle of the view passes this near their chest: full (their hit zones exact)...
const AIM_OUT_M: float = 1.5              # ...until this far off it
const AIM_REACH_M: float = 45.0
const HOSTILE_M: float = 16.0             # an enemy this near: full
const LOUD_NOISE_M: float = 9.0           # a noise that carries this far (a blow landing) wakes who is within it...
const NOISE_SLACK_M: float = 2.0          # ...and this much over
const DEED_M: float = 40.0                # a death this near: full at once
const HOLD_S: float = 2.0                 # full for at least this long after a reason
const HEARD_S: float = 3.0
const RANK_EVERY: int = 12
const LOOK_EVERY: int = 3                 # what only changes slowly (doors, enemies about, the bench) is asked in turns
const DOOR_EVERY: int = 6
const DOOR_CELL_M: float = 4.0
const DOOR_NEAR_M: float = 3.0            # of the end of a way into a house, or of a moving leaf
const DOOR_AHEAD_M: float = 2.5
const OFF_ROUTE_M: float = 0.5            # light only on the way or on the spot: farther off, the full body walks there with its collisions
const AT_SPOT_M: float = 0.45
const LAG_M: float = 0.35                 # a full body on its way is about this far behind the rule: a light one walks as far behind
const CLEAR_R_M: float = 0.24             # something solid this near the way just ahead: the full body slides round it
const CLEAR_LOW_M: float = 0.3            # ...from this high (a bench is 0.45: nobody steps over it)...
const CLEAR_TOP_M: float = 1.45           # ...to this high
const CLEAR_AHEAD_M: float = 0.35
const CLEAR_EVERY: int = 4
const BLOCKED_HOLD_S: float = 3.0
const SENSE_EVERY: int = 15               # 4 Hz
const POSE_M: Array[float] = [14.0, 25.0, 45.0]     # nearer than these: ...
const POSE_TICKS: Array[int] = [2, 4, 6, 12, 30]   # ...posed this often (30, 15, 10 Hz), farther 5 Hz, out of view 2 Hz
const MOVE_FAR_M: float = 40.0
const MOVE_TICKS: Array[int] = [1, 2, 6]           # near, far, out of view
const CELL_M: float = 1.5
const ROOM_M: float = 0.95                # two walkers give each other this much (and so stay 0.7 m apart, centre to centre)
const ASIDE_MAX_M: float = 0.7
const ASIDE_BACK_MPS: float = 0.35
const PUSH_MPS_PER_M: float = 2.5
const BEHIND_M: float = 0.75              # nearer than this behind one who goes the same way (a doorway has no room to step aside in)...
const BEHIND_SHARE: float = 0.45          # ...they walk this much slower until there is room
const JOIN_M: float = 0.1                 # farther than a step and this from where they should be, they walk there
const SHORTCUT_M: float = 4.5             # ...straight to a point of their way no farther than this
const SIDE_ROOM_M: float = 0.3            # a body's width is left to the wall beside the way
const FLOOR_UP_M: float = 0.7
const FLOOR_DOWN_M: float = 0.9
const WALK_MPS: float = 0.25              # slower than this is standing
const MIND_TICKS: int = 3                 # a light one who minds something or is off their way: thought and moved this often
const LAST_STEPS_M: float = 4.0           # this near their spot the full body does the rest
const NEAREST_STEP_M: float = 0.5
const MIND_FULL: int = 4                  # of those who only mind something, away from the player and any enemy, this many are full
const HELD_M: float = 3.0                 # who is full already keeps their place against somebody this much nearer
const MARE_POINTS: Array[float] = [0.0, 0.5, 1.0]    # where along the carter's mare room is made for her
const TURNS_DEG: Array[float] = [0.0, 50.0, -50.0, 100.0, -100.0]

enum Need { NONE, WISH, MUST }

var director: VillageDirector
var enabled: bool = true

var _tick: int = 0
var _delta: float = 1.0 / 60.0
var _hostiles: PackedVector3Array = PackedVector3Array()
var _other_full: int = 0                           # full bodies the limit cannot send to sleep: other actors, the bound
var _full_now: int = 0                             # all full bodies at the start of the tick
var _promised: int = 0                             # light ones the ranking has given a place: they wake within this tick
var _minding_full: int = 0                         # how many of `_ranked` are there for what they mind alone
var _ranked: Dictionary[StringName, bool] = {}     # who may be full for being near or threatened (nearest first, to the limit)
var _grid: Dictionary[Vector2i, PackedVector3Array] = {}
var _going: Dictionary[Vector2i, PackedVector3Array] = {}    # how each of `_grid` moves, in the same order
var _close_behind: bool = false                    # what `_push_from_others` found last: one ahead, close, going the same way
var _eye: Vector3 = Vector3.INF
var _look: Vector3 = Vector3.ZERO
var _fear_m: float = 0.0
var _floor_query: PhysicsRayQueryParameters3D
var _clear_query: PhysicsShapeQueryParameters3D
var _doors: Dictionary[Vector2i, Array] = {}       # the valley's doors by the ground their hinge stands on
var _doors_known: int = -1


func _init(p_director: VillageDirector) -> void:
	director = p_director
	var tuning: VillageTuning = load(VillageTuning.PATH) as VillageTuning
	_fear_m = tuning.fear_sight_m
	_floor_query = PhysicsRayQueryParameters3D.new()
	_floor_query.collision_mask = Layers.WORLD
	var shape: CapsuleShape3D = CapsuleShape3D.new()
	shape.radius = CLEAR_R_M
	shape.height = CLEAR_TOP_M - CLEAR_LOW_M
	_clear_query = PhysicsShapeQueryParameters3D.new()
	_clear_query.shape = shape
	_clear_query.collision_mask = Layers.WORLD | Layers.DOOR | Layers.PIT


func begin_tick(delta: float, tick: int, people: Array[VillageDirector.Person]) -> void:
	_delta = delta
	_tick = tick
	if not enabled:
		return
	var cam: Camera3D = director.get_viewport().get_camera_3d()
	_eye = cam.global_position if cam != null else Vector3.INF
	_look = -cam.global_transform.basis.z if cam != null else Vector3.ZERO
	_hostiles.clear()
	_other_full = 0
	_full_now = 0
	for n: Node in director.get_tree().get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = n as CombatActor
		if a.is_dead():
			continue
		if a.is_in_group(GroupNames.HOSTILE):
			_hostiles.append(a.global_position)
		if not a.civil or a.get_parent() != director:
			_other_full += 1
			_full_now += 1
	for p: VillageDirector.Person in people:
		if not p.dead and is_instance_valid(p.body):
			_full_now += 0 if p.light else 1
			_other_full += 1 if p.bound else 0
	if director._doors.size() != _doors_known or tick % 120 == 0:
		_map_doors()
	_grid.clear()
	_going.clear()
	for p: VillageDirector.Person in people:
		if not p.dead and is_instance_valid(p.body):
			_put(p.body.global_position, p.body.velocity)
	if director.mare != null and director.mare.shown:
		for share: float in MARE_POINTS:
			_put(director.mare.spine_point(share), Vector3.ZERO)
	if director.player != null:
		_put(director.player.global_position, Vector3.ZERO)
	if tick % RANK_EVERY == 0:
		_rank(people)
	# places given are taken: else a hold or the aim of somebody stepped earlier takes one of them too, and both are full
	_promised = 0
	for p: VillageDirector.Person in people:
		if p.light and not p.dead and is_instance_valid(p.body) and _ranked.has(p.id):
			_promised += 1


## Of those who may wish to be full (near the player or an enemy, or minding something), the nearest, as many as the limit has left.
func _rank(people: Array[VillageDirector.Person]) -> void:
	_ranked.clear()
	_minding_full = 0
	if director.player == null:
		return
	var near: Array[Vector2] = []
	var from: Vector3 = director.player.global_position
	for i: int in range(people.size()):
		var p: VillageDirector.Person = people[i]
		if not p.dead and not p.bound and is_instance_valid(p.body):
			var d: float = _flat(from, p.body.global_position)
			var close: bool = d < NEAR_OUT_M or _threatened(p.body.global_position)
			if close or p.wishes:
				near.append(Vector2(d - (1000.0 if close else -HELD_M) - (0.0 if p.light else HELD_M), i))
	near.sort()
	for entry: Vector2 in near:
		var p: VillageDirector.Person = people[int(entry.y)]
		_take_place(p, entry.x < 0.0)


## A full body for somebody who wishes for one, if there is one left: `close` to the player or an enemy, else only minding something.
func _take_place(p: VillageDirector.Person, close: bool) -> void:
	if _ranked.size() >= director.full_limit - _other_full or (not close and _minding_full >= MIND_FULL):
		return
	_ranked[p.id] = true
	_minding_full += 0 if close else 1
	_promised += 1 if p.light else 0


## Full bodies there are, and places given to light ones who have yet to wake.
func _taken() -> int:
	return _full_now + _promised


## True when this person is light now and has been seen to: the director has nothing more to do with the body this tick.
func step(p: VillageDirector.Person, index: int) -> bool:
	if not enabled:
		return false
	var full: bool = _wants_full(p, index)
	if full:
		if p.light:
			wake(p)
		return false
	if p.light and p.free and _taken() < director.full_limit and (_tick + index) % DOOR_EVERY == 0 \
			and not (p.wishes or p.brain.provoked or p.brain.routine_paused):
		wake(p)                                   # calm and off their way: there is room to walk back with their collisions
		return false
	if not p.light and not _sleep(p):
		return false
	_run(p, index)
	return p.light


# --- which level -------------------------------------------------------------------------------------------------------

func _wants_full(p: VillageDirector.Person, index: int) -> bool:
	var a: CombatActor = p.body
	var need: Need = _need(p, a, p.brain, index)
	p.bound = need == Need.MUST
	p.wishes = need == Need.WISH
	if p.bound:
		p.full_until = _tick + int(HOLD_S / _delta)
		return true
	# a hold (a blow or a noise a moment ago, a body just made) and the aim give way when the limit is full: only MUST does not
	var room: bool = _ranked.has(p.id) or _taken() + (1 if p.light else 0) <= director.full_limit
	if _tick < p.full_until and room:
		return true
	if _eye != Vector3.INF:
		var to: Vector3 = a.global_position + Vector3.UP * 1.2 - _eye
		var along: float = to.dot(_look)
		p.aimed = along > 0.0 and along < AIM_REACH_M and (to - _look * along).length() < (AIM_OUT_M if p.aimed else AIM_IN_M)
		if p.aimed and room:
			return true
	var player: Node3D = director.player
	if player == null:
		return p.wishes
	p.near = _flat(player.global_position, a.global_position) < (NEAR_OUT_M if p.near else NEAR_IN_M)
	var close: bool = p.near or _threatened(a.global_position)
	if p.wishes or close:
		# a place is free: at once, not at the next ranking. For a light one only while there is a body free too: holds
		# given this tick are not taken back from those already stepped, so the two would both be full
		if not _ranked.has(p.id) and (not p.light or _taken() < director.full_limit):
			_take_place(p, close)
		return _ranked.has(p.id)
	return false


## What the person is about, apart from being near: MUST never gives way to the limit, WISH does.
func _need(p: VillageDirector.Person, a: CombatActor, brain: VillagerBrain, index: int) -> Need:
	if brain.talking:
		return Need.MUST
	if not p.placed or p.phase != VillageDirector.Phase.OUT or p.broke_off != &"" or p.gate != &"" or p.seat >= 0 or p.away:
		return Need.MUST
	if a.body != CombatActor.Body.LIVE or a.bleed_left_s > 0.0 or a.blocking or a.animator == null:
		return Need.MUST
	var mood: VillageMood = brain.mood as VillageMood
	if mood != null and mood.is_fighting():
		return Need.MUST
	if brain.provoked and brain.state != Brain.S.FLEE and brain.state != Brain.S.COWER and brain.state != Brain.S.IDLE:
		return Need.MUST                          # fighting, struck, down
	if not p.light or (_tick + index) % LOOK_EVERY == 0:
		p.slow_reason = _slow_reason(p, a, index)
	if p.slow_reason:
		return Need.MUST
	return Need.WISH if _minds(p) else Need.NONE


## A reaction, something heard or seen, or somebody about who was seen to kill.
func _minds(p: VillageDirector.Person) -> bool:
	var a: CombatActor = p.body
	var brain: VillagerBrain = p.brain
	var senses: Perception = a.perception
	if brain.provoked or brain.routine_paused or senses.suspicion > 0.0 or senses.heard_recently_s < HEARD_S:
		return true
	if senses.sees_target and Soul.status() < 0:
		return true
	var mood: VillageMood = brain.mood as VillageMood
	if mood == null:
		return false
	return mood.reaction != VillageRules.Reaction.NONE \
			or director.player != null and mood.remembers() and _flat(director.player.global_position, a.global_position) < _fear_m


## What needs the whole body where the person is: a bench, a door, the last steps to their spot.
func _slow_reason(p: VillageDirector.Person, a: CombatActor, index: int) -> bool:
	var at: Vector3 = a.global_position
	if director._wants_seat(p):
		return true
	var place: PlaceDef = director._places.get(p.slot.to_place)
	if place == null:
		return true
	var standing: bool = p.slot.from_place == p.slot.to_place
	if place.indoors:
		if standing and _flat(at, place.outside) < DOOR_NEAR_M + 1.0:
			return true
		if not standing and p.walked_m >= p.in_m - DOOR_NEAR_M and _flat(at, place.outside) < DOOR_NEAR_M * 2.0:
			return true
	elif p.walked_m >= p.in_m - 0.01 and not (p.brain.provoked or p.brain.routine_paused):
		var off: float = _flat(at, director._spot(p, place))
		if off > AT_SPOT_M and off < LAST_STEPS_M:
			return true                           # the last steps, between benches and stalls, are the full body's
	@warning_ignore("integer_division")
	if not p.light or (_tick + index) / LOOK_EVERY % (DOOR_EVERY / LOOK_EVERY) == 0:
		p.door_near = _door_near(p, a)
	return p.door_near


func _threatened(at: Vector3) -> bool:
	for hostile: Vector3 in _hostiles:
		if _flat(hostile, at) < HOSTILE_M:
			return true
	return false


func _map_doors() -> void:
	_doors.clear()
	_doors_known = director._doors.size()
	for id: StringName in director._doors:
		var door: Door = director._doors[id]
		var cell: Vector2i = Vector2i(floori(door.global_position.x / DOOR_CELL_M), floori(door.global_position.z / DOOR_CELL_M))
		var there: Array = _doors.get(cell, [])
		there.append(door)
		_doors[cell] = there


## A shut door across the way ahead (the full body opens it), or a leaf on the move close by.
func _door_near(p: VillageDirector.Person, a: CombatActor) -> bool:
	var at: Vector3 = a.global_position
	var from: Vector2 = Vector2(at.x, at.z)
	var next: Vector3 = ScheduleRules.point_along(p.way, p.walked_m + DOOR_AHEAD_M) if p.walked_m < p.in_m - 0.01 else at
	var cell: Vector2i = Vector2i(floori(at.x / DOOR_CELL_M), floori(at.z / DOOR_CELL_M))
	var near: Array = []
	for x: int in range(cell.x - 1, cell.x + 2):
		for z: int in range(cell.y - 1, cell.y + 2):
			var there: Array = _doors.get(Vector2i(x, z), [])
			near.append_array(there)
	for door: Door in near:
		var hinge: Vector3 = door.global_position
		if absf(hinge.y - at.y) > 1.5 or door.state() == Enums.DoorState.BROKEN:
			continue
		if not door.is_settled():
			if _flat(hinge, at) < DOOR_NEAR_M:
				return true
		elif not door.locked and not door.is_open():
			var tip: Vector3 = door.global_transform * Vector3(director._width(door), 0.0, 0.0)
			if Geometry2D.segment_intersects_segment(from, Vector2(next.x, next.z), Vector2(hinge.x, hinge.z), Vector2(tip.x, tip.z)) != null:
				return true
	return false


# --- the change --------------------------------------------------------------------------------------------------------

## Puts the body to sleep where it is. False while it cannot (in the air), or while somebody off their way or minding something can
## still be a full one.
func _sleep(p: VillageDirector.Person) -> bool:
	var a: CombatActor = p.body
	if not a.is_on_floor():
		return false
	var at: Vector3 = a.global_position
	p.aside = Vector3.ZERO
	p.behind = false
	p.free = p.brain.provoked or p.brain.routine_paused
	if not p.free and p.walked_m < p.in_m - 0.01:
		# the point of the way the body is at: a little behind the point it was walking to
		var best_m: float = p.walked_m
		var best: float = INF
		for k: int in range(18):
			var m: float = maxf(p.walked_m - 0.1 * float(k), 0.0)
			var d: float = _flat(at, ScheduleRules.point_along(p.way, m))
			if d < best:
				best = d
				best_m = m
		if best > OFF_ROUTE_M or not _clear(a, _ahead(p, best_m, at - ScheduleRules.point_along(p.way, best_m), at.y)):
			p.free = true
		else:
			p.walked_m = best_m
			p.aside = at - ScheduleRules.point_along(p.way, best_m)
			p.aside.y = 0.0
	elif not p.free:
		var place: PlaceDef = director._places.get(p.slot.to_place)
		p.free = place == null or _flat(at, _back_to(p, place)) > AT_SPOT_M
	if p.free and _taken() <= director.full_limit and _tick >= p.full_until and not p.wishes:
		return false                              # room for a full body: it walks back with its collisions
	if not p.light:
		_full_now -= 1
	p.light = true
	p.slept_tick = _tick
	p.move_s = 0.0
	p.pose_s = 0.0
	p.sense_s = 0.0
	p.brain.goal = Vector3.INF
	a.set_physics_process(false)
	for zone: HitZone in a.zones:
		zone.get_parent().set_physics_process(false)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	a.light_wake = stirred.bind(p)
	return true


## The full body again, from where and how it is drawn now.
func wake(p: VillageDirector.Person) -> void:
	if not p.light:
		return
	p.light = false
	_full_now += 1
	_promised -= 1 if _ranked.has(p.id) else 0
	var a: CombatActor = p.body
	a.light_wake = Callable()
	_pass_the_sleep(a, float(_tick - p.slept_tick) * _delta)
	if not p.free and p.walked_m < p.in_m - 0.01:
		p.walked_m = minf(p.walked_m + LAG_M, maxf(p.walked_m, _due_now(p)))   # the point it walks to, ahead of where it is
	_pose(p)
	a.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_IDLE
	p.frozen_s = 0.0
	a.set_physics_process(true)
	for zone: HitZone in a.zones:
		var mount: ZoneMount = zone.get_parent() as ZoneMount
		mount.set_physics_process(true)
		mount.sync_zone()


## What the body's own tick would have counted on while it slept.
func _pass_the_sleep(a: CombatActor, slept_s: float) -> void:
	a.poise = CombatRules.poise_regen(a.poise, a.poise_max, slept_s, a.rules)
	a.block_age_s += slept_s
	a.last_hit_age_s += slept_s


## Something is being done to the body (a blow, a shove, fire, death): full before it lands.
func stirred(p: VillageDirector.Person) -> void:
	p.full_until = _tick + int(HOLD_S / _delta)
	wake(p)


## A noise of the player or of a fight: who could mind it hears it with the whole body.
func heard(at: Vector3, radius: float, people: Array[VillageDirector.Person]) -> void:
	if radius < LOUD_NOISE_M:
		return
	for p: VillageDirector.Person in people:
		if p.light and is_instance_valid(p.body) and p.body.global_position.distance_to(at) <= radius + NOISE_SLACK_M:
			_rouse(p)


func died(at: Vector3, people: Array[VillageDirector.Person]) -> void:
	for p: VillageDirector.Person in people:
		if p.light and is_instance_valid(p.body) and p.body.global_position.distance_to(at) <= DEED_M:
			_rouse(p)


## A noise or a death near: full at once while the limit has room; else they mind it light (the ranking takes the nearest).
func _rouse(p: VillageDirector.Person) -> void:
	if _taken() < director.full_limit:
		stirred(p)


# --- the light body ----------------------------------------------------------------------------------------------------

func _run(p: VillageDirector.Person, index: int) -> void:
	var a: CombatActor = p.body
	p.move_s += _delta
	p.pose_s += _delta
	p.sense_s += _delta
	var at: Vector3 = a.global_position
	var far: float = 0.0 if director.player == null else _flat(director.player.global_position, at)
	if (_tick + index) % DOOR_EVERY == 0:
		p.hidden = director.unseen(at)
	if p.brain.provoked or p.brain.routine_paused:
		p.free = true
	if p.free:
		_run_free(p, index)
		if not p.light:
			return
	else:
		_run_route(p, index, far)
		if not p.light:
			return
	var band: int = 4 if p.hidden else (0 if far < POSE_M[0] else (1 if far < POSE_M[1] else (2 if far < POSE_M[2] else 3)))
	if (_tick + index) % POSE_TICKS[band] == 0:
		_pose(p)
		for zone: HitZone in a.zones:
			(zone.get_parent() as ZoneMount).sync_zone()
		director._lantern(p)
	if (_tick + index) % SENSE_EVERY == 0:
		a.perception.tick(p.sense_s, a.target())
		var mood: VillageMood = p.brain.mood as VillageMood
		if mood != null and not p.brain.provoked and not p.brain.routine_paused:
			if _minds(p):
				mood.tick(p.sense_s)             # light or not, they make up their mind (and a reaction takes the body)
			else:
				mood._pass_time(p.sense_s)
		p.sense_s = 0.0


## On the way as the rule has it.
func _run_route(p: VillageDirector.Person, index: int, far: float) -> void:
	var a: CombatActor = p.body
	var at: Vector3 = a.global_position
	var move_every: int = MOVE_TICKS[2] if p.hidden else (MOVE_TICKS[1] if far > MOVE_FAR_M else MOVE_TICKS[0])
	if (_tick + index) % CLEAR_EVERY == 0 and p.walked_m < p.in_m - 0.01 and not _clear(a, _ahead(p, p.walked_m, p.aside, at.y)):
		if _taken() < director.full_limit:
			p.full_until = _tick + int(BLOCKED_HOLD_S / _delta)
			wake(p)
		else:
			p.free = true                         # no full body left for it: round by the navigation mesh
		return
	if (_tick + index) % move_every == 0:
		_move(p, a, p.move_s)
		p.move_s = 0.0


## Minding something, or off their way: the brain says where to (as for a full body), and the body is moved over the ground.
func _run_free(p: VillageDirector.Person, index: int) -> void:
	if (_tick + index) % (MIND_TICKS * (2 if p.hidden else 1)) != 0:
		return
	var a: CombatActor = p.body
	var brain: VillagerBrain = p.brain
	var dt: float = p.move_s
	p.move_s = 0.0
	a._wish = Vector3.ZERO
	if brain.provoked or brain.routine_paused:
		brain.tick(dt)
	else:
		_head_back(p, dt)
	_step_free(p, a, a._wish, dt)


## Calm again: by the navigation mesh to the way, the doorstep or the spot; there they are light as anybody.
func _head_back(p: VillageDirector.Person, dt: float) -> void:
	var a: CombatActor = p.body
	var at: Vector3 = a.global_position
	var place: PlaceDef = director._places.get(p.slot.to_place)
	if place == null:
		p.free = false
		return
	if p.walked_m < p.in_m - 0.01:
		p.walked_m = _nearest_m(p, at)
	var to: Vector3 = _back_to(p, place)
	if _flat(at, to) <= (OFF_ROUTE_M if p.walked_m < p.in_m - 0.01 else AT_SPOT_M):
		if p.walked_m < p.in_m - 0.01:
			p.aside = at - to
			p.aside.y = 0.0
		p.free = false                            # from here _move goes on, and catches up
		return
	a.go_to(to, p.speed * VillageDirector.CATCH_UP_MAX)
	a.turn_toward(a.global_position + a._wish, dt)


## The metres of the way nearest to `at`, from where they were on to its end: nobody walks back for a point behind them.
func _nearest_m(p: VillageDirector.Person, at: Vector3) -> float:
	var best_m: float = p.walked_m
	var best: float = _flat(at, ScheduleRules.point_along(p.way, best_m))
	var m: float = p.walked_m + NEAREST_STEP_M
	while m <= p.in_m:
		var d: float = _flat(at, ScheduleRules.point_along(p.way, m))
		if d < best:
			best = d
			best_m = m
		m += NEAREST_STEP_M
	return best_m


func _back_to(p: VillageDirector.Person, place: PlaceDef) -> Vector3:
	if p.walked_m < p.in_m - 0.01:
		return ScheduleRules.point_along(p.way, p.walked_m)
	return place.outside if place.indoors else director._spot(p, place)


## One step of `wish` metres a second over `dt`, round what is solid (or not at all), giving the others room.
func _step_free(p: VillageDirector.Person, a: CombatActor, wish: Vector3, dt: float) -> void:
	var at: Vector3 = a.global_position
	var push: Vector3 = _push_from_others(at, Vector3.ZERO) * PUSH_MPS_PER_M
	a.velocity = Vector3.ZERO
	if wish.length_squared() < 0.01 and push.length_squared() < 0.01:
		return
	for turn: float in TURNS_DEG:
		var step: Vector3 = (wish.rotated(Vector3.UP, deg_to_rad(turn)) + push) * dt
		step.y = 0.0
		var to: Vector3 = at + step
		if not _clear(a, to + step.normalized() * CLEAR_R_M * 0.5):
			continue
		var floor_y: float = _floor_under(a, to)
		if is_nan(floor_y):
			continue
		a.velocity = step / dt
		a.global_position = Vector3(to.x, floor_y, to.z)
		a._last_floor = a.global_position
		return


## The ground under `to` within a step of where the body is, else NAN.
func _floor_under(a: CombatActor, to: Vector3) -> float:
	var y: float = a.global_position.y
	_floor_query.from = Vector3(to.x, y + FLOOR_UP_M, to.z)
	_floor_query.to = Vector3(to.x, y - FLOOR_DOWN_M, to.z)
	var hit: Dictionary = a.get_world_3d().direct_space_state.intersect_ray(_floor_query)
	if hit.is_empty():
		return NAN
	var point: Vector3 = hit["position"]
	return point.y


## Where the body will be a few steps on.
func _ahead(p: VillageDirector.Person, along_m: float, aside: Vector3, height: float) -> Vector3:
	var to: Vector3 = ScheduleRules.point_along(p.way, along_m + CLEAR_AHEAD_M) + aside
	return Vector3(to.x, height, to.z)


func _clear(a: CombatActor, at: Vector3) -> bool:
	_clear_query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * (CLEAR_LOW_M + CLEAR_TOP_M) * 0.5)
	return a.get_world_3d().direct_space_state.intersect_shape(_clear_query, 1).is_empty()


## The animation up to now: the walk at the body's speed, or the activity of the place.
func _pose(p: VillageDirector.Person) -> void:
	var a: CombatActor = p.body
	var dt: float = p.pose_s
	p.pose_s = 0.0
	if not (p.brain.provoked or p.brain.routine_paused):      # else the clip is the one their brain plays
		if a.horizontal_speed() > WALK_MPS:
			a.play_locomotion()
		else:
			p.brain._activity(dt)
	a.animator.tick(dt)
	a.animator.tree.advance(dt)


func _move(p: VillageDirector.Person, a: CombatActor, dt: float) -> void:
	var brain: VillagerBrain = p.brain
	var walking: bool = p.slot.from_place != p.slot.to_place
	var place: PlaceDef = director._places.get(p.slot.to_place)
	var at: Vector3 = a.global_position
	var to: Vector3 = at
	var yaw: float = INF
	var most: float = p.pace * VillageDirector.CATCH_UP_MAX
	if p.walked_m < p.in_m - 0.01:
		var due: float = _due_now(p)
		var speed: float = p.pace * clampf(1.0 + (due - p.walked_m - VillageDirector.CARROT_M) * VillageDirector.CATCH_UP_PER_M, 1.0,
				VillageDirector.CATCH_UP_MAX)
		if p.child:
			speed = director.children.calm_speed(p, speed, due - p.walked_m)       # as a full body's
			most = director.children.calm_speed(p, most, due - p.walked_m)
		speed *= BEHIND_SHARE if p.behind else 1.0
		var before: float = p.walked_m                              # it trails the rule by the carrot's lead, as a full body does
		var limit: float = due if due >= p.in_m - 0.01 else due - LAG_M
		p.walked_m = minf(p.walked_m + speed * dt, maxf(limit, p.walked_m))
		if p.walked_m >= p.in_m - 0.05:
			p.walked_m = p.in_m
		to = ScheduleRules.point_along(p.way, p.walked_m)
		if _flat(at, to + p.aside) > speed * dt + JOIN_M:
			# off the point of the way (a way starts at the middle of the place, one stands beside it): walked to, never jumped to
			# ...straight to the farthest point of the way (as far as the rule has come) that nothing stands before: no walking
			# back to the middle of the place only to set out from it
			p.walked_m = before
			while p.walked_m + NEAREST_STEP_M <= limit and _straight(a, at, ScheduleRules.point_along(p.way, p.walked_m + NEAREST_STEP_M) + p.aside):
				p.walked_m += NEAREST_STEP_M
			to = ScheduleRules.point_along(p.way, p.walked_m) + p.aside
			var step: Vector3 = Vector3(to.x - at.x, 0.0, to.z - at.z).limit_length(speed * dt)
			_give_room(p, at, step, ScheduleRules.point_along(p.way, p.walked_m), dt)
			to = at + step
			yaw = atan2(-step.x, -step.z)
		else:
			if p.walked_m > before:
				_give_room(p, at, to - ScheduleRules.point_along(p.way, before), to, dt)
				yaw = atan2(at.x - to.x - p.aside.x, at.z - to.z - p.aside.z)
			to += p.aside
		if p.aside != Vector3.ZERO and not _clear(a, Vector3(to.x, at.y, to.z)):
			# a wall or a bench beside the way where the last step had none: back to the way first, then on
			p.walked_m = before
			p.aside = p.aside.move_toward(Vector3.ZERO, p.pace * dt)
			var back: Vector3 = ScheduleRules.point_along(p.way, before) + p.aside - at
			to = at + Vector3(back.x, 0.0, back.z).limit_length(p.pace * dt)
		brain.acts = []
	elif not walking and place.indoors and _flat(at, place.outside) > VillageDirector.AT_M * 2.0:
		p.free = true                               # sent home from where they stand (no way there): by the navigation mesh
		return
	elif not place.indoors:
		if walking:
			brain.acts = []
		else:
			brain.acts = director._acts(p, place, walking)
			yaw = director._face(p, place, at)
	if p.errand != null and p.walked_m >= p.in_m - 0.01 and p.phase == VillageDirector.Phase.OUT:
		# come to where one was called: the last of the step aside is taken back, onto the very spot
		var spot: Vector3 = director._places[p.errand.to_place].position
		var rest: Vector3 = Vector3(spot.x - at.x, 0.0, spot.z - at.z)
		if rest.length() <= VillageDirector.ERRAND_AT_M:
			to = at + rest.limit_length(p.pace * dt)
	var moved: Vector3 = Vector3(to.x - at.x, 0.0, to.z - at.z).limit_length(p.pace * VillageDirector.CATCH_UP_MAX * dt + JOIN_M)     # never a jump
	to = Vector3(at.x + moved.x, to.y, at.z + moved.z)
	# the way it goes, not the few centimetres it is set right by: a full body would go on at that speed, sliding
	a.velocity = (moved / dt).limit_length(most)
	if moved.length_squared() > 0.000001:
		_floor_query.from = Vector3(to.x, at.y + FLOOR_UP_M, to.z)
		_floor_query.to = Vector3(to.x, at.y - FLOOR_DOWN_M, to.z)
		var hit: Dictionary = a.get_world_3d().direct_space_state.intersect_ray(_floor_query)
		var floor_y: float = to.y
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			floor_y = point.y
		a.global_position = Vector3(to.x, floor_y, to.z)
		a._last_floor = a.global_position
	if yaw != INF and absf(angle_difference(a.rotation.y, yaw)) > 0.02:
		a.rotation.y = rotate_toward(a.rotation.y, yaw, deg_to_rad(a.archetype.turn_rate_deg) * 0.5 * dt)


## Nothing solid on the straight line to `to`, which is not far.
func _straight(a: CombatActor, from: Vector3, to: Vector3) -> bool:
	var line: Vector3 = Vector3(to.x - from.x, 0.0, to.z - from.z)
	if line.length() > SHORTCUT_M:
		return false
	var steps: int = ceili(line.length() / CLEAR_R_M)
	for i: int in range(1, steps + 1):
		if not _clear(a, from + line * (float(i) / float(steps))):
			return false
	return true


## The rule's metres along the way now: the day is read only every few ticks for a light one.
func _due_now(p: VillageDirector.Person) -> float:
	var due: float = director._due_m(p)
	if p.slot.from_place == p.slot.to_place:
		return due
	return minf(due + p.pace * float(_tick - p.read_tick) * _delta, maxf(p.out_m, p.in_m))


## Walkers step aside from whoever is near (to their own right from who comes the other way) and drift back to the way.
func _give_room(p: VillageDirector.Person, at: Vector3, ahead: Vector3, on_way: Vector3, dt: float) -> void:
	var forward: Vector3 = Vector3(ahead.x, 0.0, ahead.z).normalized()
	var push: Vector3 = _push_from_others(at, forward)
	p.behind = _close_behind
	var aside: Vector3 = p.aside.move_toward(Vector3.ZERO, ASIDE_BACK_MPS * dt)
	if push != Vector3.ZERO:
		var wider: Vector3 = (aside + push * PUSH_MPS_PER_M * dt).limit_length(ASIDE_MAX_M)
		var wall: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(on_way + Vector3.UP * 0.5,
				on_way + wider.normalized() * (wider.length() + SIDE_ROOM_M) + Vector3.UP * 0.5, Layers.WORLD | Layers.DOOR | Layers.PIT)
		if p.body.get_world_3d().direct_space_state.intersect_ray(wall).is_empty() and _clear(p.body, on_way + wider):
			aside = wider
	p.aside = aside


## Metres of room wanted from whoever is within ROOM_M; walking (`forward`), one passes whoever comes on the right. Also finds out
## whether one going the same way is close ahead (`_close_behind`): of two side by side only the one farther back.
func _push_from_others(at: Vector3, forward: Vector3) -> Vector3:
	var right: Vector3 = Vector3(-forward.z, 0.0, forward.x)
	var push: Vector3 = Vector3.ZERO
	_close_behind = false
	var cell: Vector2i = _cell(at)
	for x: int in range(cell.x - 1, cell.x + 2):
		for z: int in range(cell.y - 1, cell.y + 2):
			var there: PackedVector3Array = _grid.get(Vector2i(x, z), PackedVector3Array())
			for i: int in range(there.size()):
				var away: Vector3 = at - there[i]
				away.y = 0.0
				var d: float = away.length()
				if d < 0.001 or d >= ROOM_M:           # itself (not moved since the grid was filled), or far enough
					continue
				push += away / d * (ROOM_M - d)
				if away.dot(forward) < 0.0:
					push += right * (ROOM_M - d)
				var going: Vector3 = _going[Vector2i(x, z)][i]
				# measured along the middle of both ways, so that where two ways part or cross never both wait
				if d < BEHIND_M and going.dot(forward) > WALK_MPS and away.dot(forward + going.normalized()) < 0.0:
					_close_behind = true
	return push


func _put(at: Vector3, going: Vector3) -> void:
	var cell: Vector2i = _cell(at)
	var there: PackedVector3Array = _grid.get(cell, PackedVector3Array())
	there.append(at)
	_grid[cell] = there
	var ways: PackedVector3Array = _going.get(cell, PackedVector3Array())
	ways.append(going)
	_going[cell] = ways


func _cell(at: Vector3) -> Vector2i:
	return Vector2i(floori(at.x / CELL_M), floori(at.z / CELL_M))


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
