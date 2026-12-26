class_name WindupProfile
extends RefCounted
## The shape of an enemy windup in time (art-direction.md 5.6: anticipation, slow in and slow out; architecture.md 6.5).
## The attack clip is not played at one constant speed to its hit marker: it EASES INTO THE APEX of the windup (the
## frame where the weapon hand is farthest from where it will be at the hit: the readable top), HOLDS there for
## enemy_hold_min_s or more, then STRIKES fast (at least its natural speed), and the hit window opens exactly at
## windup_s. `clip_time(t)` maps the seconds since the attack began to the clip time; Brain drives the TimeScale of
## the ActorAnimator with the slope of that map. MotionLint and the tests read the same numbers.

const SAMPLES: int = 48
const APEX_SAMPLES: int = 64                   # samples of the clip from its start to the end of the hit window
const FALLBACK_APEX_FRAC: float = 0.7           # apex when the hand cannot be measured (creatures without a hand bone)
const CREEP_CLIP_S: float = 0.02                # clip seconds that still pass during the hold, at most: a moving hold, not a freeze...
const CREEP_SPEED: float = 0.12                 # ...drifting at this clip speed. ArchetypeDef.hold_drift asks for more of it: both grow alike
const STRIKE_ACCEL_SHARE: float = 0.3           # the strike picks up speed over this share of its time, then keeps it into the hit window...
const PICK_UP_MIN_S: float = 0.045               # ...and over no less than this
const STRIKE_SHARE: float = 0.6                 # the strike is the last stretch whose hand speed reaches this share of the fastest
const PEAK_TAIL_S: float = 0.2                 # clip seconds measured after the hit window, to see a speed peak that falls behind it
const BURST_SHARE: float = 0.3                 # a burst extends back from its last fast sample while the speed stays above this share of the top
const MIN_STRIKE_DIR_M: float = 0.00001         # a strike direction shorter than this is no direction
const APEX_MIN_FRAC: float = 0.2               # the apex is at least this share of the way to the hit
const HOLD_MAX_SHARE: float = 0.4               # the hold is at most this share of the windup
const CREEP_SHARE: float = 0.15                 # the creep is at most this share of the strike's clip span
const STRIKE_LOOKAHEAD_S: float = 0.08           # the strike's fast burst may start this far after the hit window opens (the hit is early in the blow)
const MIN_STRIKE_CLIP_S: float = 0.04           # the strike covers at least this much clip

static var _rules: MotionRules
static var _measure_cache: Dictionary[String, Vector2] = {}      # "arch/clip/hs/he" -> (apex, peak) in clip seconds

var wind_s: float = 0.5        # windup_s: from the attack's start to the hit window
var hit_s: float = 0.4         # clip seconds of hit_start
var apex_s: float = 0.3        # clip seconds of the apex
var ease_s: float = 0.2        # real seconds: clip start to the apex
var hold_s: float = 0.1        # real seconds at the apex
var strike_s: float = 0.15     # real seconds: apex to the hit
var gather_s: float = 0.05     # real seconds the strike takes to pick up its speed...
var lead_s: float = 0.0        # ...of which these still lie in the hold
var creep_s: float = 0.0       # clip seconds that still pass during the hold (a living hold, not a freeze)


static func rules() -> MotionRules:
	if _rules == null:
		_rules = load("res://content/moves/motion_rules.tres") as MotionRules
	return _rules


## The profile of a windup of `windup_s` seconds over a clip that hits at `hit_clip_s` and peaks at `apex_clip_s`. `drift`: the clip speed of the
## hold (ArchetypeDef.hold_drift).
static func build(windup_s: float, hit_clip_s: float, apex_clip_s: float, r: MotionRules = null, drift: float = CREEP_SPEED) -> WindupProfile:
	var mr: MotionRules = r if r != null else rules()
	var p: WindupProfile = WindupProfile.new()
	p.wind_s = maxf(windup_s, 0.05)
	p.hit_s = maxf(hit_clip_s, 0.05)
	p.apex_s = clampf(apex_clip_s, p.hit_s * APEX_MIN_FRAC, maxf(p.hit_s - MIN_STRIKE_CLIP_S, p.hit_s * APEX_MIN_FRAC))
	var span: float = maxf(p.hit_s - p.apex_s, 0.01)
	p.hold_s = minf(maxf(mr.enemy_hold_min_s, mr.enemy_hold_share * p.wind_s), p.wind_s * HOLD_MAX_SHARE)
	var more: float = drift / CREEP_SPEED
	var budget: float = minf(CREEP_CLIP_S * more, drift * p.hold_s)          # clip seconds that may pass during the hold
	p.creep_s = minf(CREEP_SHARE * more * span, budget)
	var natural_s: float = span - p.creep_s * 0.5                           # ends at the clip's own speed...
	p.strike_s = minf(natural_s, mr.enemy_strike_max_s)                     # ...or faster where that takes too long
	p._pick_up(span, budget)
	p.ease_s = maxf(p.wind_s - p.hold_s - p.strike_s, 0.01)
	return p


## The strike's pick-up, centred on the end of the hold, so that it takes some frames even where the strike itself is only a few (a
## step from rest to full speed makes keys inside the clip jump) and adds nothing to the top speed. What it moves inside the hold comes
## out of the hold's drift.
func _pick_up(span: float, budget: float) -> void:
	gather_s = maxf(STRIKE_ACCEL_SHARE * strike_s, PICK_UP_MIN_S)
	var full: float = maxf(span / strike_s, 1.0) * gather_s                  # clip seconds: top speed times the pick-up's time
	var k: float = 0.5                                                      # share of the pick-up that lies inside the hold
	if full * k * k * k * (1.0 - 0.5 * k) > budget:
		k = pow(budget / full, 1.0 / 3.0)
	lead_s = minf(k * gather_s, maxf(span - creep_s * 0.5 - strike_s + gather_s * 0.5, 0.0))      # never slower than the clip
	k = lead_s / gather_s
	creep_s = clampf(budget - full * k * k * k * (1.0 - 0.5 * k), 0.0, creep_s)


## Clip time (s) reached `t` seconds after the attack began. Its slope is continuous: the ease ends in the hold's slow drift, the drift
## runs into the strike, and the strike gathers speed and keeps it (past windup_s: the speed the hit window begins with).
func clip_time(t: float) -> float:
	if t <= 0.0:
		return 0.0
	var top: float = apex_s - creep_s * 0.5
	var drift: float = creep_s / hold_s
	if t < ease_s:
		var s: float = t / ease_s
		return top * 0.5 * (1.0 - cos(PI * s)) + drift * ease_s * s * s * (s - 1.0)      # slow out of the guard, slow into the apex
	var u: float = t - ease_s
	var r: float = u - (hold_s - lead_s)      # into the strike's pick-up
	if r < 0.0:
		return top + drift * u
	var more: float = strike_speed() - drift
	if r < gather_s:
		var k: float = r / gather_s
		return top + drift * u + more * gather_s * k * k * k * (1.0 - 0.5 * k)
	return top + drift * u + more * (r - gather_s * 0.5)


## The clip speed that carries the playhead from `t` to `t + dt` (what the TimeScale node must be set to).
func speed_at(t: float, dt: float) -> float:
	var d: float = maxf(dt, 0.001)
	return (clip_time(t + d) - clip_time(t)) / d


## Highest clip speed of the ease-in (about its middle).
func ease_peak_speed() -> float:
	return (apex_s - creep_s * 0.5) * PI * 0.5 / ease_s


## Mean clip speed of the ease-in.
func ease_mean_speed() -> float:
	return (apex_s - creep_s * 0.5) / ease_s


## Clip speed (clip seconds per real second) at the end of the strike, its fastest: at least 1 means the blow ends at its natural speed or faster.
func strike_speed() -> float:
	var full_s: float = strike_s - gather_s * 0.5 + lead_s      # the strike's time counted at top speed
	var rest: float = hit_s - apex_s - creep_s * 0.5 - (creep_s / hold_s) * (strike_s - full_s)
	return rest / full_s


# --- measuring the hand ---

## Model-space positions of `tip` (a point in the local frame of `bone`: the far end of a held weapon; zero = the bone itself) at `samples` + 1 evenly spaced clip times from 0 to `upto`.
static func hand_points(skeleton: Skeleton3D, bone: int, anim: Animation, upto: float, samples: int = SAMPLES, tip: Vector3 = Vector3.ZERO) -> PackedVector3Array:
	var tracks: Dictionary[String, Array] = {}        # bone name -> [position track, rotation track, scale track]
	for t: int in range(anim.get_track_count()):
		var kind: int = anim.track_get_type(t)
		if kind != Animation.TYPE_POSITION_3D and kind != Animation.TYPE_ROTATION_3D and kind != Animation.TYPE_SCALE_3D:
			continue
		var name: String = str(anim.track_get_path(t)).get_slice(":", 1)
		if not tracks.has(name):
			tracks[name] = [-1, -1, -1]
		var slot: Array = tracks[name]
		slot[0 if kind == Animation.TYPE_POSITION_3D else (1 if kind == Animation.TYPE_ROTATION_3D else 2)] = t
	var chain: Array[int] = []
	var cur: int = bone
	while cur >= 0:
		chain.push_front(cur)
		cur = skeleton.get_bone_parent(cur)
	var points: PackedVector3Array = PackedVector3Array()
	for s: int in range(samples + 1):
		var at: float = upto * float(s) / float(samples)
		var model: Transform3D = Transform3D.IDENTITY
		for b: int in chain:
			var rest: Transform3D = skeleton.get_bone_rest(b)
			var pos: Vector3 = rest.origin
			var rot: Quaternion = rest.basis.get_rotation_quaternion()
			var sc: Vector3 = rest.basis.get_scale()
			var slot: Array = tracks.get(str(skeleton.get_bone_name(b)), [-1, -1, -1])
			var pos_track: int = slot[0]
			var rot_track: int = slot[1]
			var scale_track: int = slot[2]
			if pos_track >= 0:
				pos = anim.position_track_interpolate(pos_track, at)
			if rot_track >= 0:
				rot = anim.rotation_track_interpolate(rot_track, at)
			if scale_track >= 0:
				sc = anim.scale_track_interpolate(scale_track, at)
			model = model * Transform3D(Basis(rot).scaled(sc), pos)
		points.append(model * tip)
	return points


## Clip time (s) of the apex, from the hand's positions over the clip up to `end` (the end of the hit window, APEX_SAMPLES + 1
## samples). The strike is the fastest stretch of the hand (its direction `d`); the apex is the sample before it, and not after
## `hit` (the start of the hit window), where the hand is farthest back against `d`: the raised axe, the drawn-back fist.
static func apex_of(points: PackedVector3Array, end: float, hit: float) -> float:
	var n: int = points.size() - 1
	if n < 4 or end <= 0.0:
		return hit * FALLBACK_APEX_FRAC
	var peak: int = 1
	var vmax: float = -1.0
	for i: int in range(1, n + 1):
		var v: float = points[i].distance_to(points[i - 1])
		if v > vmax:
			vmax = v
			peak = i
	var last_fast: int = peak
	for i: int in range(peak + 1, mini(n, int(floorf((hit + STRIKE_LOOKAHEAD_S) / end * float(n)))) + 1):
		if points[i].distance_to(points[i - 1]) >= STRIKE_SHARE * vmax:
			last_fast = i
	peak = last_fast
	var d: Vector3 = points[mini(peak + 1, n)] - points[maxi(peak - 2, 0)]
	if d.length() < MIN_STRIKE_DIR_M:
		return hit * FALLBACK_APEX_FRAC
	d = d.normalized()
	var last: int = mini(peak, int(floorf(hit / end * float(n))))
	var best: int = 0
	var low: float = INF
	for i: int in range(0, last + 1):
		var along: float = points[i].dot(d)
		if along < low:
			low = along
			best = i
	return end * float(best) / float(n)


## Clip time (s) of the blow's speed peak in `points`, which cover the clip from 0 to `end`: the fastest sample of the LAST fast burst
## (a stretch of at least STRIKE_SHARE of the top speed), so that a raise faster than the strike does not count as the blow.
static func peak_of(points: PackedVector3Array, end: float) -> float:
	var n: int = points.size() - 1
	var vmax: float = 0.0
	for i: int in range(1, n + 1):
		vmax = maxf(vmax, points[i].distance_to(points[i - 1]))
	var last: int = 1
	for i: int in range(1, n + 1):
		if points[i].distance_to(points[i - 1]) >= STRIKE_SHARE * vmax:
			last = i
	var peak: int = last
	var v_peak: float = points[last].distance_to(points[last - 1])
	var i2: int = last - 1
	while i2 >= 1 and points[i2].distance_to(points[i2 - 1]) >= BURST_SHARE * vmax:
		var v: float = points[i2].distance_to(points[i2 - 1])
		if v > v_peak:
			v_peak = v
			peak = i2
		i2 -= 1
	return end * float(peak) / float(maxi(n, 1))


## Fastest speed (m/s) of the point in the windup AS PLAYED: the samples of `points` (0 to `end`) before `hit`, each at its clip speed times the
## profile's speed there (the raise is slowed by the ease, the strike plays at strike_speed). The blow must be faster than this.
func played_windup_peak(points: PackedVector3Array, end: float) -> float:
	var n: int = points.size() - 1
	var dt: float = end / float(maxi(n, 1))
	var best: float = 0.0
	for i: int in range(1, n + 1):
		var t: float = dt * float(i)
		if t >= hit_s:
			break
		var scale: float = ease_peak_speed() if t < apex_s else _strike_speed_at_clip(t)
		best = maxf(best, points[i].distance_to(points[i - 1]) / dt * scale)
	return best


## The clip speed of the strike as the playhead passes clip time `c`.
func _strike_speed_at_clip(c: float) -> float:
	var lo: float = ease_s + hold_s - lead_s
	var hi: float = wind_s
	for i: int in range(20):
		var mid: float = (lo + hi) * 0.5
		if clip_time(mid) < c:
			lo = mid
		else:
			hi = mid
	return speed_at(lo, 0.002)


## Mean hand speed (m/s) of the fastest stretch of `points`, which cover the clip from 0 to `end`.
static func peak_speed_of(points: PackedVector3Array, end: float) -> float:
	var n: int = points.size() - 1
	var vmax: float = 0.0
	for i: int in range(1, n + 1):
		vmax = maxf(vmax, points[i].distance_to(points[i - 1]))
	return vmax / (end / float(maxi(n, 1)))


## (apex, peak) of `anim` in clip seconds for the hand `bone_name` of `skeleton` and the hit window [hit, win_end], measured on the clip
## up to PEAK_TAIL_S past the window. Cached by archetype, clip and window; without a body: the fallback apex and a peak at the hit.
static func measure(arch_id: StringName, clip: StringName, skeleton: Skeleton3D, bone_name: StringName, tip: Vector3, anim: Animation, hit: float, win_end: float) -> Vector2:
	var key: String = "%s/%s/%.3f/%.3f" % [arch_id, clip, hit, win_end]
	if _measure_cache.has(key):
		return _measure_cache[key]
	var out: Vector2 = Vector2(hit * FALLBACK_APEX_FRAC, hit)
	if skeleton != null and anim != null:
		var bone: int = skeleton.find_bone(bone_name)
		if bone >= 0:
			var end: float = minf(anim.length, win_end + PEAK_TAIL_S)
			var pts: PackedVector3Array = hand_points(skeleton, bone, anim, end, APEX_SAMPLES, tip)
			out = Vector2(apex_of(pts, end, hit), peak_of(pts, end))
	_measure_cache[key] = out
	return out
