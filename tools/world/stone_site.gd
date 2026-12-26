class_name StoneSite
extends RefCounted
## Whether a named stone may stand at a point (game-design.md 3, "The named stones"): what it must keep clear of, and
## whether a walker on a way sees it. Read by tests/unit/world/test_named_stone_places.gd, which holds the rules' numbers
## to the places in content_src/world/named_stones.json.

const ROUTES_PATH: String = "res://content/world/village_routes.res"
const PLACE_DIR: String = "res://content/places/"
const DOORS_PATH: String = "res://content_src/world/out/doors.json"
const FEET_PATH: String = "res://content_src/world/footprints.json"
const DRESSING_PATH: String = "res://content_src/world/out/dressing.json"
const VEGETATION_PATH: String = "res://content_src/world/out/vegetation.json"
const RADIUS_M: float = 2.8              # room kept for a boulder's foot, whatever its model
const PATH_CLEAR_M: float = 3.0          # beyond the foot, off every road, lane and stored route
const PLACE_CLEAR_M: float = 3.0
const FIELD_CLEAR_M: float = 8.0         # where people work: fields, rows, washing lines, hens
const DOOR_CLEAR_M: float = 4.0
const BUILT_CLEAR_M: float = 1.0         # beyond the foot, off building and yard rectangles
const SLOPE_MAX_DEG: float = 20.0
const EDGE_M: float = 6.0                # inside the walkable slice
const EYE_M: float = 1.65
const TOP_M: float = 1.6                 # the upper part of the stone, which a walker has to see
const SIDE_M: float = 1.0                # the stone is wanted whole: its middle and this far to each side
const OPEN_WAY_M: float = 1.2            # from the way to the stone nothing stands this near the straight line

var field: HeightField
var clearings: Array[Vector4] = NamedStones.load_clearings()
var scatter: VegetationScatter
var _routes: Dictionary[Vector2i, PackedVector2Array] = {}   # cell -> ends of the route segments near it, in pairs
var _places: Array[Vector2] = []
var _fields: Array[Vector2] = []
var _doors: Array[Vector2] = []
var _built: Array[Dictionary] = []       # {c: Vector2, x: Vector2 (the local frame's x on the ground), z, lo, hi}
var _screens: Dictionary[Vector2i, PackedVector3Array] = {}   # cell -> x, z, reach of what hides: crowns, trunks, rocks
var _solids: Dictionary[Vector2i, PackedVector3Array] = {}    # cell -> x, z, reach: trunks, rocks and dressing
const CELL: float = 16.0


func _init() -> void:
	field = HeightField.shared()
	scatter = VegetationScatter.create(field)
	var routes: VillageRoutes = load(ROUTES_PATH) as VillageRoutes
	for key: String in routes.paths:
		var line: PackedVector3Array = routes.paths[key]
		for i: int in range(1, line.size()):
			var a: Vector2 = Vector2(line[i - 1].x, line[i - 1].z)
			var b: Vector2 = Vector2(line[i].x, line[i].z)
			var cell: Vector2i = _cell(a.lerp(b, 0.5))
			var list: PackedVector2Array = _routes.get(cell, PackedVector2Array())
			list.append(a)
			list.append(b)
			_routes[cell] = list
	for f: String in DirAccess.get_files_at(PLACE_DIR):
		var path: String = f.trim_suffix(".remap")
		if not path.ends_with(".tres"):
			continue
		var place: PlaceDef = load(PLACE_DIR + path) as PlaceDef
		var id: String = String(place.id)
		var at: Array[Vector2] = [Vector2(place.position.x, place.position.z), Vector2(place.outside.x, place.outside.z)]
		_places.append_array(at)
		if id.begins_with("plc_field_") or id.begins_with("plc_rows_") or id.begins_with("plc_line_") or id.begins_with("plc_hens_"):
			_fields.append_array(at)
	_read_pois()
	_read_plants()
	_read_dressing()


func _read_pois() -> void:
	var doors: Dictionary = JsonUtil.get_dict(_json(DOORS_PATH), "doors")
	var feet: Dictionary = JsonUtil.get_dict(_json(FEET_PATH), "feet")
	for entry: Variant in JsonUtil.get_array(_json(PlaceLoader.POIS_PATH), "pois"):
		var poi: Dictionary = entry
		var id: String = JsonUtil.get_string(poi, "id")
		var centre: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw")))
		var x: Vector2 = Vector2(turn.x.x, turn.x.z)
		var z: Vector2 = Vector2(turn.z.x, turn.z.z)
		if doors.has(id):
			for d: Variant in JsonUtil.get_array(doors, id):
				var at: Array = d
				_doors.append(centre + x * JsonUtil.to_float(at[0]) + z * JsonUtil.to_float(at[1]))
		if feet.has(id):
			var foot: Dictionary = JsonUtil.get_dict(feet, id)
			_built.append({"c": centre, "x": x, "z": z,
					"lo": Vector2(JsonUtil.get_float(foot, "x0"), JsonUtil.get_float(foot, "z0")),
					"hi": Vector2(JsonUtil.get_float(foot, "x1"), JsonUtil.get_float(foot, "z1"))})


func _read_plants() -> void:
	var data: Dictionary = _json(VEGETATION_PATH)
	var names: Array = JsonUtil.get_array(data, "species")
	var infos: Dictionary = scatter.species_info
	for entry: Variant in JsonUtil.get_array(data, "cells"):
		var cell: Dictionary = entry
		var d: Array = JsonUtil.get_array(cell, "d")
		for i: int in range(0, d.size(), 6):
			var name: String = str(names[JsonUtil.to_int(d[i])])
			var info: Dictionary = JsonUtil.get_dict(infos, name)
			var kind: String = JsonUtil.get_string(info, "kind")
			if kind != "tree" and kind != "rock":
				continue
			var scale: float = JsonUtil.to_float(d[i + 5])
			var x: float = JsonUtil.to_float(d[i + 1])
			var z: float = JsonUtil.to_float(d[i + 3])
			_add(_solids, Vector3(x, z, JsonUtil.get_float(info, "footprint", 0.8) * scale))
			var hides: float = NamedStones.screen_m(name, kind, JsonUtil.get_float(info, "footprint", 0.8), scale)
			_add(_screens, Vector3(x, z, hides))


func _read_dressing() -> void:
	var poses: Dictionary[String, Vector3] = {}
	for entry: Variant in JsonUtil.get_array(_json(PlaceLoader.POIS_PATH), "pois"):
		var poi: Dictionary = entry
		poses[JsonUtil.get_string(poi, "id")] = Vector3(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"), JsonUtil.get_float(poi, "yaw"))
	for g: Variant in JsonUtil.get_array(_json(DRESSING_PATH), "groups"):
		var group: Dictionary = g
		var id: String = JsonUtil.get_string(group, "poi")
		var pose: Vector3 = poses[id] if poses.has(id) else Vector3.ZERO
		var turn: Basis = Basis(Vector3.UP, deg_to_rad(pose.z))
		for it: Variant in JsonUtil.get_array(group, "items"):
			var a: Array = it
			var at: Vector3 = turn * Vector3(JsonUtil.to_float(a[1]), 0.0, JsonUtil.to_float(a[2]))
			_add(_solids, Vector3(pose.x + at.x, pose.y + at.z, 0.8 * JsonUtil.to_float(a[5])))


static func _json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Dictionary = parsed if parsed is Dictionary else {}
	return out


## How many stretches of the stored routes the rules read: none means the routes did not load.
func route_cells() -> int:
	return _routes.size()


## Metres from the point to the nearest road's or lane's edge.
func road_margin(p: Vector2) -> float:
	var near: Dictionary = scatter.nearest_road(p.x, p.y, 48.0)
	return near["margin"]


## Every rule a stone at `p` breaks; empty when it may stand there.
func faults(p: Vector2) -> PackedStringArray:
	var out: PackedStringArray = PackedStringArray()
	var keep: float = RADIUS_M + PATH_CLEAR_M
	if road_margin(p) < keep:
		out.append("road")
	if _on_route(p, keep):
		out.append("route")
	if _nearest(p, _places) < RADIUS_M + PLACE_CLEAR_M:
		out.append("village place")
	if _nearest(p, _fields) < RADIUS_M + FIELD_CLEAR_M:
		out.append("field")
	if _nearest(p, _doors) < RADIUS_M + DOOR_CLEAR_M:
		out.append("door")
	if not scatter.footprint_clear(p.x, p.y, RADIUS_M + BUILT_CLEAR_M) or not _feet_clear(p, RADIUS_M + BUILT_CLEAR_M):
		out.append("building or yard")
	if not scatter.poi_clear(p.x, p.y, RADIUS_M - JsonUtil.get_float(scatter.recipe, "poi_keepout_extra", 6.0)):
		out.append("place of the map")
	if not scatter.inside_slice(p.x, p.y, RADIUS_M + EDGE_M) or scatter.on_hole(p.x, p.y):
		out.append("off the walkable slice")
	if steepest_deg(p) > SLOPE_MAX_DEG:
		out.append("slope")
	for s: Vector3 in _near(_solids, p, p):
		if Vector2(s.x, s.y).distance_to(p) < RADIUS_M + s.z:
			out.append("tree, rock or prop in the foot")
			break
	return out


## The steepest ground under the stone's foot.
func steepest_deg(p: Vector2) -> float:
	var worst: float = scatter.slope_deg(p.x, p.y)
	for i: int in range(8):
		var q: Vector2 = p + Vector2.from_angle(TAU * float(i) / 8.0) * RADIUS_M * 0.7
		worst = maxf(worst, scatter.slope_deg(q.x, q.y))
	return worst


## True when an eye at `from` (ground x, z) sees the upper part of a stone at `p`: no hill, house, crown or rock between.
func sees(from: Vector2, p: Vector2) -> bool:
	return blockers(from, p) == 0


## How many crowns, trunks and rocks stand between an eye at `from` and the stone at `p` (the ones a clearing of
## NamedStones takes away do not count); -1 when a hill or a house hides it.
func blockers(from: Vector2, p: Vector2) -> int:
	var side: Vector2 = (p - from).orthogonal().normalized() * SIDE_M
	var near: PackedVector3Array = _near(_screens, from, p)
	var found: Dictionary[Vector3, bool] = {}
	for aim: Vector2 in [p, p + side, p - side]:
		var eye: Vector3 = Vector3(from.x, field.height_at(from.x, from.y) + EYE_M, from.y)
		var top: Vector3 = Vector3(aim.x, field.height_at(p.x, p.y) + TOP_M, aim.y)
		var steps: int = ceili(from.distance_to(aim))
		for i: int in range(1, steps):
			var q: Vector3 = eye.lerp(top, float(i) / float(steps))
			if field.height_at(q.x, q.z) > q.y or not scatter.footprint_clear(q.x, q.z, 0.0):
				return -1
		for t: Vector3 in near:
			var at: Vector2 = Vector2(t.x, t.y)
			if at.distance_to(p) > RADIUS_M and at.distance_to(from) > 1.0 and _to_segment(at, from, aim) < t.z \
					and not NamedStones.cleared(clearings, at, t.z):
				found[t] = true
	return found.size()


## Points of the road `id` between `near` and `far` metres from `p` from which the stone is seen.
func viewpoints(id: String, p: Vector2, near: float, far: float) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for road: Dictionary in scatter.roads:
		if str(road["id"]) != id:
			continue
		var points: PackedVector2Array = road["a"]
		var last: Vector2 = Vector2.INF
		for q: Vector2 in points:
			var d: float = q.distance_to(p)
			if d >= near and d <= far and q.distance_to(last) >= 3.0 and sees(q, p):
				out.append(q)
				last = q
	return out


## From the nearest point of the road `id` to the stone nothing stands in the way.
func open_from_way(id: String, p: Vector2) -> bool:
	var best: Vector2 = Vector2.INF
	for road: Dictionary in scatter.roads:
		if str(road["id"]) == id:
			var points: PackedVector2Array = road["a"]
			for q: Vector2 in points:
				if q.distance_to(p) < best.distance_to(p):
					best = q
	for s: Vector3 in _near(_solids, best, p):
		var at: Vector2 = Vector2(s.x, s.y)
		if _to_segment(at, best, p) < OPEN_WAY_M and at.distance_to(p) > RADIUS_M and not NamedStones.cleared(clearings, at, s.z):
			return false
	return true


static func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


static func _add(grid: Dictionary[Vector2i, PackedVector3Array], item: Vector3) -> void:
	var cell: Vector2i = _cell(Vector2(item.x, item.y))
	var list: PackedVector3Array = grid.get(cell, PackedVector3Array())
	list.append(item)
	grid[cell] = list


## What the grid holds in the cells that the box from `a` to `b` touches, and one cell round them.
static func _near(grid: Dictionary[Vector2i, PackedVector3Array], a: Vector2, b: Vector2) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var lo: Vector2i = _cell(a.min(b)) - Vector2i.ONE
	var hi: Vector2i = _cell(a.max(b)) + Vector2i.ONE
	for x: int in range(lo.x, hi.x + 1):
		for z: int in range(lo.y, hi.y + 1):
			var list: PackedVector3Array = grid.get(Vector2i(x, z), PackedVector3Array())
			out.append_array(list)
	return out


func _on_route(p: Vector2, keep: float) -> bool:
	var at: Vector2i = _cell(p)
	for x: int in range(at.x - 1, at.x + 2):
		for z: int in range(at.y - 1, at.y + 2):
			var list: PackedVector2Array = _routes.get(Vector2i(x, z), PackedVector2Array())
			for i: int in range(0, list.size(), 2):
				if _to_segment(p, list[i], list[i + 1]) < keep:
					return true
	return false


func _feet_clear(p: Vector2, margin: float) -> bool:
	for r: Dictionary in _built:
		var c: Vector2 = r["c"]
		var x: Vector2 = r["x"]
		var z: Vector2 = r["z"]
		var lo: Vector2 = r["lo"]
		var hi: Vector2 = r["hi"]
		var local: Vector2 = Vector2((p - c).dot(x), (p - c).dot(z))
		if local.distance_to(local.clamp(lo, hi)) < margin:
			return false
	return true


static func _nearest(p: Vector2, among: Array[Vector2]) -> float:
	var best: float = INF
	for q: Vector2 in among:
		best = minf(best, q.distance_to(p))
	return best


static func _to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
