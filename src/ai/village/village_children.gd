class_name VillageChildren
extends RefCounted
## The children of the village (studio/village/plan-children.md: families and their days), for VillageDirector; only there with
## VillageTuning.children_present. Who of a house is asked as parent (worked out per valley from who lives there), the day of the
## little ones (made from their parent's), the place beside the parent, their own bodies (one by sex and age band, grown a
## little or less by the year) and the infants, who are a record and nothing else. What children do when they see violence is not here.

const HOME_PREFIX: String = "plc_home_"
const DOOR_PREFIX: String = "plc_door_"
const HOMES_APART: Dictionary[String, String] = {"smith": "square_row_1"}      # a second home place under one roof
const DEALS: int = 2000                        # of dyes: two siblings in one colour are one chance in three a pair
const LITTLE_UNDER: int = 7                    # they have no day of their own: they are with their parent
const BIG_FROM: int = 13
const YOUNGEST: int = 3                        # the youngest who has a body
const RUNS: Array[StringName] = [&"play", &"home_run"]
const WALK_RATE_MAX: float = 1.8               # small legs at a grown person's pace: quick little steps, not sliding feet
const RUN_BEHIND_M: float = 3.0                # a little one farther behind than this runs after; else it walks
const NOT_FOLLOWED_PLACES: Array[String] = ["plc_inn_", "plc_watch_", "plc_captain_", "plc_away_"]
const NOT_FOLLOWED: Array[StringName] = [&"drink", &"watch", &"sleep"]
const SCORE_STEP_H: float = 0.1
const BESIDE_R: float = 0.24
const BESIDE_APART_M: float = 0.62             # from any standing spot
const BESIDE_RINGS: Array[float] = [0.95, 1.2, 1.5]     # both stop up to 0.2 m short of their spot, and half a metre has to stay between them
const BESIDE_PER_RING: int = 16

const ACTS: Dictionary[StringName, Array] = {
	&"play": [&"idle", &"act_plant", &"act_talk"],
	&"crows": [&"idle", &"act_talk"],
	&"hens": [&"act_plant", &"idle"],
	&"kindling": [&"act_pick", &"idle"],
	&"draw": [&"act_reach", &"act_pick", &"idle"],
	&"hides": [&"act_reach", &"idle"],
	&"bake": [&"act_reach", &"act_pick", &"idle"],
	&"herd": [&"idle", &"act_talk"],
	&"gather": [&"act_talk", &"idle"],
	&"eat": [&"act_talk", &"idle"],
	&"pray": [&"act_pray"],
}


## A child in arms or a cradle: no body and no brain.
class Infant:
	var id: StringName
	var age: int = 0
	var home: StringName = &""


var director: VillageDirector
var kids: Array[VillageDirector.Person] = []
var infants: Dictionary[StringName, Infant] = {}
var days_built: int = 0                                  # how often a child's day has been worked out (tests)
var _days: Dictionary[StringName, Array] = {}            # child -> their day before it is spaced among the others
var _built_for: Dictionary[StringName, String] = {}      # child -> the parent, home and living grown of it that day was made with
var _scores: Dictionary[StringName, float] = {}          # grown person -> _score: their day never changes
var _grown_in: Dictionary[String, Array] = {}            # house -> its living grown, as of this refresh
var _grown_from: Dictionary[StringName, PackedFloat32Array] = {}  # place -> when the grown set out from it: never changes
var _parents: Dictionary[StringName, StringName] = {}
var _beside: Dictionary[String, Vector3] = {}
var _tuning: VillageTuning


func _init(p_director: VillageDirector, tuning: VillageTuning) -> void:
	director = p_director
	_tuning = tuning


## The household of kin that takes a house's children in, or "".
static func kin_of(tuning: VillageTuning, house: String) -> String:
	var kin: StringName = tuning.kin_houses.get(StringName(house), &"")
	return String(kin)


static func house_of(home: StringName) -> String:
	var name: String = String(home).trim_prefix(HOME_PREFIX)
	return HOMES_APART.get(name, name)


static func band_of(age: int) -> int:
	if age < LITTLE_UNDER:
		return 0
	return 1 if age < BIG_FROM else 2


## How big the body of its band is drawn at this age (1: as built).
func scale_of(age: int) -> float:
	return _tuning.child_grow[clampi(age - YOUNGEST, 0, _tuning.child_grow.size() - 1)]


func add_infant(def: ActorDef) -> void:
	var infant: Infant = Infant.new()
	infant.id = def.id
	infant.age = def.age_years
	infant.home = ScheduleRules.home_place(Content.schedule(def.schedule_id))
	infants[infant.id] = infant


## A dye for each child's body, by the valley's seed: no two of one body alike while the body has dyes left, and those of
## one house in different colours. Of DEALS dealings the best is taken.
func deal_dyes(world_seed: int) -> void:
	var rng: RandomNumberGenerator = director._own_rng(world_seed, &"child_dyes")
	# what every dealing asks again, once: each child's dyes, their keys and their house
	var dyes: Array[Array] = []
	var keys: Array[Array] = []
	var houses: Array[String] = []
	for p: VillageDirector.Person in kids:
		var mine: Array[StringName] = director.looks.dyes_of_child(p.wear.body)
		dyes.append(mine)
		var named: Array[StringName] = []
		for dye: StringName in mine:
			named.append(VillageLooks.child_dyed(p.wear, dye, 0).key())
		keys.append(named)
		houses.append(house_of(p.own_home))
	var best: PackedInt32Array = []
	var best_cost: int = 1 << 30
	var dealt: PackedInt32Array = []
	dealt.resize(kids.size())
	for deal: int in range(DEALS):
		for i: int in range(dealt.size()):
			dealt[i] = rng.randi_range(0, dyes[i].size() - 1)   # all drawn: the next dealing starts at the same number
		var worn: Dictionary[StringName, int] = {}
		var in_house: Dictionary[String, int] = {}         # "house/dye" -> how many
		var cost: int = 0
		for i: int in range(dealt.size()):
			var key: StringName = keys[i][dealt[i]]
			var there: String = "%s/%s" % [houses[i], dyes[i][dealt[i]]]
			var same: int = worn.get(key, 0)
			var alike: int = in_house.get(there, 0)
			cost += same * 100 + alike
			if cost >= best_cost:
				break                                      # this dealing cannot be the best any more
			worn[key] = same + 1
			in_house[there] = alike + 1
		if cost < best_cost:
			best_cost = cost
			best = dealt.duplicate()
		if cost == 0:
			break
	for i: int in range(best.size()):
		var k: int = best[i]
		var dye: StringName = dyes[i][k]
		kids[i].wear = VillageLooks.child_dyed(kids[i].wear, dye, k)
		kids[i].look = kids[i].wear.index


# --- the parent ------------------------------------------------------------------------------------------------------

## The living grown person this child is with: of their house, else of the nearest household of kin that has one; &"" for none
## (and for who is no child).
func parent_of(id: StringName) -> StringName:
	return _parents.get(id, &"")


## Parents anew, and the days of the children whose parent or house has lost somebody: at the start and whenever somebody dies.
func refresh() -> void:
	var before: Dictionary[StringName, StringName] = _parents.duplicate()
	_parents.clear()
	_grown_in.clear()
	for p: VillageDirector.Person in director._people:     # one pass: a death is a tick of the fight
		if not p.dead and not p.child:
			var house: String = house_of(p.home)
			if not _grown_in.has(house):
				_grown_in[house] = []
			_grown_in[house].append(p)
	for id: StringName in infants:
		var mother: VillageDirector.Person = director._person(director.nursing.mother_of(id))
		_parents[id] = mother.id if mother != null and not mother.dead else _best_parent(infants[id].home)
	for p: VillageDirector.Person in kids:
		if p.dead:
			continue
		var home_before: StringName = p.home
		p.home = p.own_home
		var parent: StringName = _best_parent(p.own_home)
		_parents[p.id] = parent
		var grown: VillageDirector.Person = director._person(parent)
		if grown != null and house_of(grown.home) != house_of(p.own_home):
			p.home = grown.home                        # taken in
		var there: Array = _grown_in.get(house_of(p.home), [])
		var made_for: String = "%s|%s|%d" % [parent, p.home, there.size()]
		if _built_for.get(p.id, "") != made_for:
			_built_for[p.id] = made_for
			_days[p.id] = _build_day(p, grown)
			days_built += 1
		p.day = _copy(_days[p.id])                     # the spacing below moves departures
		if before.get(p.id, &"") != parent or home_before != p.home:
			p.with_parent = false                      # others' deaths pass them by: their way goes on
	_space()


func _build_day(p: VillageDirector.Person, grown: VillageDirector.Person) -> Array[ScheduleRules.Leg]:
	p.runs.clear()
	if p.age < LITTLE_UNDER:
		p.speed = grown.speed if grown != null else p.own_speed
		p.day = _little_day(p, grown)
	else:
		p.speed = p.own_speed
		p.day = _own_day(p)
		if director.flock != null:
			director.flock.lag(p)
	return p.day


func _copy(day: Array) -> Array[ScheduleRules.Leg]:
	var out: Array[ScheduleRules.Leg] = []
	for from: ScheduleRules.Leg in day:
		var leg: ScheduleRules.Leg = ScheduleRules.Leg.new()
		leg.from_place = from.from_place
		leg.to_place = from.to_place
		leg.activity = from.activity
		leg.depart_s = from.depart_s
		leg.travel_s = from.travel_s
		out.append(leg)
	return out


func _best_parent(home: StringName) -> StringName:
	var house: String = house_of(home)
	var tried: Array[String] = []
	while house != "" and not tried.has(house):
		tried.append(house)
		var best: StringName = &""
		var best_score: float = -INF
		for p: VillageDirector.Person in _grown_in.get(house, []):
			var score: float = _score(p)
			if score > best_score or (score == best_score and String(p.id) < String(best)):
				best = p.id
				best_score = score
		if best != &"":
			return best
		house = kin_of(_tuning, house)
	return &""


## How much of a child's day this grown person could have it with them. The youngest grown of the house and the watch come last.
func _score(p: VillageDirector.Person) -> float:
	if _scores.has(p.id):
		return _scores[p.id]
	var score: float = -1000.0 if p.younger else 0.0
	score -= 2000.0 if p.watch else 0.0
	var hour: float = _tuning.child_wake_hour
	while hour < _tuning.child_in_hour:
		var slot: PlaceSlot = ScheduleRules.slot_at(p.day, ClockRules.seconds_of_hour(hour, Clock.tuning), Clock.tuning.cycle_real_s)
		if slot.to_place == p.home or _followed(slot.to_place, slot.activity if slot.from_place == slot.to_place else &""):
			score += 1.0
		hour += SCORE_STEP_H
	for leg: ScheduleRules.Leg in p.day:
		if leg.activity == &"pray":
			score += 20.0
	_scores[p.id] = score
	return score


func _followed(place_id: StringName, activity: StringName) -> bool:
	var place: PlaceDef = director._places.get(place_id)
	if place == null or place.indoors or NOT_FOLLOWED.has(activity):
		return false
	for prefix: String in NOT_FOLLOWED_PLACES:
		if String(place_id).begins_with(prefix):
			return false
	return true


# --- the pace beside them ----------------------------------------------------------------------------------------

## The speed a little one asks for when it would hurry `wanted`: no quicker than its walk clip carries or the way itself asks
## (a grown person's side is all it keeps to), unless it has fallen well behind (`behind_m`); then it runs, as wanted.
func calm_speed(p: VillageDirector.Person, wanted: float, behind_m: float) -> float:
	if p.age >= LITTLE_UNDER or behind_m > RUN_BEHIND_M:
		return wanted
	return minf(wanted, maxf(p.arch.walk_speed * WALK_RATE_MAX, p.pace))


# --- their days ------------------------------------------------------------------------------------------------------

## A little one's day: with the parent wherever the parent goes out of doors, playing at their own door while a grown one is at
## home, else indoors; indoors by VillageTuning.child_in_hour.
func _little_day(child: VillageDirector.Person, parent: VillageDirector.Person) -> Array[ScheduleRules.Leg]:
	var cycle: float = Clock.tuning.cycle_real_s
	var wake_s: float = ClockRules.seconds_of_hour(_tuning.child_wake_hour, Clock.tuning)
	var in_s: float = ClockRules.seconds_of_hour(_tuning.child_in_hour, Clock.tuning)
	var door: StringName = StringName(DOOR_PREFIX + house_of(child.home))
	var out: Array[ScheduleRules.Leg] = []
	var here: StringName = child.home
	var free_s: float = 0.0
	var leave_s: float = in_s                          # when they go in from wherever they are
	var out_s: float = ClockRules.seconds_of_hour(_tuning.child_door_hour, Clock.tuning)
	if parent != null:
		var events: Array[float] = [wake_s, out_s]
		for leg: ScheduleRules.Leg in parent.day:
			events.append(leg.depart_s)
		var home_times: Array[Vector2] = []            # when a grown one of the house comes in (x) and goes again (y)
		for p: VillageDirector.Person in director._people:
			if p.dead or p.child or house_of(p.home) != house_of(child.home):
				continue
			for i: int in range(p.day.size()):
				if p.day[i].to_place != p.home:
					continue
				var come: float = p.day[i].depart_s + p.day[i].travel_s
				var go: float = p.day[(i + 1) % p.day.size()].depart_s
				home_times.append(Vector2(come, go))
				events.append(come)
				events.append(go)
		events.sort()
		for t: float in events:
			if t < wake_s or t >= in_s:
				continue
			var now: ScheduleRules.Leg = _leg_at(parent.day, t)
			# They go along from the start of a way or not at all (nobody runs after a parent who is gone), and only where the
			# parent comes home again in time without leaving them behind.
			var with_them: bool = fposmod(t - now.depart_s, cycle) < 0.001 \
					and (now.from_place == here or (now.from_place == parent.home and (here == child.home or here == door)))
			var follow: bool = (here == now.to_place or with_them) and _followed(now.to_place, now.activity) \
					and _comes_home(parent, now, in_s)
			var want: StringName = now.to_place
			var activity: StringName = now.activity
			if not follow:
				var grown_home: bool = now.to_place == parent.home
				for span: Vector2 in home_times:
					grown_home = grown_home or fposmod(t - span.x, cycle) < fposmod(span.y - span.x, cycle)
				want = door if grown_home and t >= out_s and director._places.has(door) else child.home
				activity = &"play" if want == door else &"rest"
			if want == here:
				continue
			var leg: ScheduleRules.Leg = _leg(here, want, activity, maxf(t + _tuning.child_lag_s, free_s), child.speed)
			if follow and now.from_place == here:
				leg.travel_s = now.travel_s
			if leg.depart_s + leg.travel_s + _walk_s(want, child.home, child.speed) > in_s:
				leave_s = minf(leave_s, t + _tuning.child_lag_s)
				break
			out.append(leg)
			here = want
			free_s = leg.depart_s + leg.travel_s
	if here != child.home:
		var back: float = minf(leave_s, in_s - _walk_s(here, child.home, child.speed))
		out.append(_leg(here, child.home, &"rest", maxf(back, free_s), child.speed))
	if out.is_empty():
		out.append(_leg(child.home, child.home, &"rest", wake_s, child.speed))
	return out


## Whether this way of the parent's ends at their own door again before `in_s`, by places a child is taken to.
func _comes_home(parent: VillageDirector.Person, leg: ScheduleRules.Leg, in_s: float) -> bool:
	var i: int = parent.day.find(leg)
	var last_s: float = leg.depart_s
	for step: int in range(parent.day.size()):
		var next: ScheduleRules.Leg = parent.day[(i + step) % parent.day.size()]
		if next.depart_s < last_s or next.depart_s + next.travel_s > in_s:
			return false
		if next.to_place == parent.home:
			return true
		if not _followed(next.to_place, next.activity):
			return false
		last_s = next.depart_s
	return false


## The written day of an older child, with the running legs at a run, moved to the kin's roof if they were taken in.
func _own_day(p: VillageDirector.Person) -> Array[ScheduleRules.Leg]:
	var out: Array[ScheduleRules.Leg] = []
	var run: float = p.arch.run_speed * _tuning.child_run
	var entries: Array[ScheduleEntry] = p.schedule.entries.duplicate()
	entries.sort_custom(func(a: ScheduleEntry, b: ScheduleEntry) -> bool: return a.from_hour < b.from_hour)
	var here: StringName = p.home if entries[-1].place_id == p.own_home else entries[-1].place_id
	for e: ScheduleEntry in entries:
		var to: StringName = p.home if e.place_id == p.own_home else e.place_id
		var runs: bool = RUNS.has(e.activity)
		var leg: ScheduleRules.Leg = _leg(here, to, e.activity, ClockRules.seconds_of_hour(e.from_hour, Clock.tuning), run if runs else p.speed)
		var line: VillageEntry = e as VillageEntry
		if line == null or not line.leaves:            # written as when they are there
			leg.depart_s = fposmod(leg.depart_s - leg.travel_s, Clock.tuning.cycle_real_s)
		if runs:
			p.runs[StringName("%s>%s" % [here, to])] = run
		out.append(leg)
		here = to
	_keep_up(p, out, run)
	for i: int in range(out.size() - 1):               # nobody sets out before the way before is walked
		_push_on(out, i)
	return out


## Short legs do not make a day late: a way that would not be walked by the time the next one sets out is walked as much
## quicker as it takes, at most at this child's run (as hurry_home does for the grown).
func _keep_up(p: VillageDirector.Person, day: Array[ScheduleRules.Leg], run: float) -> void:
	for i: int in range(day.size() - 1):
		var leg: ScheduleRules.Leg = day[i]
		var free: float = day[i + 1].depart_s - leg.depart_s
		if free <= 0.0 or leg.travel_s <= free:
			continue
		var key: StringName = StringName("%s>%s" % [leg.from_place, leg.to_place])
		var now: float = p.runs.get(key, p.speed)
		var brisk: float = minf(now * leg.travel_s / free, maxf(run, now))
		leg.travel_s *= now / brisk
		p.runs[key] = brisk


## The legs after `from` wait for the way before them. A child's day does not run past midnight, so nothing is carried round to
## its first leg (a short day of two legs would else be turned back to front).
func _push_on(day: Array[ScheduleRules.Leg], from: int) -> void:
	for i: int in range(from + 1, day.size()):
		day[i].depart_s = maxf(day[i].depart_s, day[i - 1].depart_s + day[i - 1].travel_s)


func _leg(from: StringName, to: StringName, activity: StringName, depart_s: float, speed: float) -> ScheduleRules.Leg:
	var leg: ScheduleRules.Leg = ScheduleRules.Leg.new()
	leg.from_place = from
	leg.to_place = to
	leg.activity = activity
	leg.depart_s = fposmod(depart_s, Clock.tuning.cycle_real_s)
	leg.travel_s = _walk_s(from, to, speed)
	return leg


func _walk_s(from: StringName, to: StringName, speed: float) -> float:
	return ScheduleRules.walk_length(from, to, director._at, director.routes) / maxf(speed, 0.1)


## The leg a day is on at `now_s`: the one that set out last.
func _leg_at(day: Array[ScheduleRules.Leg], now_s: float) -> ScheduleRules.Leg:
	var best: ScheduleRules.Leg = day[0]
	for leg: ScheduleRules.Leg in day:
		if fposmod(now_s - leg.depart_s, Clock.tuning.cycle_real_s) < fposmod(now_s - best.depart_s, Clock.tuning.cycle_real_s):
			best = leg
	return best


## No child sets out on the heels of somebody who leaves the same place (the grown ones' departures stay as they are).
func _space() -> void:
	if _grown_from.is_empty():
		for p: VillageDirector.Person in director._people:
			if p.child:
				continue
			for leg: ScheduleRules.Leg in p.day:
				if leg.travel_s > 0.0:
					var list: PackedFloat32Array = _grown_from.get(leg.from_place, PackedFloat32Array())
					list.append(leg.depart_s)
					_grown_from[leg.from_place] = list
	var from: Dictionary[StringName, PackedFloat32Array] = _grown_from.duplicate(true)
	var cycle: float = Clock.tuning.cycle_real_s
	var gap: float = VillageDirector.SET_OUT_GAP_S
	for p: VillageDirector.Person in kids:
		for i: int in range(p.day.size()):
			var leg: ScheduleRules.Leg = p.day[i]
			if p.dead or leg.travel_s <= 0.0:
				continue
			var list: PackedFloat32Array = from.get(leg.from_place, PackedFloat32Array())
			var at: float = leg.depart_s
			var moved: bool = true
			while moved:
				moved = false
				for other: float in list:
					var apart: float = fposmod(at - other + cycle * 0.5, cycle) - cycle * 0.5
					if absf(apart) < gap - 0.001:
						at = other + gap
						moved = true
			if at != leg.depart_s:
				leg.depart_s = fposmod(at, cycle)
				_push_on(p.day, i)
			list.append(leg.depart_s)
			from[leg.from_place] = list


# --- beside the parent -----------------------------------------------------------------------------------------------

## Whether this child stands (or is going to stand) beside their parent, and at which of the place's spots the parent does.
func mind(p: VillageDirector.Person) -> void:
	var grown: VillageDirector.Person = director._person(parent_of(p.id)) if p.age < LITTLE_UNDER else null
	var near: bool = grown != null and not grown.dead and grown.slot != null and p.slot.to_place != p.home \
			and grown.slot.to_place == p.slot.to_place and _followed(p.slot.to_place, p.slot.activity if p.slot.from_place == p.slot.to_place else &"")
	if near:
		p.beside = grown.spot
		p.beside_place = p.slot.to_place
	p.with_parent = near or (p.with_parent and p.beside_place == p.slot.to_place)      # the parent sets out a moment sooner


## Where a child stands beside whoever has spot `p.beside` of the place.
func beside(p: VillageDirector.Person, place: PlaceDef, own: String = "") -> Vector3:
	var key: String = "%s:%d" % [place.id, p.beside] if own == "" else "%s:%s" % [place.id, own]
	if _beside.has(key):
		return _beside[key]
	var spots: PackedVector3Array = PackedVector3Array([place.position]) if place.room_for <= 1 else director._spots(place)
	var by: Vector3 = spots[(p.beside if own == "" else 0) % spots.size()]
	var taken: PackedVector3Array = PackedVector3Array(spots)
	for id: StringName in director._places:
		var other: PlaceDef = director._places[id]
		if id != place.id and director._flat(other.position, by) < 3.0:
			var held: PackedVector3Array = director._spot_cache.get(id, PackedVector3Array([other.position]))
			taken.append_array(held)
	for at: Vector3 in _beside.values():
		taken.append(at)
	var space: PhysicsDirectSpaceState3D = director.get_world_3d().direct_space_state
	var body: CapsuleShape3D = CapsuleShape3D.new()
	body.radius = BESIDE_R
	body.height = 1.0
	var query: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	query.shape = body
	query.collision_mask = Layers.WORLD | Layers.DOOR | Layers.PIT
	var found: Vector3 = by + Vector3(BESIDE_RINGS[0], 0.0, 0.0)
	var done: bool = false
	for ring: float in BESIDE_RINGS:
		for i: int in range(BESIDE_PER_RING):
			if done:
				break
			var a: float = place.facing + PI * 0.5 + TAU * float(i) / float(BESIDE_PER_RING)
			var at: Vector3 = by + Vector3(sin(a), 0.0, cos(a)) * ring
			var down: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(at + Vector3.UP, at + Vector3.DOWN, Layers.WORLD)
			var floor_hit: Dictionary = space.intersect_ray(down)
			if not floor_hit.is_empty():
				var point: Vector3 = floor_hit["position"]
				if absf(point.y - by.y) > VillageDirector.SPOT_FLOOR_M:
					continue
				at.y = point.y
			query.transform = Transform3D(Basis.IDENTITY, at + Vector3.UP * 0.95)
			if not space.intersect_shape(query, 1).is_empty() or not director._fits_from(space, query, by, at):
				continue
			var crowded: bool = false
			for other: Vector3 in taken:
				crowded = crowded or director._flat(other, at) < BESIDE_APART_M
			if not crowded:
				found = at
				done = true
	_beside[key] = found
	return found


## The clips of what a child does: nothing of a grown person's work.
func acts(p: VillageDirector.Person, activity: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if p.with_parent and activity != &"pray":
		activity = &"play"
	var listed: Array = ACTS.get(activity, [&"idle", &"act_talk"])
	out.assign(listed)
	return out


# --- their bodies ----------------------------------------------------------------------------------------------------

## After the body of its band has been fitted as a grown one is (VillageDirector.dress_body): the year's size on model, capsule
## and navigation agent together, before it is in the tree.
func fit(a: CombatActor, age: int) -> void:
	var k: float = scale_of(age)
	var model: Node3D = a.get_node("Model") as Node3D
	model.scale *= k
	var shape: CollisionShape3D = a.get_node("Body") as CollisionShape3D
	var capsule: CapsuleShape3D = shape.shape as CapsuleShape3D
	capsule.height *= k                                 # its radius stays the villager's: a smaller one catches on the thresholds
	shape.position.y *= k
	var agent: NavigationAgent3D = a.get_node_or_null("NavigationAgent3D") as NavigationAgent3D
	if agent != null:
		agent.height *= k
	a.walk_rate_max = WALK_RATE_MAX


## The archetype of a child in this body: walking and running by the length of its legs, heights by its head. The legs, as a
## share of the library's, are given back. The run is slowed with them, so the run clip needs no quicker steps of its own.
func size_archetype(arch: ArchetypeDef, body: StringName, age: int) -> float:
	var size: Vector2 = VillageLooks.size_of(body)
	var k: float = scale_of(age)
	var legs: float = size.x * k
	var height: float = size.y / VillageLooks.HEAD_REF_M * k
	arch.models = [] as Array[PackedScene]
	arch.model_candidates = [] as Array[String]
	arch.walk_speed *= legs
	arch.run_speed *= legs
	arch.flee_speed *= legs
	arch.body_radius *= height
	arch.body_height *= height
	arch.eye_height *= height
	arch.stagger_step_m *= legs
	var gaits: Dictionary[StringName, float] = {}
	for gait: StringName in arch.gait_speeds:
		gaits[gait] = arch.gait_speeds[gait] * legs
	arch.gait_speeds = gaits
	return legs
