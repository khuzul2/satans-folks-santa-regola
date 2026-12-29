class_name DogRules
extends RefCounted
## The pure rules of the village's dogs (VillageDogs): what a dog makes of the player at an hour and a distance, gaits, turning,
## barking, the noise it makes. Metres, seconds, radians. Hours and headings are CritterRules'.

enum React { NONE, LOOK, GREET, STARE, BACK_OFF, WAKE }
enum Gait { WALK, TROT, RUN }


## What one dog makes of the player `distance` m off. By night only waking counts (`ready_to_wake`: it has not just been
## barking); by day blood on the player comes before friendliness.
static func react(night: bool, distance: float, sneaking: bool, bloody: bool, ready_to_wake: bool, t: VillageDogsTuning) -> React:
	if night:
		if ready_to_wake and distance <= wake_reach(sneaking, t):
			return React.WAKE
		return React.NONE
	if bloody:
		if distance <= t.back_off_m:
			return React.BACK_OFF
		if distance <= t.stare_m:
			return React.STARE
	if distance <= t.greet_m and not bloody:
		return React.GREET
	return React.LOOK if distance <= t.look_m else React.NONE


static func wake_reach(sneaking: bool, t: VillageDogsTuning) -> float:
	return t.wake_sneak_m if sneaking else t.wake_m


## The noise a dog's alarm makes for those who hear: 0 is none.
static func alarm_noise(t: VillageDogsTuning) -> float:
	return maxf(t.alarm_noise_m, 0.0)


## Whether a bark at night goes on: the player still near and the time not up.
static func keeps_barking(player_m: float, since_wake_s: float, t: VillageDogsTuning) -> bool:
	return player_m <= t.bark_stay_m and since_wake_s < t.bark_most_s


## Seconds into the clip's run at which the `k`th opening of the mouth comes (from 0), with `at` the openings within one loop.
static func mouth_s(k: int, at: Vector2, loop_s: float) -> float:
	@warning_ignore("integer_division")
	var loops: int = k / 2
	return float(loops) * loop_s + (at.x if k % 2 == 0 else at.y)


## The gait for a ground speed; `was` holds a little past the change, so that it does not flicker.
static func gait_for(speed: float, was: Gait, t: VillageDogsTuning) -> Gait:
	var up_trot: float = t.trot_from_mps * (1.0 if was == Gait.WALK else 0.9)
	var up_run: float = t.run_from_mps * (1.0 if was != Gait.RUN else 0.9)
	if speed >= up_run:
		return Gait.RUN
	return Gait.TROT if speed >= up_trot else Gait.WALK


## The clip's rate at which no foot slides.
static func clip_rate(speed: float, clip_mps: float) -> float:
	return speed / clip_mps


## rad/s a dog going `speed` can turn: a circle of `radius_m`, never slower than `least`.
static func turn_rate(speed: float, radius_m: float, least: float) -> float:
	return maxf(speed / radius_m, least)


## The speed wanted with `left` m to go and the way `off` radians off the heading: slower into a turn, down to nothing at the end.
static func approach_speed(top: float, left: float, off: float, decel: float, creep: float) -> float:
	var s: float = top * clampf(cos(off), 0.0, 1.0)
	s = minf(s, sqrt(2.0 * decel * maxf(left, 0.0)))
	return maxf(s, minf(creep, top))
