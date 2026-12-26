class_name FocusRules
extends RefCounted
## When the far focus blur is on and where it focuses (no nodes, no world): FocusBlur gathers the facts.

const QUIET_STATES: Array[int] = [PlayerFsm.Id.BANDAGE, PlayerFsm.Id.INTERACT, PlayerFsm.Id.RITUAL, PlayerFsm.Id.DIALOGUE, PlayerFsm.Id.EXECUTE]
const NO_PERSON: float = -1.0


class Facts:
	var allowed: bool = true            # the Graphics level has it
	var state: int = PlayerFsm.Id.FREE
	var state_s: float = 0.0            # time in this state
	var danger: bool = false            # an enemy alert or fighting
	var away: bool = false              # the Dream, loading
	var person_m: float = NO_PERSON     # focus distance that keeps the looked-at person sharp
	var person_s: float = 0.0           # time they have been looked at


class Focus:
	var on: bool = false
	var urgent: bool = false            # off the fast way
	var distance_m: float = 0.0


static func decide(f: Facts, t: FocusBlurTuning) -> Focus:
	var out: Focus = Focus.new()
	var quiet: bool = QUIET_STATES.has(f.state)
	if not f.allowed or f.away or f.danger or not (quiet or f.state == PlayerFsm.Id.FREE):
		out.urgent = true
		return out
	if quiet:
		out.on = f.state_s >= t.state_delay_s
		out.distance_m = maxf(t.state_focus_m, f.person_m)
	elif f.person_m > 0.0 and f.person_s >= t.person_dwell_s:
		out.on = true
		out.distance_m = f.person_m
	return out


static func step_amount(amount: float, focus: Focus, delta: float, t: FocusBlurTuning) -> float:
	var seconds: float = t.ease_in_s if focus.on else (t.ease_danger_s if focus.urgent else t.ease_out_s)
	return move_toward(amount, t.amount if focus.on else 0.0, t.amount * delta / maxf(seconds, 0.001))


## How far off the middle of the view the upright person from `feet` to `height` above it is, in degrees: to the point of
## their body at the height where the view passes them. INF when they are further than `range_m` over the ground.
static func view_off_deg(eye: Vector3, forward: Vector3, feet: Vector3, height: float, range_m: float) -> float:
	var flat: float = Vector2(feet.x - eye.x, feet.z - eye.z).length()
	if flat > range_m:
		return INF
	var level: float = Vector2(forward.x, forward.z).length()
	var seen_y: float = eye.y + forward.y * flat / maxf(level, 0.001)
	var point: Vector3 = Vector3(feet.x, clampf(seen_y, feet.y, feet.y + height), feet.z)
	return rad_to_deg(forward.angle_to(point - eye))


## The focus distance that keeps the whole person sharp: past their furthest end along the view, plus the margin.
static func person_focus_m(eye: Vector3, forward: Vector3, feet: Vector3, height: float, margin_m: float) -> float:
	var head: Vector3 = feet + Vector3.UP * height
	var flat: float = Vector2(feet.x - eye.x, feet.z - eye.z).length()
	return maxf(flat, maxf(forward.dot(feet - eye), forward.dot(head - eye))) + margin_m
