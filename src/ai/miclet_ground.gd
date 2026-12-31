class_name MicletGround
extends RefCounted
## The world as the haunting asks about it: the ground, where a wolf can stand, what a sight line crosses and what is behind.
## Trunks, rocks and houses are solid (Layers.WORLD); bushes, saplings and pine crowns are not, so their places are read
## from the vegetation. Tests give a flat stand-in.

const CELL_M: float = 8.0
const SLICE: Rect2 = Rect2(-120.0, -120.0, 368.0, 436.0)          # the built valley, a little inside its edge
const SIDE_M: float = 1.3
const STAND_RADIUS_M: float = 1.1
const BODY_HEIGHTS: Array[float] = [1.5, 0.9]                    # hump and belly
## Species name prefix -> (radius that hides a wolf, height), both at scale 1. Every plant is taken at its own scale: a
## large fern hides a wolf, a small one does not.
const COVER: Dictionary[String, Vector2] = {"pine": Vector2(0.6, 20.0), "sapling": Vector2(2.4, 7.3), "bush": Vector2(0.8, 1.58),
		"gnarled": Vector2(0.9, 16.0), "fern": Vector2(0.45, 0.84), "plant-1": Vector2(0.35, 1.0)}
## No crown a wolf could hide behind: the tall pines (MOOD-10) are bare trunks, and those the rays meet by themselves.
const BARE_TRUNKS: String = "pine-tall"
const FLOATS_PER_PLANT: int = 6                                   # species, x, y, z, yaw, scale
const BEHIND_LIFT_M: float = 0.5

var world: World3D
var field: HeightField
var _cover: Dictionary[Vector2i, PackedVector4Array] = {}          # cell -> (x, z, radius, top)
var _cover_read: bool = false
var _task: int = -1                                              # reading the plants takes about a second: off the main thread


static func make(p_world: World3D) -> MicletGround:
	var g: MicletGround = MicletGround.new()
	g.world = p_world
	g.field = HeightField.shared()
	return g


## Reads the cover plants of the scattered vegetation (the data the VegetationField is built from), once.
func read_cover() -> void:
	finish()
	if not _cover_read:
		_cover_read = true
		_parse_cover()


## The same on a worker thread: nothing may be asked about the cover until cover_ready().
func read_cover_async() -> void:
	if not _cover_read:
		_cover_read = true
		_task = WorkerThreadPool.add_task(_parse_cover)


func cover_ready() -> bool:
	if _task >= 0 and not WorkerThreadPool.is_task_completed(_task):
		return false
	finish()
	return true


## Joins the worker, if one was started.
func finish() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _parse_cover() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(VegetationField.DATA_PATH))
	if not parsed is Dictionary:
		return
	var data: Dictionary = parsed
	var names: Array = JsonUtil.get_array(data, "species")
	for entry: Variant in JsonUtil.get_array(data, "cells"):
		var cell: Dictionary = entry
		var d: Array = JsonUtil.get_array(cell, "d")
		for i: int in range(0, d.size() - FLOATS_PER_PLANT + 1, FLOATS_PER_PLANT):
			var species_name: String = str(names[JsonUtil.to_int(d[i])])
			if species_name.begins_with(BARE_TRUNKS):
				continue
			for prefix: String in COVER:
				if species_name.begins_with(prefix):
					var size: Vector2 = COVER[prefix]
					var scale_of: float = JsonUtil.to_float(d[i + 5])
					var trunk: bool = prefix == "pine"          # a trunk's crown: the radius does not grow with it
					add_cover(Vector2(JsonUtil.to_float(d[i + 1]), JsonUtil.to_float(d[i + 3])), size.x * (1.0 if trunk else scale_of),
							JsonUtil.to_float(d[i + 2]) + size.y * scale_of)


func add_cover(at: Vector2, radius: float, top: float) -> void:
	var key: Vector2i = Vector2i(floori(at.x / CELL_M), floori(at.y / CELL_M))
	var list: PackedVector4Array = _cover.get(key, PackedVector4Array())
	list.append(Vector4(at.x, at.y, radius, top))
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
	if _covered(p + Vector3(0.0, 1.1, 0.0), p + Vector3(0.0, 1.1, 0.0), STAND_RADIUS_M):        # what stands taller than its flank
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
	var body: Vector3 = feet + Vector3(0.0, 0.75, 0.0)
	return not _covered(eye.move_toward(body, 2.0), body, 0.0)


## How much open mist lies behind the wolf, up to `max_m`: the sight line over its back and one to each side of it, each
## measured to the first dark thing. The wider and deeper the gap, the higher; a trunk or wall right behind it keeps it low.
func depth_behind(eye: Vector3, feet: Vector3, max_m: float) -> float:
	var across: Vector3 = Vector3(eye.z - feet.z, 0.0, feet.x - eye.x).normalized() * SIDE_M
	var middle: float = _line_depth(eye, feet, max_m)
	var mean: float = (middle + _line_depth(eye, feet + across, max_m) + _line_depth(eye, feet - across, max_m)) / 3.0
	return minf(mean, middle * 1.25)


func _line_depth(eye: Vector3, feet: Vector3, max_m: float) -> float:
	# over its back only: under the belly it is the ground just past it, which fades with the same mist
	var p: Vector3 = feet + Vector3(0.0, BODY_HEIGHTS[0], 0.0)
	var dir: Vector3 = (p - eye).normalized()
	var clear_m: float = max_m
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(p + dir * 0.8, p + dir * max_m, Layers.WORLD | Layers.SIGHT)
	var hit: Dictionary = world.direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		var at: Vector3 = hit["position"]
		clear_m = minf(clear_m, at.distance_to(p))
	var step: float = 1.5
	while step < clear_m:
		var lift: Vector3 = Vector3(0.0, BEHIND_LIFT_M, 0.0)              # ferns behind it hardly darken: bushes and crowns do
		if _covered(p + dir * step + lift, p + dir * minf(step + 4.0, clear_m) + lift, 0.0):
			return step
		step += 4.0
	return clear_m


func _ray(from: Vector3, to: Vector3) -> bool:
	var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to, Layers.WORLD | Layers.SIGHT)
	return not world.direct_space_state.intersect_ray(q).is_empty()


## True when a plant covers the spot `p` (on the ground) up to `height_m`: nothing can stand in it (an ambush, M3-27).
func thick_at(p: Vector3, height_m: float) -> bool:
	var at: Vector3 = p + Vector3.UP * height_m
	return _covered(at, at, 0.0)


## True when a plant stands on the line and reaches up to it.
func _covered(from: Vector3, to: Vector3, extra: float) -> bool:
	var a: Vector2 = Vector2(from.x, from.z)
	var b: Vector2 = Vector2(to.x, to.z)
	var reach: float = 3.0 + extra
	var lo: Vector2 = a.min(b) - Vector2(reach, reach)
	var hi: Vector2 = a.max(b) + Vector2(reach, reach)
	var off_line: float = reach + CELL_M * 0.71                 # half a cell's diagonal
	for cx: int in range(floori(lo.x / CELL_M), floori(hi.x / CELL_M) + 1):
		for cz: int in range(floori(lo.y / CELL_M), floori(hi.y / CELL_M) + 1):
			var middle: Vector2 = Vector2(cx + 0.5, cz + 0.5) * CELL_M
			if Geometry2D.get_closest_point_to_segment(middle, a, b).distance_squared_to(middle) > off_line * off_line:
				continue
			for c: Vector4 in _cover.get(Vector2i(cx, cz), PackedVector4Array()):
				var at: Vector2 = Vector2(c.x, c.y)
				var near: Vector2 = Geometry2D.get_closest_point_to_segment(at, a, b)
				if near.distance_to(at) >= c.z + extra:
					continue
				var along: float = a.distance_to(near) / maxf(a.distance_to(b), 0.001)
				if c.w > lerpf(from.y, to.y, along):
					return true
	return false
