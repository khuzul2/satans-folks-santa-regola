class_name MicletView
extends RefCounted
## What the haunting knows of the player at one moment (MicletDirector): the eye, where it looks and what it carries.

var eye: Transform3D = Transform3D.IDENTITY       # the camera: -Z is where the player looks
var tan_h: float = 1.37                           # tangent of half the horizontal and vertical field of view
var tan_v: float = 0.77
var screen_h_px: float = 1080.0
var lantern_lit: bool = false
var blocked: bool = false                         # indoors, a wave, the Dream: nothing shows, and what stands there goes


## True when `p` is inside the view, widened by `margin_rad` to each side.
func sees(p: Vector3, margin_rad: float = 0.0) -> bool:
	var q: Vector3 = eye.affine_inverse() * p
	if q.z >= 0.0:
		return false
	return absf(atan2(q.x, -q.z)) <= atan(tan_h) + margin_rad and absf(atan2(q.y, -q.z)) <= atan(tan_v) + margin_rad


## Angle over the ground between where the player looks and `p`, radians.
func bearing_to(p: Vector3) -> float:
	var f: Vector3 = -eye.basis.z
	var d: Vector3 = p - eye.origin
	return absf(Vector2(f.x, f.z).angle_to(Vector2(d.x, d.z)))
