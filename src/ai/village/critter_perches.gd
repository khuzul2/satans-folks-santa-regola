class_name CritterPerches
extends RefCounted
## Where the village's birds may sit, and how high its roofs are (content_src/world/perches.json, baked by
## tools/world/bake_perches.tscn). All in the world: a place's frame is turned by its yaw and stands on the ground at its centre,
## as PlaceLoader sets it, so the answers do not wait for the place to be there.

const PATH: String = "res://content_src/world/perches.json"
const POIS_PATH: String = "res://content_src/world/pois.json"


class Rail:
	var house: String = ""
	var kind: String = ""                                   # ridge, church, tower
	var points: PackedVector3Array = PackedVector3Array()
	var across: float = 0.0                                 # the heading square to the ridge


class Roof:
	var back: Transform3D = Transform3D.IDENTITY            # from the world into the house's frame
	var ground: float = 0.0
	var x0: float = 0.0
	var z0: float = 0.0
	var cell: float = 1.0
	var nx: int = 0
	var nz: int = 0
	var h: PackedFloat32Array = PackedFloat32Array()
	var middle: Vector2 = Vector2.ZERO                      # in the world
	var reach: float = 0.0


var rails: Array[Rail] = []
var roofs: Array[Roof] = []
var frames: Dictionary[String, PackedVector3Array] = {}     # by scene name, in the frame's own space
var frames_of_places: Dictionary[String, Transform3D] = {}


static func load_default() -> CritterPerches:
	var out: CritterPerches = CritterPerches.new()
	var data: Dictionary = HearthSmoke.read(PATH)
	var pois: Dictionary = HearthSmoke.read(POIS_PATH)
	var field: HeightField = HeightField.shared()
	if data.is_empty() or pois.is_empty() or field == null:
		push_error("CritterPerches: cannot read %s" % PATH)
		return out
	for entry: Variant in JsonUtil.get_array(pois, "pois"):
		var poi: Dictionary = entry
		var x: float = JsonUtil.get_float(poi, "x")
		var z: float = JsonUtil.get_float(poi, "z")
		out.frames_of_places[JsonUtil.get_string(poi, "id")] = Transform3D(Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))),
				Vector3(x, field.height_at(x, z), z))
	for entry: Variant in JsonUtil.get_array(data, "rails"):
		var spec: Dictionary = entry
		var rail: Rail = Rail.new()
		rail.house = JsonUtil.get_string(spec, "house")
		rail.kind = JsonUtil.get_string(spec, "kind")
		if not out.frames_of_places.has(rail.house):
			continue
		var frame: Transform3D = out.frames_of_places[rail.house]
		for point: Variant in JsonUtil.get_array(spec, "points"):
			var p: Array = point
			rail.points.append(frame * Vector3(JsonUtil.to_float(p[0]), JsonUtil.to_float(p[1]), JsonUtil.to_float(p[2])))
			var along: Vector3 = frame.basis * Vector3(JsonUtil.to_float(p[3]), 0.0, JsonUtil.to_float(p[4]))
			rail.across = atan2(along.z, -along.x)
		if not rail.points.is_empty():
			out.rails.append(rail)
	var grids: Dictionary = JsonUtil.get_dict(data, "roofs")
	for house: String in grids:
		if not out.frames_of_places.has(house):
			continue
		var grid: Dictionary = grids[house]
		var roof: Roof = Roof.new()
		var frame: Transform3D = out.frames_of_places[house]
		roof.back = frame.affine_inverse()
		roof.ground = frame.origin.y
		roof.x0 = JsonUtil.get_float(grid, "x0")
		roof.z0 = JsonUtil.get_float(grid, "z0")
		roof.cell = JsonUtil.get_float(grid, "cell")
		roof.nx = JsonUtil.get_int(grid, "nx")
		roof.nz = JsonUtil.get_int(grid, "nz")
		for y: Variant in JsonUtil.get_array(grid, "h"):
			roof.h.append(JsonUtil.to_float(y))
		var size: Vector2 = Vector2(float(roof.nx), float(roof.nz)) * roof.cell
		var centre: Vector3 = frame * Vector3(roof.x0 + size.x * 0.5, 0.0, roof.z0 + size.y * 0.5)
		roof.middle = Vector2(centre.x, centre.z)
		roof.reach = size.length() * 0.5 + 2.0
		out.roofs.append(roof)
	var beams: Dictionary = JsonUtil.get_dict(data, "frames")
	for name: String in beams:
		var list: PackedVector3Array = PackedVector3Array()
		for point: Variant in beams[name]:
			var p: Array = point
			list.append(Vector3(JsonUtil.to_float(p[0]), JsonUtil.to_float(p[1]), JsonUtil.to_float(p[2])))
		out.frames[name] = list
	return out


## The roof's height in the world over (x, z), within `margin` metres round about; -INF where there is no building.
func roof_over(at: Vector3, margin: float, among: Array[Roof] = roofs) -> float:
	var best: float = -INF
	for roof: Roof in among:
		if Vector2(at.x, at.z).distance_squared_to(roof.middle) > roof.reach * roof.reach:
			continue
		var local: Vector3 = roof.back * at
		var fx: int = floori((local.x - margin - roof.x0) / roof.cell)
		var tx: int = floori((local.x + margin - roof.x0) / roof.cell)
		var fz: int = floori((local.z - margin - roof.z0) / roof.cell)
		var tz: int = floori((local.z + margin - roof.z0) / roof.cell)
		for iz: int in range(maxi(fz, 0), mini(tz + 1, roof.nz)):
			for ix: int in range(maxi(fx, 0), mini(tx + 1, roof.nx)):
				var y: float = roof.h[iz * roof.nx + ix]
				if y > 0.0:
					best = maxf(best, roof.ground + y)
	return best


## Fills `out` with the buildings that may stand under `box` (x, z in the world).
func roofs_in(box: Rect2, out: Array[Roof]) -> void:
	out.clear()
	for roof: Roof in roofs:
		if box.grow(roof.reach).has_point(roof.middle):
			out.append(roof)


func church_rail() -> Rail:
	for rail: Rail in rails:
		if rail.kind == "church":
			return rail
	return null
