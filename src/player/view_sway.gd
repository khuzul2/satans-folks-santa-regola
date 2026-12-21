class_name ViewSway
extends RefCounted
## The procedural layer of the first-person weapon, added last (architecture.md 6.2): the weapon trails the view when it
## turns, drifts against the walking velocity, bobs with the feet and breathes; a hit pushes it back through a spring.
## Pure: numbers in, a camera-space offset transform out.

var feel: CombatFeel
var _look: Vector2 = Vector2.ZERO      # lag of the weapon behind the view: x right, y up (m)
var _drift: Vector3 = Vector3.ZERO
var _roll: float = 0.0
var _phase: float = 0.0
var _clock: float = 0.0
var _bob: float = 0.0                   # eased amount of bob
var _rc_pos: Vector3 = Vector3.ZERO     # recoil spring
var _rc_vel: Vector3 = Vector3.ZERO
var _rc_pitch: float = 0.0
var _rc_pitch_vel: float = 0.0


func _init(c: CombatFeel) -> void:
	feel = c


## A landed blow: the weapon is thrown back and its tip kicks up. `strength` 1 is a normal hit.
func recoil(strength: float) -> void:
	_rc_vel += Vector3(0.0, 0.0, feel.recoil_back_m * 14.0) * strength
	_rc_pitch_vel += deg_to_rad(feel.recoil_pitch_deg) * 14.0 * strength


## `look`: the view turn of this frame (yaw left positive, pitch up positive, radians). `local_vel`: velocity in the
## body frame. `ground_speed`: m/s. `walk_speed` normalises the bob.
func tick(delta: float, look: Vector2, local_vel: Vector3, ground_speed: float, grounded: bool, walk_speed: float) -> Transform3D:
	_clock += delta
	var k: float = 1.0 - exp(-feel.sway_follow * delta)
	_look += Vector2(look.x, -look.y) * feel.sway_look_m_per_rad
	_look = _look.limit_length(feel.sway_look_max_m)
	_roll += look.x * deg_to_rad(feel.sway_look_roll_deg_per_rad)
	_look = _look.lerp(Vector2.ZERO, k)
	_roll = lerpf(_roll, 0.0, k)
	var want_drift: Vector3 = Vector3(-local_vel.x, 0.0, local_vel.z) * feel.sway_vel_m_per_ms
	_drift = _drift.lerp(want_drift, k)
	var moving: float = clampf(ground_speed / maxf(walk_speed, 0.1), 0.0, 1.6) if grounded else 0.0
	_bob = lerpf(_bob, moving, 1.0 - exp(-8.0 * delta))
	_phase += delta * feel.bob_hz_per_ms * ground_speed if grounded else 0.0
	# P3-K: the dip is sin squared, not |sin|: the absolute value has a cusp at every footfall (the wrist's speed flipped sign there: it showed as a snap at 60 fps)
	var bob: Vector3 = Vector3(sin(PI * _phase) * feel.bob_x_m, -sin(PI * _phase) * sin(PI * _phase) * feel.bob_y_m, 0.0) * _bob
	var breathe: float = sin(_clock * TAU * feel.breathe_hz) * feel.breathe_m
	# Recoil spring, semi-implicit.
	_rc_vel += (-feel.recoil_stiffness * _rc_pos - feel.recoil_damping * _rc_vel) * delta
	_rc_pos += _rc_vel * delta
	_rc_pitch_vel += (-feel.recoil_stiffness * _rc_pitch - feel.recoil_damping * _rc_pitch_vel) * delta
	_rc_pitch += _rc_pitch_vel * delta
	var pos: Vector3 = Vector3(_look.x, _look.y + breathe, 0.0) + _drift + bob + _rc_pos
	var roll: float = _roll + sin(PI * _phase) * deg_to_rad(feel.bob_roll_deg) * _bob
	var basis: Basis = Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, _rc_pitch)
	return Transform3D(basis, pos)
