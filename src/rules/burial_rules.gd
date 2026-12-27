class_name BurialRules
extends RefCounted
## LOOK-5: a burial in the churchyard the morning after the player has killed a person. Pure rules: which deaths count, when
## the burial is, who stands where and in which pose (the same for the same save and morning), how many crosses stand, and
## how far a mourner turns the head.

enum Kind { NONE, OTHER, VILLAGER }

const START_HOUR: float = 6.5
const END_HOUR: float = 9.5
const MAX_CROSSES: int = 3                  # one for each plot

const VILLAGER_ID: StringName = &"en_villager"
## Living people who are not villagers. The undead, demons, the straw, the shades and the animals are not here.
const OTHER_IDS: Array[StringName] = [&"en_watchman", &"en_brigand", &"en_elite_brigand", &"en_zealot", &"en_penitent",
		&"en_cross_bearer"]

## Villager bodies by index (YardFights.VILLAGER_BODIES): three men and two women; the third man and the second woman wear the
## lightest wool, the first woman a kerchief.
const BODY_COUNT: int = 5
const PALE_BODIES: Array[int] = [2, 4]
const MEN: Array[int] = [0, 1, 2]
const POSES_ALL: Array[StringName] = [&"Mourn", &"Mourn_B"]
const POSE_MEN: StringName = &"Mourn_C"

## Three fixed grave plots in the churchyard's own coordinates (x, z: the middle of the pit; the grave runs along Z, head to -Z).
## They are filled in this order, so that the spoil heap (+X side) never lies on an older grave, and no grave ever moves. The rim
## stays inside the west fence and covers no more than 0.35 m of the mound before it. When all three are filled, burials end.
const PLOTS: Array[Vector2] = [Vector2(-11.4, 3.0), Vector2(-9.7, 3.0), Vector2(-8.0, 3.0)]
const TOWER: Rect2 = Rect2(-8.25, -5.25, 4.5, 5.25)       # the bell tower's plinth, and the ground before its door up to z 0
const GRAVE_HALF: Vector2 = Vector2(0.5, 1.1)             # the pit
const HEAP: Rect2 = Rect2(0.5, -1.8, 1.75, 3.6)           # the spoil heap and spade, from the pit's middle: nobody stands there
const OLD_GRAVE: Rect2 = Rect2(-0.55, -2.05, 1.1, 3.2)    # an older grave's cross and mound, from its plot's middle
const RIM: Rect2 = Rect2(-1.54, -2.0, 2.04, 3.91)        # the raised rim round the pit (25 cm high), from the pit's middle
const FEET_M: float = 0.15                                # nobody's feet on the rim
const BODY_M: float = 0.3
const RING_MIN_M: float = 0.6
const RING_MAX_M: float = 1.8                             # from the pit's edge; the rim takes up to 1.04 m of it
const BEHIND_HEAP_X: Vector2 = Vector2(2.55, 3.1)         # on the heap's side they stand behind it
const PATH_HALF_M: float = 0.9                            # a gap toward the church path (+X), so the grave is seen from there
const MIN_APART_M: float = 0.65
const CROWDED_APART_M: float = 0.52          # shoulder to shoulder, where the room is short
const SIDE_BY_SIDE_M: float = 1.2                         # nearer than this, two never wear the same body
const WEST_LIMIT_X: float = -12.45                        # the fence is at -13
const HOODED_BODIES: Array[int] = [3]                     # a cloth over the head: the head turns less inside it
## The village's film bodies (tools/forge/people/recipes) with a cloth drawn over the head, open at the face.
const HOODED_LOOKS: Array[StringName] = [&"en_folk_f", &"en_folk_keeper", &"en_folk_oldw"]
const TURN_NEAR_M: float = 5.0
const TURN_FAR_M: float = 6.0             # the player has gone beyond this
const TURN_STAY_S: float = 2.0
const TURN_SPREAD_S: float = 3.0
const TURN_ONE_S: float = 0.8
const TURN_MAX_DEG: float = 35.0          # neck and head together
const TURN_MAX_HOODED_DEG: float = 25.0
const SPINE_MAX_DEG: float = 15.0         # the shoulders come along
const BACK_DEG: float = 110.0             # the player further round than this is behind the mourner

## -1: by the game, 0: never, 1: now (console, captures, tests).
static var forced: int = -1


class Mourner:
	var body: int = 0
	var spot: Vector2 = Vector2.ZERO      # churchyard coordinates
	var pose: StringName = &"Mourn"
	var turn_order: int = 0               # 0 turns first
	var worn: StringName = &""            # the villager's body they wear; &"": the stand-in body `body`


static func kind_of(actor_id: StringName) -> Kind:
	var base: StringName = StringName(String(actor_id).get_slice("#", 0))
	if base == VILLAGER_ID or String(base).begins_with("amb_") or String(base).begins_with("npc_"):
		return _kind_of_person(base)
	return Kind.OTHER if OTHER_IDS.has(base) else Kind.NONE


## A named person of the village (M3-05): the watch counts as the other kind; who is not of village or church (the Baron) gets no
## burial here. Without a definition of their own they are villagers.
static func _kind_of_person(id: StringName) -> Kind:
	if not Content.has_def(id):
		return Kind.VILLAGER
	var def: ActorDef = Content.actor(id)
	if def.faction != Enums.Faction.VILLAGE and def.faction != Enums.Faction.CHURCH:
		return Kind.NONE
	return Kind.OTHER if def.combat_profile == &"en_watchman" else Kind.VILLAGER


## Books a death the player caused. `deaths` maps the day (as text) to the highest Kind that died on it.
static func record(deaths: Dictionary[StringName, int], day: int, kind: Kind) -> void:
	if kind == Kind.NONE:
		return
	var key: StringName = StringName(str(day))
	var had: int = deaths[key] if deaths.has(key) else Kind.NONE
	deaths[key] = maxi(had, kind)


## Whom the burial of the morning of `day` is for: the day and night before (the day begins at 05:00).
static func kind_for(deaths: Dictionary[StringName, int], day: int) -> Kind:
	var key: StringName = StringName(str(day - 1))
	return (deaths[key] as Kind) if deaths.has(key) else Kind.NONE


static func is_time(deaths: Dictionary[StringName, int], day: int, hour: float) -> bool:
	return kind_for(deaths, day) != Kind.NONE and burials_before(deaths, day) < PLOTS.size() and hour >= START_HOUR and hour < END_HOUR


## Burials that are over at this time, one cross each. Night hours (before 05:00) belong to the day that began before.
static func crosses(deaths: Dictionary[StringName, int], day: int, hour: float, day_start_hour: float = 5.0) -> int:
	var done: int = 0
	for key: StringName in deaths:
		var buried_on: int = String(key).to_int() + 1
		if buried_on < day or (buried_on == day and (hour >= END_HOUR or hour < day_start_hour)):
			done += 1
	return mini(done, MAX_CROSSES)


## Burials over before the morning of `day`: the plot of that morning's burial (from 0; after the last plot there is no burial).
static func burials_before(deaths: Dictionary[StringName, int], day: int) -> int:
	var n: int = 0
	for key: StringName in deaths:
		if String(key).to_int() + 1 < day:
			n += 1
	return n


## Who stands where on the morning of `day` round plot `plot_index`. `props` are the things nobody may stand on (churchyard
## x, z); the graves of the earlier plots are added here.
static func plan(world_seed: int, day: int, kind: Kind, plot_index: int = 0, props: Array[Rect2] = []) -> Array[Mourner]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("burial|%d|%d" % [world_seed, day])
	var count: int = rng.randi_range(7, 9) if kind == Kind.VILLAGER else rng.randi_range(4, 5)
	var index: int = mini(plot_index, PLOTS.size() - 1)
	var blocked: Array[Rect2] = props.duplicate()
	blocked.append(TOWER)
	for i: int in range(index):
		blocked.append(Rect2(PLOTS[i] + OLD_GRAVE.position, OLD_GRAVE.size))
	var spots: Array[Vector2] = _groups(rng, count, PLOTS[index], blocked)
	var bodies: Array[int] = _bodies(rng, spots)
	var order: Array[int] = []
	for i: int in range(spots.size()):
		order.append(i)
	_shuffle(rng, order)
	var out: Array[Mourner] = []
	for i: int in range(spots.size()):
		var m: Mourner = Mourner.new()
		m.body = bodies[i]
		m.spot = spots[i]
		var poses: Array[StringName] = POSES_ALL.duplicate()
		if MEN.has(m.body):
			poses.append(POSE_MEN)
		m.pose = poses[rng.randi_range(0, poses.size() - 1)]
		m.turn_order = order[i]
		out.append(m)
	return out


## Distance from a point to the edge of the pit whose middle is `plot`.
static func edge_distance(p: Vector2, plot: Vector2 = PLOTS[0]) -> float:
	var d: Vector2 = (p - plot).abs() - GRAVE_HALF
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()


## Whether a body standing at `p` would be in the spoil heap of the pit at `plot`.
static func on_heap(p: Vector2, plot: Vector2 = PLOTS[0]) -> bool:
	return HEAP.grow(BODY_M).has_point(p - plot)


## Whether somebody may stand at `p`: close round the pit (behind the heap on its side), clear of the way to the path, of the
## fence and of every prop. `slack` lets them stand further out when a crowded churchyard leaves no room.
static func may_stand(p: Vector2, plot: Vector2, blocked: Array[Rect2], slack: float = 0.0) -> bool:
	var off: Vector2 = p - plot
	if p.x < WEST_LIMIT_X or (off.x > 0.0 and absf(off.y) < PATH_HALF_M) or on_heap(p, plot):
		return false
	if RIM.grow(FEET_M).has_point(off):
		return false
	for r: Rect2 in blocked:
		if r.grow(BODY_M).has_point(p):
			return false
	if off.x >= BEHIND_HEAP_X.x and off.x <= BEHIND_HEAP_X.y + slack and absf(off.y) <= 2.3 + slack:
		return true
	var gap: float = edge_distance(p, plot)
	return gap >= RING_MIN_M and gap <= RING_MAX_M + slack


## Two or three little groups: north and south of the pit, at its west end, or behind the heap.
static func _groups(rng: RandomNumberGenerator, count: int, plot: Vector2, blocked: Array[Rect2]) -> Array[Vector2]:
	var anchors: Array[Vector2] = [Vector2(0.0, 2.5), Vector2(0.0, -2.5), Vector2(-2.3, 0.0), Vector2(2.8, 1.5), Vector2(2.8, -1.5)]
	var order: Array[int] = [0, 1, 2, 3, 4]
	_shuffle(rng, order)
	var by_the_pit: int = 0 if order.find(0) < order.find(1) else 1  # the first group stands close, not behind the heap
	order.erase(by_the_pit)
	order.insert(0, by_the_pit)
	var groups: int = 2 if count < 6 or rng.randf() < 0.4 else 3
	var out: Array[Vector2] = []
	var made: int = 0
	for index: int in order:
		if out.size() >= count:
			break
		var left: int = count - out.size()
		var want: int = left if made >= groups - 1 else ceili(float(left) / float(groups - made))
		var here: int = 0
		for attempt: int in range(200):
			if here >= want:
				break
			var p: Vector2 = plot + anchors[index] + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.1
			if may_stand(p, plot, blocked) and _apart(out, p):
				out.append(p)
				here += 1
		if here >= 2:
			made += 1
	# a crowded plot: whoever found no place stands anywhere near enough
	for pass_at: Vector2 in [Vector2(0.0, MIN_APART_M), Vector2(0.0, CROWDED_APART_M), Vector2(0.8, CROWDED_APART_M), Vector2(2.0, CROWDED_APART_M)]:
		for attempt: int in range(600):
			if out.size() >= count:
				return out
			var p: Vector2 = plot + Vector2(rng.randf_range(-3.2, 5.0), rng.randf_range(-4.5, 4.5))
			if may_stand(p, plot, blocked, pass_at.x) and _apart(out, p, pass_at.y):
				out.append(p)
	return out


static func _apart(spots: Array[Vector2], p: Vector2, least: float = MIN_APART_M) -> bool:
	for q: Vector2 in spots:
		if p.distance_to(q) < least:
			return false
	return true


## A body for each spot: none beside another of the same, each worn as rarely as that allows, somebody in pale linen.
static func _bodies(rng: RandomNumberGenerator, spots: Array[Vector2]) -> Array[int]:
	var out: Array[int] = []
	var used: Array[int] = []
	used.resize(BODY_COUNT)
	used.fill(0)
	for i: int in range(spots.size()):
		var near: Array[int] = []
		for j: int in range(i):
			if spots[i].distance_to(spots[j]) < SIDE_BY_SIDE_M:
				near.append(out[j])
		var order: Array[int] = []
		for b: int in range(BODY_COUNT):
			order.append(b)
		_shuffle(rng, order)
		var best: int = -1
		for b: int in order:
			if not near.has(b) and (best < 0 or used[b] < used[best]):
				best = b
		if best < 0:
			best = order[0]
		out.append(best)
		used[best] += 1
	if not out.any(func(b: int) -> bool: return PALE_BODIES.has(b)):
		out[0] = PALE_BODIES[0]
	return out


static func _shuffle(rng: RandomNumberGenerator, list: Array[int]) -> void:
	for i: int in range(list.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var keep: int = list[i]
		list[i] = list[j]
		list[j] = keep


## The yaw of neck and head toward a player at `angle_deg` from straight ahead: none if the player is behind.
static func head_yaw_deg(angle_deg: float, body: int = 0, worn: StringName = &"") -> float:
	if absf(angle_deg) > BACK_DEG:
		return 0.0
	var hooded: bool = HOODED_BODIES.has(body) if worn == &"" else HOODED_LOOKS.has(worn)
	var most: float = TURN_MAX_HOODED_DEG if hooded else TURN_MAX_DEG
	return clampf(angle_deg, -most, most)


## What the upper spine adds, for the rest of the way.
static func spine_yaw_deg(angle_deg: float, body: int = 0, worn: StringName = &"") -> float:
	if absf(angle_deg) > BACK_DEG:
		return 0.0
	return clampf(angle_deg - head_yaw_deg(angle_deg, body, worn), -SPINE_MAX_DEG, SPINE_MAX_DEG)


static func turns_at_all(angle_deg: float) -> bool:
	return absf(angle_deg) <= BACK_DEG


## Seconds after the player has stayed long enough at which the mourner of `order` starts to turn.
static func turn_delay_s(order: int, count: int) -> float:
	return (TURN_SPREAD_S - TURN_ONE_S) * float(order) / float(maxi(count - 1, 1))
