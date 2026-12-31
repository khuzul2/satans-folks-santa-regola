class_name YardGround
extends AmbushGround
## The practice yard (scenes/arenas/combat_arena): flat, walled, its numbers in AmbushTuning's yard_*.

const GROUND_TOP_M: float = 0.25
const RAY_TOP_M: float = 6.0
const RAY_BOTTOM_M: float = -1.0

var _tuning: AmbushTuning


func bind(d: WaveDirector) -> void:
	super.bind(d)
	_tuning = d.tuning


func tuned() -> AmbushTuning:
	if _tuning == null:
		_tuning = AmbushTuning.load_default()
	return _tuning


func holds(p: Vector3) -> bool:
	var t: AmbushTuning = tuned()
	return not (p.x < t.yard_min_x + 1.0 or p.x > t.yard_max_x - 1.0 or p.z < t.yard_min_z + 1.0 or p.z > t.yard_max_z - 1.0)


func clamp_to(p: Vector3) -> Vector3:
	var t: AmbushTuning = tuned()
	return Vector3(clampf(p.x, t.yard_min_x + 1.0, t.yard_max_x - 1.0), p.y, clampf(p.z, t.yard_min_z + 1.0, t.yard_max_z - 1.0))


func ground_at(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	return probe(space, p)


static func probe(space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(Vector3(p.x, RAY_TOP_M, p.z), Vector3(p.x, RAY_BOTTOM_M, p.z), Layers.WORLD)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.INF
	var at: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	if at.y > GROUND_TOP_M or n.y < 0.9:
		return Vector3.INF
	return Vector3(at.x, at.y + 0.05, at.z)


## A point of the yard's edge (inset), `u` 0..1 once round.
func far_point(u: float, _centre: Vector3, _rng: RandomNumberGenerator) -> Vector3:
	var t: AmbushTuning = tuned()
	var x0: float = t.yard_min_x + t.edge_inset_m
	var x1: float = t.yard_max_x - t.edge_inset_m
	var z0: float = t.yard_min_z + t.edge_inset_m
	var z1: float = t.yard_max_z - t.edge_inset_m
	var w: float = x1 - x0
	var h: float = z1 - z0
	var s: float = u * 2.0 * (w + h)
	if s < w:
		return Vector3(x0 + s, 0.0, z0)
	s -= w
	if s < h:
		return Vector3(x1, 0.0, z0 + s)
	s -= h
	if s < w:
		return Vector3(x1 - s, 0.0, z1)
	s -= w
	return Vector3(x0, 0.0, z1 - s)


## No wall or crate between `from` and `to` at knee height: a gate in a walled nook, or behind the platform, would hold the horde in.
func open_to(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, Vector3(to.x, from.y + 0.5, to.z), Layers.WORLD)
	return space.intersect_ray(q).is_empty()


func clear_round(space: PhysicsDirectSpaceState3D, p: Vector3, radius_m: float) -> bool:
	return probe_clear(space, p, radius_m)


## No wall, crate or post within `radius_m` at knee and chest height (a grave is dug in the open).
static func probe_clear(space: PhysicsDirectSpaceState3D, p: Vector3, radius_m: float) -> bool:
	for h: float in [0.4, 1.2]:
		for i: int in range(8):
			var a: float = TAU * float(i) / 8.0
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + Vector3(0.0, h, 0.0), p + Vector3(cos(a) * radius_m, h, sin(a) * radius_m), Layers.WORLD)
			if not space.intersect_ray(q).is_empty():
				return false
	return true
