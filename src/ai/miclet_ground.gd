class_name MicletGround
extends RefCounted
## The world as the haunting asks about it: the ground, where a wolf can stand, what a sight line crosses and what is behind.
## Trunks, rocks and houses are solid (Layers.WORLD); bushes, saplings and pine crowns are not, so their places are read
## from the vegetation. Tests give a flat stand-in.

const CELL_M: float = 8.0
const SLICE: Rect2 = Rect2(-120.0, -120.0, 368.0, 436.0)          # the built valley, a little inside its edge
const STAND_RADIUS_M: float = 1.1
const BODY_HEIGHTS: Array[float] = [0.85, 0.5]                    # back and belly
## Species name prefix -> the radius at scale 1 that hides a wolf.
const COVER: Dictionary[String, float] = {"pine": 1.3, "sapling": 0.6, "bush": 0.8, "gnarled": 1.0, "fallen-log": 0.8}

var world: World3D
var field: HeightField
var _cover: Dictionary[Vector2i, PackedVector3Array] = {}          # cell -> (x, z, radius)
var _cover_read: bool = false


static func make(p_world: World3D) -> MicletGround:
	var g: MicletGround = MicletGround.new()
	g.world = p_world
	g.field = HeightField.shared()
	return g


## Reads the cover plants of the vegetation under `root`, once.
func read_cover(root: Node) -> void:
	if _cover_read:
		return
	for n: Node in root.find_children("*", "VegetationField", true, false):
		var veg: VegetationField = n as VegetationField
		for prefix: String in COVER:
			for p: Vector3 in veg.positions_of(prefix):
				add_cover(Vector2(p.x, p.z), COVER[prefix])
		_cover_read = true


func add_cover(at: Vector2, radius: float) -> void:
	var key: Vector2i = Vector2i(floori(at.x / CELL_M), floori(at.y / CELL_M))
	var list: PackedVector3Array = _cover.get(key, PackedVector3Array())
	list.append(Vector3(at.x, at.y, radius))
	_cover[key] = list


func ground_y(x: float, z: float) -> float:
	return field.height_at(x, z) if field != null else 0.0


func standable(p: Vector3, slope_max_deg: float) -> bool:
	if not SLICE.has_point(Vector2(p.x, p.z)) or (field != null and field.is_hole_at(p.x, p.z)):
		return false
	var dx: float = ground_y(p.x + 1.0, p.z) - ground_y(p.x - 1.0, p.z)
	var dz: float = ground_y(p.x, p.z + 1.0) - ground_y(p.x, p.z - 1.0)
	if rad_to_deg(atan(Vector2(dx, dz).length() * 0.5)) > slope_max_deg:
		return false
	if _covered(Vector2(p.x, p.z), Vector2(p.x, p.z), STAND_RADIUS_M):
		return false
	var shape: SphereShape3D = SphereShape3D.new()
	shape.radius = STAND_RADIUS_M
	var q: PhysicsShapeQueryParameters3D = PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3(0.0, STAND_RADIUS_M + 0.4, 0.0))
	q.collision_mask = Layers.WORLD
	return world.direct_space_state.intersect_shape(q, 1).is_empty()


## True when nothing stands between the eye and the wolf at `feet`.
func visible(eye: Vector3, feet: Vector3) -> bool:
	for h: float in BODY_HEIGHTS:
		if _ray(eye, feet + Vector3(0.0, h, 0.0)):
			return false
	var from: Vector2 = Vector2(eye.x, eye.z)
	var to: Vector2 = Vector2(feet.x, feet.z)
	return not _covered(from + (to - from).normalized() * 2.0, to, 0.0)


## How far the sight line runs on past the wolf before it meets something dark, up to `max_m`: the deeper, the more mist
## behind it.
func depth_behind(eye: Vector3, feet: Vector3, max_m: float) -> float:
	var clear_m: float = max_m
	# along the line over its back only: under the belly it is the ground just past it, which fades with the same mist
	var p: Vector3 = feet + Vector3(0.0, BODY_HEIGHTS[0], 0.0)
	var dir: Vector3 = (p - eye).normalized()
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + dir * 0.8, p + dir * max_m, Layers.WORLD)
	var hit: Dictionary = world.direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		clear_m = minf(clear_m, at.distance_to(p))
	var on: Vector2 = Vector2(feet.x - eye.x, feet.z - eye.z).normalized()
	var from: Vector2 = Vector2(feet.x, feet.z)
	var step: float = 1.5
	while step < clear_m:
		if _covered(from + on * step, from + on * minf(step + 4.0, clear_m), 0.0):
			return step
		step += 4.0
	return clear_m


func _ray(from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD)
	return not world.direct_space_state.intersect_ray(q).is_empty()


func _covered(from: Vector2, to: Vector2, extra: float) -> bool:
	var reach: float = 3.0 + extra
	var lo: Vector2 = from.min(to) - Vector2(reach, reach)
	var hi: Vector2 = from.max(to) + Vector2(reach, reach)
	for cx: int in range(floori(lo.x / CELL_M), floori(hi.x / CELL_M) + 1):
		for cz: int in range(floori(lo.y / CELL_M), floori(hi.y / CELL_M) + 1):
			for c: Vector3 in _cover.get(Vector2i(cx, cz), PackedVector3Array()):
				var at: Vector2 = Vector2(c.x, c.y)
				if Geometry2D.get_closest_point_to_segment(at, from, to).distance_to(at) < c.z + extra:
					return true
	return false
