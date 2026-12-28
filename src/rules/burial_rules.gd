class_name BurialRules
extends RefCounted
## LOOK-5 and studio/village/plan-graves.md: a burial in the churchyard the morning after the player has killed a person, the
## grave dug by day, and the common grave behind the church. Pure rules: which deaths count and how many, which grave when,
## how far the pit is dug and filled by the hour, who digs, who stands where and in which pose (the same for the same save and
## morning), how many crosses stand, and how far a mourner turns the head. Hours and places are in BurialTuning.

enum Kind { NONE, OTHER, VILLAGER }
enum Stage { NONE, DIG, GATHER, LOWER, FILL, COMMON, DONE }

const GRAVES_DATA: String = "res://content_src/world/graves.json"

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
## stays inside the west fence and covers no more than 0.35 m of the mound before it. They are the first three graves and open
## in the morning; from the fourth on a grave is dug at one of the later sites of BurialTuning.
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
## With `forced` 1: the hour read instead of the clock (< 0: the clock), the number of dead (0: the save's), the grave (< 0: the next).
static var forced_hour: float = -1.0
static var forced_count: int = 0
static var forced_plot: int = -1

static var _tuning: BurialTuning


static func tuning() -> BurialTuning:
	if _tuning == null:
		_tuning = load(BurialTuning.PATH) as BurialTuning
	return _tuning


## Where a grave is: the middle of its pit in the church's frame, the turn about Y (its head is toward its -Z), and the side of
## the spoil heap (+1: its +X).
class Site:
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var heap: float = 1.0
	var old: bool = false          # one of the three of old: open in the morning, never dug while looked at

	## A point of the grave's own frame (x, z) in the church's.
	func to_yard(p: Vector2) -> Vector2:
		return at + p.rotated(-yaw)

	func to_grave(p: Vector2) -> Vector2:
		return (p - at).rotated(yaw)


## What the morning of one day holds.
class Facts:
	var day: int = 0
	var kind: int = 0              # Kind; NONE: no burial this morning
	var count: int = 0             # the dead of the day before
	var grave: int = -1            # the grave of the one with one of their own (0 based), -1: all graves are taken
	var extras: int = 0            # those for the common grave
	var common_before: int = 0     # ...and who lie in it already
	var common_existed: bool = false


## One who could dig.
class Candidate:
	var id: StringName
	var male: bool = true
	var grown: bool = true
	var named: bool = false
	var mother: bool = false       # of an infant
	var watch: bool = false
	var house: StringName = &""
	var walk_m: float = 0.0        # from home to the churchyard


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
	return kind_for(deaths, day) != Kind.NONE and hour >= tuning().leave_home_hour and hour < tuning().end_hour


## Counts one more death of the player's on `day`; call before `record`. An older save has no counts: one a day.
static func count_death(deaths: Dictionary[StringName, int], counts: Dictionary[StringName, int], day: int, kind: Kind) -> void:
	if kind == Kind.NONE:
		return
	var key: StringName = StringName(str(day))
	counts[key] = count_on(deaths, counts, day) + 1


static func count_on(deaths: Dictionary[StringName, int], counts: Dictionary[StringName, int], day: int) -> int:
	var key: StringName = StringName(str(day))
	return counts[key] if counts.has(key) else (1 if deaths.has(key) else 0)


## The morning of `day`: which grave, how many for the common grave, and how many lie there already.
static func facts(deaths: Dictionary[StringName, int], counts: Dictionary[StringName, int], day: int) -> Facts:
	var days: Array[int] = []
	for key: StringName in deaths:
		var d: int = String(key).to_int()
		if d + 1 < day:
			days.append(d)
	days.sort()
	var most: int = tuning().plots
	var used: int = 0
	var out: Facts = Facts.new()
	out.day = day
	for d: int in days:
		var n: int = count_on(deaths, counts, d)
		if used < most:
			used += 1
			n -= 1
		out.common_before += maxi(n, 0)
	out.common_existed = out.common_before > 0
	out.kind = kind_for(deaths, day)
	if out.kind == Kind.NONE:
		return out
	out.count = count_on(deaths, counts, day - 1)
	out.grave = used if used < most else -1
	out.extras = maxi(out.count - (1 if out.grave >= 0 else 0), 0)
	return out


## The grave of `index` (0 based): the three of old, then the later sites of BurialTuning.
static func site(index: int) -> Site:
	var out: Site = Site.new()
	if index < PLOTS.size():
		out.at = PLOTS[maxi(index, 0)]
		out.old = true
		return out
	var list: PackedVector4Array = tuning().later_sites
	var v: Vector4 = list[clampi(index - PLOTS.size(), 0, list.size() - 1)]
	out.at = Vector2(v.x, v.y)
	out.yaw = deg_to_rad(v.z)
	out.heap = signf(v.w)
	return out


static func common_site() -> Site:
	var out: Site = Site.new()
	out.at = tuning().common_at
	out.yaw = deg_to_rad(tuning().common_yaw_deg)
	return out


## The foot of the cross of a filled grave, in the church's frame.
static func head_of(s: Site) -> Vector2:
	return s.to_yard(Vector2(0.0, -(tuning().head_of_grave_old if s.old else tuning().head_of_grave)))


static func stage(hour: float) -> Stage:
	var t: BurialTuning = tuning()
	if hour < t.leave_home_hour:
		return Stage.NONE
	if hour < t.dig_end_hour:
		return Stage.DIG
	if hour < t.gather_end_hour:
		return Stage.GATHER
	if hour < t.mourners_leave_hour:
		return Stage.LOWER
	if hour < t.filled_hour:
		return Stage.FILL
	if hour < t.end_hour:
		return Stage.COMMON
	return Stage.DONE


## How deep the grave of this morning is at `hour` (0..1): the three of old are open, a later one is dug from its turf down.
static func pit_depth(grave: int, hour: float) -> float:
	if grave < 0 or hour < tuning().leave_home_hour:
		return 0.0
	if grave < PLOTS.size():
		return 1.0
	return _dug(tuning().depth_stages, inverse_lerp(tuning().dig_start_hour, tuning().dig_end_hour, hour))


static func _dug(stages: PackedFloat32Array, share: float) -> float:
	if share <= 0.0:
		return stages[0]
	var x: float = minf(share, 1.0) * float(stages.size() - 1)
	var i: int = mini(floori(x), stages.size() - 2)
	return lerpf(stages[i], stages[i + 1], x - float(i))


static func pit_fill(hour: float) -> float:
	return clampf(inverse_lerp(tuning().mourners_leave_hour, tuning().filled_hour, hour), 0.0, 1.0)


static func lowered(hour: float) -> bool:
	return hour >= tuning().lowered_hour


## Whether the common grave gets a pair of its own: when there are more for it than the diggers of the grave can manage after
## theirs, or when it must first be dug and theirs is still to be dug too.
static func second_pair(f: Facts) -> bool:
	return f.grave >= 0 and f.extras > 0 and (f.extras > tuning().pair_takes or (not f.common_existed and f.grave >= PLOTS.size()))


## When the common grave is there to take the dead of this morning.
static func common_ready_hour(f: Facts) -> float:
	var t: BurialTuning = tuning()
	if f.grave >= 0:
		return t.filled_hour
	return t.gather_end_hour if f.common_existed else t.dig_end_hour


## How deep the common grave is (0: not yet dug). Needed for the first time it is dug at once, before Mass. It never closes.
static func common_depth(f: Facts, hour: float) -> float:
	if f.common_existed:
		return 1.0
	if f.extras <= 0:
		return 0.0
	var t: BurialTuning = tuning()
	return _dug(t.depth_stages, inverse_lerp(t.dig_start_hour, t.dig_end_hour, hour))


## How many lie in the common grave: those of this morning go in one after another, at most `watched_common` of them with
## anybody looking; the rest are in at the end.
static func common_dead(f: Facts, hour: float) -> int:
	if f.extras <= 0 or hour < common_ready_hour(f):
		return f.common_before
	if hour >= tuning().end_hour:
		return f.common_before + f.extras
	var seen: int = mini(f.extras, tuning().watched_common)
	var step: float = (tuning().end_hour - common_ready_hour(f)) / float(seen + 1)
	return f.common_before + mini(floori((hour - common_ready_hour(f)) / step + 0.0001), seen)


## Earth and lime over the last layer: not while this morning's are going in.
static func common_earth(f: Facts, hour: float) -> float:
	if f.extras > 0 and hour >= common_ready_hour(f) and hour < tuning().end_hour:
		return 0.0
	return 1.0


## Who may dig, best first: grown, without a name, not the mother of an infant, not of the watch; men, and only when there is no
## man, women; those of a dead one's house only after everybody else, and among each those who live near enough to be there
## in time before those who do not. The same for the same save and day.
static func choose_diggers(all: Array[Candidate], dead_houses: Array[StringName], world_seed: int, day: int) -> Array[StringName]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("diggers|%d|%d" % [world_seed, day])
	var men: Array[Candidate] = []
	var women: Array[Candidate] = []
	for c: Candidate in all:
		if c.grown and not c.named and not c.mother and not c.watch:
			(men if c.male else women).append(c)
	var tiers: Array[Array] = [[], [], [], []]
	for c: Candidate in men if not men.is_empty() else women:
		tiers[(2 if dead_houses.has(c.house) else 0) + (1 if c.walk_m > tuning().digger_near_m else 0)].append(c.id)
	var out: Array[StringName] = []
	for list: Array in tiers:
		for i: int in range(list.size() - 1, 0, -1):
			var j: int = rng.randi_range(0, i)
			var keep: StringName = list[i]
			list[i] = list[j]
			list[j] = keep
		for id: StringName in list:
			out.append(id)
	return out


## A walk that does not lead through any of `rects`: where a leg of it crosses one, it goes round by the corners.
static func around(way: PackedVector2Array, rects: Array[Rect2], margin: float = 0.3) -> PackedVector2Array:
	var out: PackedVector2Array = way.duplicate()
	for rect: Rect2 in rects:
		var wide: Rect2 = rect.grow(margin)
		var corners: PackedVector2Array = PackedVector2Array([wide.position, Vector2(wide.end.x, wide.position.y), wide.end,
				Vector2(wide.position.x, wide.end.y)])
		var i: int = 0
		while i < out.size() - 1:
			var a: Vector2 = out[i]
			var b: Vector2 = out[i + 1]
			if wide.has_point(a) or wide.has_point(b) or not crosses_rect(a, b, rect.grow(margin * 0.5)):
				i += 1
				continue
			var best: PackedVector2Array = PackedVector2Array()
			var best_m: float = INF
			for turn: int in [1, -1]:
				for n: int in range(1, 4):
					for start: int in range(4):
						var bend: PackedVector2Array = PackedVector2Array()
						for k: int in range(n):
							bend.append(corners[posmod(start + k * turn, 4)])
						var path: PackedVector2Array = PackedVector2Array([a])
						path.append_array(bend)
						path.append(b)
						var clear: bool = true
						var m: float = 0.0
						for s: int in range(path.size() - 1):
							m += path[s].distance_to(path[s + 1])
							clear = clear and not crosses_rect(path[s], path[s + 1], rect.grow(margin * 0.5))
						if clear and m < best_m:
							best_m = m
							best = bend
			for k: int in range(best.size()):
				out.insert(i + 1 + k, best[k])
			i += best.size() + 1
	return out


## Whether the segment a-b passes through `rect`.
static func crosses_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var c: PackedVector2Array = PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	for i: int in range(4):
		if Geometry2D.segment_intersects_segment(a, b, c[i], c[(i + 1) % 4]) != null:
			return true
	return false


## Graves filled by this time, one cross each. Night hours (before 05:00) belong to the day that began before.
static func crosses(deaths: Dictionary[StringName, int], day: int, hour: float, day_start_hour: float = 5.0) -> int:
	var done: int = 0
	for key: StringName in deaths:
		var buried_on: int = String(key).to_int() + 1
		if buried_on < day or (buried_on == day and (hour >= tuning().filled_hour or hour < day_start_hour)):
			done += 1
	return mini(done, tuning().plots)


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
	var index: int = plot_index if plot_index >= 0 else tuning().plots      # < 0: by the common grave, all graves taken
	var blocked: Array[Rect2] = props.duplicate()
	blocked.append(TOWER)
	for i: int in range(mini(index, tuning().plots)):
		blocked.append(old_ground(site(i)))
	var here: Site = site(index) if plot_index >= 0 else common_site()
	if not here.old:
		blocked.append(tuning().nave)
	var spots: Array[Vector2] = _groups(rng, count, here, blocked)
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


## The ground a filled grave takes, squared to the axes: nobody stands on it.
static func old_ground(s: Site) -> Rect2:
	if s.old:
		return Rect2(s.at + OLD_GRAVE.position, OLD_GRAVE.size)
	var head: float = tuning().head_of_grave
	var out: Rect2 = Rect2(s.to_yard(Vector2(-0.55, -head)), Vector2.ZERO)
	for corner: Vector2 in [Vector2(0.55, -head), Vector2(0.55, 1.15), Vector2(-0.55, 1.15)]:
		out = out.expand(s.to_yard(corner))
	return out


## Distance from a point to the edge of the pit whose middle is `plot`.
static func edge_distance(p: Vector2, plot: Vector2 = PLOTS[0]) -> float:
	var d: Vector2 = (p - plot).abs() - GRAVE_HALF
	return Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length()


## Whether a body standing at `p` would be in the spoil heap of the pit at `plot`.
static func on_heap(p: Vector2, plot: Vector2 = PLOTS[0]) -> bool:
	return HEAP.grow(BODY_M).has_point(p - plot)


## Whether somebody may stand at `p` by the grave at `s`: close round the pit (behind the heap on its side), clear of the way
## to the path (for the three of old), inside the yard and clear of every prop. `slack` lets them stand further out when a
## crowded churchyard leaves no room.
static func may_stand(p: Vector2, s: Site, blocked: Array[Rect2], slack: float = 0.0) -> bool:
	var off: Vector2 = s.to_grave(p)
	off.x *= s.heap                                    # the heap is on +X from here on
	if s.old:
		if p.x < WEST_LIMIT_X or (off.x > 0.0 and absf(off.y) < PATH_HALF_M):
			return false
	elif not tuning().yard.has_point(p):
		return false
	if HEAP.grow(BODY_M).has_point(off) or RIM.grow(FEET_M).has_point(off):
		return false
	for r: Rect2 in blocked:
		if r.grow(BODY_M).has_point(p):
			return false
	if off.x >= BEHIND_HEAP_X.x and off.x <= BEHIND_HEAP_X.y + slack and absf(off.y) <= 2.3 + slack:
		return true
	var gap: float = edge_distance(off, Vector2.ZERO)
	return gap >= RING_MIN_M and gap <= RING_MAX_M + slack


## Two or three little groups: north and south of the pit, at its west end, or behind the heap.
static func _groups(rng: RandomNumberGenerator, count: int, s: Site, blocked: Array[Rect2]) -> Array[Vector2]:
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
		var anchor: Vector2 = s.to_yard(Vector2(anchors[index].x * s.heap, anchors[index].y))
		for attempt: int in range(200):
			if here >= want:
				break
			var p: Vector2 = anchor + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 1.1
			if may_stand(p, s, blocked) and _apart(out, p):
				out.append(p)
				here += 1
		if here >= 2:
			made += 1
	# a crowded plot: whoever found no place stands anywhere near enough
	for pass_at: Vector2 in [Vector2(0.0, MIN_APART_M), Vector2(0.0, CROWDED_APART_M), Vector2(0.8, CROWDED_APART_M), Vector2(2.0, CROWDED_APART_M)]:
		for attempt: int in range(600):
			if out.size() >= count:
				return out
			var p: Vector2 = s.at + Vector2(rng.randf_range(-3.2, 5.0) if s.old else rng.randf_range(-4.5, 4.5), rng.randf_range(-4.5, 4.5))
			if may_stand(p, s, blocked, pass_at.x) and _apart(out, p, pass_at.y):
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
