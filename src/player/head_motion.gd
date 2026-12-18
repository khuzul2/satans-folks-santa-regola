class_name HeadMotion
extends RefCounted
## Procedural first-person head motion (PM1-W1): one smooth dip per footfall, a sway and roll per stride, a
## spring-damped landing dip. Pure maths, no nodes: Player.update_head feeds it and applies the result.
##
## `phase` counts steps (one unit = one footfall, the low point of the dip). It is driven by distance
## walked over the step length, so the step rate follows the speed (about 2.1 Hz walking, 2.6 Hz
## sprinting) and never the frame rate. The intensity `level` (the dip depth in metres) is a critically
## damped spring toward the speed's target, so starting, stopping and leaving the floor never snap.

var tuning: PlayerTuning
var scale: float = 1.0           # the Head bob setting: 0 off, 0.5 reduced, 1 full
var phase: float = 0.0           # steps walked, continuous
var phase_prev: float = 0.0      # the phase one tick ago (the lantern interpolates between the two)
var level: float = 0.0           # current dip depth (m)
var offset: Vector3 = Vector3.ZERO   # head position offset from the eye height (x sway, y bob and landing)
var roll: float = 0.0            # radians
var speed_now: float = 0.0       # the last speed fed in

var _level_vel: float = 0.0
var _dip: float = 0.0            # landing dip, metres down
var _dip_vel: float = 0.0
var _dip_goal: float = 0.0
var _dip_hold: float = 0.0


func _init(t: PlayerTuning) -> void:
	tuning = t


## Step length (m) at `speed`: the stride table of the tuning, blended by speed (crouch, walk, sprint).
func step_length(speed: float) -> float:
	var t: PlayerTuning = tuning
	if speed <= t.crouch_speed:
		return t.stride_crouch
	if speed <= t.walk_speed:
		return lerpf(t.stride_crouch, t.stride_walk, (speed - t.crouch_speed) / (t.walk_speed - t.crouch_speed))
	return lerpf(t.stride_walk, t.stride_sprint, clampf((speed - t.walk_speed) / (t.sprint_speed - t.walk_speed), 0.0, 1.0))


## Dip depth (m) the speed asks for.
func level_for(speed: float) -> float:
	var t: PlayerTuning = tuning
	if speed <= t.crouch_speed:
		return t.bob_dip_crouch * clampf(speed / t.crouch_speed, 0.0, 1.0)
	if speed <= t.walk_speed:
		return lerpf(t.bob_dip_crouch, t.bob_dip_walk, (speed - t.crouch_speed) / (t.walk_speed - t.crouch_speed))
	return lerpf(t.bob_dip_walk, t.bob_dip_sprint, clampf((speed - t.walk_speed) / (t.sprint_speed - t.walk_speed), 0.0, 1.0))


## Landing: the head is pulled down by a critically damped spring toward the dip, held a moment, then let go
## (smooth in, smooth out: no snap, no overshoot).
func land(fall_speed: float) -> void:
	var peak: float = minf(fall_speed * tuning.landing_dip_per_speed, tuning.landing_dip_max)
	_dip_goal = minf(peak * 1.25, tuning.landing_dip_max)   # the spring only gets most of the way in the hold time
	_dip_hold = tuning.landing_hold_s


## One tick. `moving` is true while the feet carry the body (on the floor or within the head coyote
## time) at `speed` m/s. Returns the footfalls (phase integers crossed) of this tick.
func advance(delta: float, speed: float, moving: bool) -> int:
	phase_prev = phase
	speed_now = speed
	var count: int = 0
	var goal: float = 0.0
	if moving and speed > tuning.bob_min_speed:
		goal = level_for(speed)
		var before: float = floorf(phase)
		phase += speed * delta / step_length(speed)
		count = int(floorf(phase) - before)
	else:
		# Stopping: finish the step in progress at a slow walk so the head lands on a footfall.
		var nxt: float = ceilf(phase)
		if nxt - phase > 0.001:
			phase = minf(phase + tuning.bob_settle_speed * delta / tuning.stride_walk, nxt)
	_spring(goal, delta)
	_dip_spring(delta)
	var k: float = scale
	var rel: float = clampf(level / maxf(tuning.bob_dip_walk, 0.0001), 0.0, 1.6)
	var y: float = -0.5 * level * cos(TAU * phase)                        # low at every footfall
	var x: float = tuning.bob_sway * rel * cos(PI * phase)                # one sway per stride
	roll = deg_to_rad(tuning.bob_roll_deg) * rel * cos(PI * phase) * k
	offset = Vector3(x * k, (y - _dip) * k, 0.0)
	return count


func _spring(goal: float, delta: float) -> void:
	var w: float = 4.75 / maxf(tuning.bob_ease_s, 0.01)                   # critically damped, ~95 % in bob_ease_s
	var accel: float = w * w * (goal - level) - 2.0 * w * _level_vel
	_level_vel += accel * delta
	level = maxf(level + _level_vel * delta, 0.0)


func _dip_spring(delta: float) -> void:
	if _dip_hold > 0.0:
		_dip_hold -= delta
		if _dip_hold <= 0.0:
			_dip_goal = 0.0
	var w: float = TAU * tuning.landing_spring_hz
	var accel: float = w * w * (_dip_goal - _dip) - 2.0 * w * _dip_vel
	_dip_vel += accel * delta
	_dip += _dip_vel * delta
	if _dip_goal == 0.0 and absf(_dip) < 0.00005 and absf(_dip_vel) < 0.001:
		_dip = 0.0
		_dip_vel = 0.0


## 0 (still) to ~1 (a walk): how much the body is swinging, for the lantern.
func intensity() -> float:
	return clampf(level / maxf(tuning.bob_dip_walk, 0.0001), 0.0, 1.6)
