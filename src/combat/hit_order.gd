class_name HitOrder
extends RefCounted
## What one physics query found, in an order of the game's own (P3-113). The engine lists the shapes a blow touches as its search tree
## has them, and any body near by, a corpse's arm too, changes that; the first zone listed decided which part a blow counts on.
## Here: the zone the blow is deepest in comes first (it was met first), then the lower part number.

const QUERY_MAX: int = 96        # shapes asked for: enough for a heap of bodies (13 zones each), so the engine leaves none out


## One thing found, with what it is sorted by.
class Met:
	var collider: Object = null
	var depth: float = 0.0           # metres from the blow's line to the skin; less than zero: inside
	var part: int = 0


## The colliders of `found` (of intersect_shape), nearest to the line `from`-`to` through the middle of what strikes first.
static func nearest_first(found: Array[Dictionary], from: Vector3, to: Vector3) -> Array[Object]:
	var met: Array[Met] = []
	for f: Dictionary in found:
		var obj: Object = f["collider"]
		if obj == null:
			continue
		var m: Met = Met.new()
		m.collider = obj
		m.depth = off_line(obj, from, to)
		var zone: HitZone = obj as HitZone
		m.part = zone.part if zone != null else Enums.BodyPart.size()
		met.append(m)
	met.sort_custom(_before)
	var out: Array[Object] = []
	for m: Met in met:
		out.append(m.collider)
	return out


## How far the line `from`-`to` stays off the skin of `obj` (metres); less than zero inside it.
static func off_line(obj: Object, from: Vector3, to: Vector3) -> float:
	var zone: HitZone = obj as HitZone
	if zone != null and zone.get_child_count() > 0 and zone.get_child(0) is CollisionShape3D:
		return AimedPart.line_off_skin(zone, from, to)
	var node: Node3D = obj as Node3D
	if node == null:
		return INF
	return node.global_position.distance_to(Geometry3D.get_closest_point_to_segment(node.global_position, from, to))


## Of the contact pairs `contacts` (of collide_shape, for everything touched at once) the point that lies on `obj`; `fallback` without any.
static func point_on(obj: Object, contacts: Array, fallback: Vector3) -> Vector3:
	var best: Vector3 = fallback
	var best_off: float = INF
	for i: int in range(1, contacts.size(), 2):
		var at: Vector3 = contacts[i]
		var off: float = absf(off_line(obj, at, at))
		if off < best_off:
			best_off = off
			best = at
	return best


static func _before(a: Met, b: Met) -> bool:
	if a.depth != b.depth:
		return a.depth < b.depth
	if a.part != b.part:
		return a.part < b.part
	return a.collider.get_instance_id() < b.collider.get_instance_id()
