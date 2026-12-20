class_name ProjectileRules
extends RefCounted
## Pure ballistics of a projectile (architecture.md 6.1). Gravity pulls down, drag decelerates along the velocity:
##   a = (0, -g x gravity_scale, 0) - drag x |v| x v
## One integration step is shared by the live Projectile, by the aim solver and by the tests, so that what the player
## sees fly is what the solver predicted.

## The state after one step.
class Step:
	var position: Vector3 = Vector3.ZERO
	var velocity: Vector3 = Vector3.ZERO


static func accel(velocity: Vector3, gravity: float, gravity_scale: float, drag: float) -> Vector3:
	return Vector3(0.0, -gravity * gravity_scale, 0.0) - velocity * (velocity.length() * drag)


## Semi-implicit trapezoid step: exact enough for 1/30 s ticks, identical at any rate up to its error.
static func step(position: Vector3, velocity: Vector3, dt: float, gravity: float, gravity_scale: float, drag: float) -> Step:
	var s: Step = Step.new()
	s.velocity = velocity + accel(velocity, gravity, gravity_scale, drag) * dt
	s.position = position + (velocity + s.velocity) * (0.5 * dt)
	return s


## Where a shot fired from `origin` with `velocity` is when it has gone `distance` metres along the horizontal direction
## of the shot: returns {"point": Vector3, "t": float, "speed": float}. Simulated at `dt`.
static func at_distance(origin: Vector3, velocity: Vector3, distance: float, gravity: float, gravity_scale: float,
		drag: float, dt: float = 1.0 / 240.0, max_s: float = 12.0) -> Dictionary:
	var flat: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	var dir: Vector3 = flat.normalized() if flat.length() > 0.0001 else Vector3.FORWARD
	var p: Vector3 = origin
	var v: Vector3 = velocity
	var t: float = 0.0
	while t < max_s:
		var s: Step = step(p, v, dt, gravity, gravity_scale, drag)
		var along: float = (s.position - origin).dot(dir)
		if along >= distance:
			var prev: float = (p - origin).dot(dir)
			var k: float = clampf((distance - prev) / maxf(along - prev, 0.00001), 0.0, 1.0)
			return {"point": p.lerp(s.position, k), "t": t + dt * k, "speed": v.lerp(s.velocity, k).length()}
		p = s.position
		v = s.velocity
		t += dt
	return {"point": p, "t": t, "speed": v.length()}


## The direction to fire from `origin` at `speed` so that the arc passes through `target` (the upward lift gravity and
## drag need). Three corrections of the elevation are enough for any shot this game makes.
static func aim_direction(origin: Vector3, target: Vector3, speed: float, gravity: float, gravity_scale: float, drag: float) -> Vector3:
	var to: Vector3 = target - origin
	var flat: Vector3 = Vector3(to.x, 0.0, to.z)
	var dist: float = flat.length()
	if dist < 0.01:
		return to.normalized() if to.length() > 0.0001 else Vector3.FORWARD
	var fwd: Vector3 = flat / dist
	var elevation: float = atan2(to.y, dist)
	for i: int in range(4):
		var dir: Vector3 = fwd * cos(elevation) + Vector3.UP * sin(elevation)
		var hit: Dictionary = at_distance(origin, dir * speed, dist, gravity, gravity_scale, drag)
		var point: Vector3 = hit["point"]
		var miss: float = target.y - point.y
		if absf(miss) < 0.002:
			break
		elevation += atan2(miss, dist)
		elevation = clampf(elevation, -1.4, 1.4)
	return fwd * cos(elevation) + Vector3.UP * sin(elevation)


## The sway of a held aim: a slow two-axis wander in radians (x: pitch, y: yaw) of size `amplitude_rad`.
static func sway(time_s: float, hz: float, amplitude_rad: float) -> Vector2:
	var w: float = TAU * hz
	return Vector2(sin(time_s * w * 0.83 + 1.3) + 0.5 * sin(time_s * w * 1.9), cos(time_s * w) + 0.5 * sin(time_s * w * 1.61 + 0.7)) \
			* amplitude_rad * 0.62


## Damage and speed of a bow shot at draw fraction `f` (0..1): linear between the weapon's two values.
static func draw_value(low: float, high: float, f: float) -> float:
	return lerpf(low, high, clampf(f, 0.0, 1.0))


## A draw share (0..1) shaped by a power curve: above 1 a short draw gives little, a full one everything.
static func draw_curve(f: float, exponent: float) -> float:
	return pow(clampf(f, 0.0, 1.0), maxf(exponent, 0.01))
