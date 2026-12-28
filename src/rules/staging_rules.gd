class_name StagingRules
extends RefCounted
## Pure rules of the staged moments (StagingTuning): the talk's push-in, where its key light stands, and the player's death view.


## Progress 0..1 of the push-in, one step on: in over talk_in_s, out over talk_out_s.
static func step_push(p: float, talking: bool, delta: float, t: StagingTuning) -> float:
	if talking:
		return move_toward(p, 1.0, delta / maxf(t.talk_in_s, 0.01))
	return move_toward(p, 0.0, delta / maxf(t.talk_out_s, 0.01))


static func ease_of(p: float) -> float:
	return smoothstep(0.0, 1.0, clampf(p, 0.0, 1.0))


## What Settings.fov is multiplied by; exactly 1.0 when there is no push-in.
static func fov_factor(p: float, t: StagingTuning) -> float:
	return 1.0 if p <= 0.0 else lerpf(1.0, t.talk_fov_factor, ease_of(p))


## 0..1: how dark it is for the key light. `night` is the night glow weight of the hour.
static func key_darkness(night: float, indoors: bool, dreaming: bool, t: StagingTuning) -> float:
	if dreaming:
		return 1.0
	return clampf(maxf(night, t.key_indoor_day_share if indoors else 0.0), 0.0, 1.0)


## The direction from the head to the key light. `lamp` is the lit lamp it takes its side from, Vector3.INF for the moon.
static func key_direction(head: Vector3, eye: Vector3, lamp: Vector3, t: StagingTuning) -> Vector3:
	var front: Vector3 = (eye - head).normalized()
	var right: Vector3 = Vector3.UP.cross(front).normalized()
	var up: Vector3 = front.cross(right).normalized()
	var off: float = deg_to_rad(t.key_moon_off_axis_deg)
	var clock: float = deg_to_rad(t.key_moon_clock_deg)
	if lamp.is_finite():
		var to: Vector3 = (lamp - head).normalized()
		off = clampf(front.angle_to(to), deg_to_rad(t.key_off_axis_min_deg), deg_to_rad(t.key_off_axis_max_deg))
		var side: Vector2 = Vector2(to.dot(right), to.dot(up))
		if side.length() > 0.05:
			var most: float = deg_to_rad(t.key_clock_max_deg)
			clock = clampf(atan2(side.x, side.y), -most, most)
	return front * cos(off) + (right * sin(clock) + up * cos(clock)) * sin(off)


## 0..1 of the sink to the ground, `dead_s` after the death.
static func death_sink(dead_s: float, t: StagingTuning) -> float:
	return ease_of((dead_s - t.death_sink_delay_s) / maxf(t.death_sink_s, 0.01))


## 0..1 of the turn towards the killer.
static func death_turn(dead_s: float, t: StagingTuning) -> float:
	return ease_of((dead_s - t.death_sink_delay_s) / maxf(t.death_turn_s, 0.01))


## The head's height over the player's feet when it lies: death_eye_m over the floor under it (never under the feet).
static func death_eye_height(feet_y: float, floor_y: float, t: StagingTuning) -> float:
	return maxf(floor_y - feet_y, 0.0) + t.death_eye_m


## (yaw, pitch) at the end of the turn from the look at death towards `target`, the yaw by no more than death_turn_max_deg.
static func death_look(yaw: float, pitch: float, eye: Vector3, target: Vector3, t: StagingTuning) -> Vector2:
	var to: Vector3 = target - eye
	var flat: float = Vector2(to.x, to.z).length()
	var turn: float = 0.0
	if flat > 0.05:
		var most: float = deg_to_rad(t.death_turn_max_deg)
		turn = clampf(wrapf(atan2(-to.x, -to.z) - yaw, -PI, PI), -most, most)
	var limit: float = deg_to_rad(t.death_pitch_max_deg)
	return Vector2(yaw + turn, clampf(atan2(to.y, flat), minf(-limit, pitch), maxf(limit, pitch)))
