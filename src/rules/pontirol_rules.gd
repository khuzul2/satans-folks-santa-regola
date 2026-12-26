class_name PontirolRules
extends RefCounted
## The moving stone, pure (game-design.md 3): where Pontirol starts, the draw at Compline, and what the player could see.

const PLACES: int = 4
const HALF_ANGLE_MAX: float = 1.55      # radians: a grown frustum stays short of a half space


## Where he stands in a valley until he first moves. No stream is drawn from.
static func start_place(valley_seed: int) -> int:
	return posmod(hash([valley_seed, "pontirol_start"]), PLACES)


## The draw of one Compline: the place he sets out for, or -1 when he stays.
static func draw_move(rng: RandomNumberGenerator, from: int, chance: float) -> int:
	var goes: bool = rng.randf() < chance
	var step: int = rng.randi_range(1, PLACES - 1)
	return (from + step) % PLACES if goes else -1


## True when the ball round `at` reaches into the camera's frustum grown by `margin` (radians).
static func in_frustum(eye: Transform3D, tan_h: float, tan_v: float, at: Vector3, radius: float, margin: float) -> bool:
	var local: Vector3 = eye.affine_inverse() * at
	var depth: float = -local.z
	var h: float = minf(atan(tan_h) + margin, HALF_ANGLE_MAX)
	var v: float = minf(atan(tan_v) + margin, HALF_ANGLE_MAX)
	return absf(local.x) * cos(h) - depth * sin(h) <= radius and absf(local.y) * cos(v) - depth * sin(v) <= radius


## True when the player could notice the stone there: so near that a back turned does not help, or in the grown frustum
## and not too far off. Walls and hills are not trusted to hide anything.
static func noticed(eye: Transform3D, tan_h: float, tan_v: float, at: Vector3, radius: float, tuning: NamedStonesTuning) -> bool:
	var d: float = eye.origin.distance_to(at) - radius
	if d < tuning.near_m:
		return true
	return d <= tuning.sight_max_m and in_frustum(eye, tan_h, tan_v, at, radius, deg_to_rad(tuning.view_margin_deg))
