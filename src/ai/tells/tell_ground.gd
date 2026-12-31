class_name TellGround
extends RefCounted
## STAND-IN until part B's AmbushGround (studio/night/plan.md) is merged: every ground question of the tells goes through here.
## It asks `director.ground` when the director has one, else it answers as the yard does today. After the merge, replace the bodies
## by the direct calls (or delete this file and call `director.ground` at its two callers in TellKit and TellCandles).


## The ground at `p`, or Vector3.INF where there is none.
static func ground_at(d: WaveDirector, space: PhysicsDirectSpaceState3D, p: Vector3) -> Vector3:
	var v: Variant = d.get(&"ground")
	if v != null:
		var g: Object = v
		return g.call(&"ground_at", space, p)
	return WaveDirector.ground_at(space, p)


## `p` brought inside the place.
static func clamp_to(d: WaveDirector, p: Vector3) -> Vector3:
	var v: Variant = d.get(&"ground")
	if v != null:
		var g: Object = v
		return g.call(&"clamp_to", p)
	p.x = clampf(p.x, d.tuning.yard_min_x + 1.0, d.tuning.yard_max_x - 1.0)
	p.z = clampf(p.z, d.tuning.yard_min_z + 1.0, d.tuning.yard_max_z - 1.0)
	return p
