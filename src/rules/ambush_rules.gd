class_name AmbushRules
extends RefCounted
## How many ambushes a night brings, when, which wave and where (game-design.md 8.8). Pure: values in, values out, and
## every draw comes from the generator handed in.

# Wave ids: the AmbushType ids of content/rules/ambush_tuning.tres.
const STRAW: StringName = &"straw"
const PENITENTS: StringName = &"penitents"
const MOB: StringName = &"mob"
const REVIVED: StringName = &"revived"
const STRUCK: StringName = &"struck"
const RED_EYES: StringName = &"red_eyes"
const SISTERS: StringName = &"sisters"
const BRIGANDS: StringName = &"brigands"

# Regions of the valley.
const CORE: StringName = &"core"                    # the village core
const EDGE: StringName = &"edge"                    # the village edge and fields
const GRAVEYARD: StringName = &"graveyard"
const SOUTH: StringName = &"south"                  # south road and crossroads
const SOUTH_EAST: StringName = &"south_east"        # south-east woods and manor
const NORTH: StringName = &"north"                  # north woods and cave path
const NORTH_WEST: StringName = &"north_west"        # north-west woods and Mestema's hut
const EAST: StringName = &"east"                    # east and the hunter's hut

# Causes of the Mob; a third kind of key is AmbushContext.evidence_key itself.
const CAUSE_STATUS: StringName = &"status"
const CAUSE_EXPOSED: StringName = &"exposed"


static func night_key(run: int, day: int) -> int:
	return MicletRules.night_key(run, day)


## The night's count from the row of the Shadow. From the Reckoning on it is the most a night holds.
static func roll_count(shadow: int, rng: RandomNumberGenerator, t: NightTuning) -> int:
	if shadow >= t.reckoning_shadow:
		return t.max_per_night
	if shadow < 1:
		return 0
	var row: PackedInt32Array = t.count_percent[shadow - 1]
	var roll: float = rng.randf() * 100.0
	var upto: float = 0.0
	var last: int = 0
	for count: int in range(row.size()):
		if row[count] <= 0:
			continue
		last = count
		upto += float(row[count])
		if roll < upto:
			break
	return mini(last, t.max_per_night)


## Start and end of the night's window in real seconds since 05:00.
static func window_s(clock: ClockTuning, t: NightTuning) -> Vector2:
	var from: float = ClockRules.seconds_of_hour(t.window_start_hour, clock)
	var to: float = ClockRules.seconds_of_hour(t.window_end_hour, clock)
	if to <= from:
		to += clock.cycle_real_s             # 05:00 is second 0 of the next day
	return Vector2(from, to)


## One slot per ambush, in order: x the start of its slice, y its moment, z the end of the slice. The moment leaves room
## for the longest tell before the slice ends, where the slice is long enough.
static func slots(count: int, rng: RandomNumberGenerator, window: Vector2) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	if count <= 0:
		return out
	var t: NightTuning = load(NightTuning.PATH) as NightTuning
	var length: float = (window.y - window.x) / float(count)
	for i: int in range(count):
		var from: float = window.x + length * float(i)
		var room: float = maxf(length - t.tell_max_s, 0.0)
		out.append(Vector3(from, from + rng.randf() * room, from + length))
	return out


## The end of the slice that holds `moment`, when the window is cut into `count` slices: when a waiting slot lapses.
static func slice_end_s(moment: float, count: int, window: Vector2) -> float:
	if count <= 0:
		return window.y
	var length: float = (window.y - window.x) / float(count)
	var index: int = clampi(floori((moment - window.x) / length), 0, count - 1)
	return window.x + length * float(index + 1)


static func region_at(xz: Vector2, t: NightTuning) -> StringName:
	for a: NightArea in t.areas:
		if a.holds(xz):
			return a.region
	return t.fallback_region


static func _allowed(id: StringName, t: NightTuning) -> bool:
	return t.only_types.is_empty() or t.only_types.has(id)


static func _times(weight: float, table: Dictionary[StringName, float], id: StringName) -> float:
	return weight * table[id] if table.has(id) else weight


## The waves that may be rolled here and now, with their weights. The Mob is never one of them: it is caused.
static func open_types(shadow: int, ctx: AmbushContext, t: NightTuning) -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	var region: StringName = ctx.region if ctx.region != &"" else region_at(ctx.xz, t)
	if not t.weights.has(region):
		return out
	var row: Dictionary = t.weights[region]
	for key: Variant in row:
		var id: StringName = key
		if not t.from_shadow.has(id) or shadow < t.from_shadow[id] or id == ctx.last_type or not _allowed(id, t):
			continue
		if id == RED_EYES and not ctx.sinned_here:
			# before red_eyes_anywhere_shadow only where the player sinned; in the village core always only there
			if region == CORE or shadow < t.red_eyes_anywhere_shadow or ctx.lit:
				continue
		if id == STRUCK and region == CORE and shadow < t.struck_core_shadow:
			continue
		var weight: float = row[key]
		if ctx.bloody:
			weight = _times(weight, t.bloody_weight, id)
		if ctx.loud_s_ago <= t.noise_window_s:
			weight = _times(weight, t.loud_weight, id)
		if ctx.cede_s_ago <= t.cede_window_s:
			weight = _times(weight, t.cede_weight, id)
		if ctx.lit:
			weight = _times(weight, t.lit_weight, id)
		if weight > 0.0:
			out[id] = weight
	return out


static func pick_type(shadow: int, ctx: AmbushContext, rng: RandomNumberGenerator, t: NightTuning) -> StringName:
	var open: Dictionary[StringName, float] = open_types(shadow, ctx, t)
	var total: float = 0.0
	for id: StringName in open:
		total += open[id]
	if total <= 0.0:
		return &""
	var roll: float = rng.randf() * total
	var chosen: StringName = &""
	for id: StringName in open:
		chosen = id
		roll -= open[id]
		if roll < 0.0:
			break
	return chosen


## The cause that may call the Mob now, or &"" (none, not in the village, one already tonight, or the cause still rests).
## Whoever starts the Mob writes the cause to night.mob_key and night.key to night.mob_night.
static func mob_cause(ctx: AmbushContext, night: NightState, t: NightTuning) -> StringName:
	if not _allowed(MOB, t) or not in_village(ctx.xz, t):
		return &""
	if night.mob_night >= 0 and night.mob_night == night.key:
		return &""
	var causes: Array[StringName] = []
	if ctx.evidence_key != &"":
		causes.append(ctx.evidence_key)
	if ctx.trait_exposed:
		causes.append(CAUSE_EXPOSED)
	if ctx.status < 0:
		causes.append(CAUSE_STATUS)
	for cause: StringName in causes:
		if cause == night.mob_key and night.mob_night >= 0 and night.key - night.mob_night <= t.mob_rest_nights:
			continue
		if night.mob_causes.has(cause) and night.key - night.mob_causes[cause] <= t.mob_rest_nights:
			continue
		return cause
	return &""


static func is_consecrated(xz: Vector2, t: NightTuning) -> bool:
	for c: Vector3 in t.consecrated:
		if xz.distance_to(Vector2(c.x, c.y)) <= c.z:
			return true
	return false


static func in_village(xz: Vector2, t: NightTuning) -> bool:
	return xz.distance_to(t.village_centre) <= t.village_radius_m
