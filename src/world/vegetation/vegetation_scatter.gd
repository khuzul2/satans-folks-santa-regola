class_name VegetationScatter
extends RefCounted
## Deterministic vegetation placement (M1-11, art-direction.md 7 Forest, architecture.md 8.1).
## Reads the recipe content_src/world/vegetation.json, roads.json, pois.json and the height field and
## returns the instances cut into 16 m cells. Editor-time only: tools/world/scatter_vegetation.tscn writes
## the result to content_src/world/out/vegetation.json; the game never runs this.
## Rules for every instance: inside the built slice (boundary margin), not on a hole, at least
## road width / 2 + road_clear_extra from every road centreline, outside every POI radius + poi_keepout_extra,
## not overlapping a neighbour. Density comes from the zones of the recipe (ramp, shape, clumps, slope).

const RECIPE_PATH: String = "res://content_src/world/vegetation.json"
const ROADS_PATH: String = "res://content_src/world/roads.json"
const POIS_PATH: String = "res://content_src/world/pois.json"
const OUT_PATH: String = "res://content_src/world/out/vegetation.json"
## Building footprints written by tools/world/author_dressing.py: species with "keepout": "footprint" keep out of
## these (and of the plaza circles) instead of the whole POI circle, so lanes and yards get understory.
const FOOTPRINTS_PATH: String = "res://content_src/world/out/footprints.json"
const ROAD_SEGMENT_LENGTH: float = 2.0
const ROAD_GRID: float = 16.0
const SPACING_GRID: float = 2.5

var recipe: Dictionary = {}
var field: HeightField
var seed_value: int = 0
var cell_size: float = 16.0
var species_names: PackedStringArray = PackedStringArray()
var species_info: Dictionary = {}
## Roads: {id: String, half: float, a: PackedVector2Array (segment starts), b: PackedVector2Array (ends)}
var roads: Array[Dictionary] = []
var pois: Array[Dictionary] = []
## Footprint rectangles in world space: {c: Vector2, h: Vector2 (half extents), t: float (yaw radians)} and plaza circles Vector3(x, z, r).
var foot_rects: Array[Dictionary] = []
var foot_circles: Array[Vector3] = []
var _road_grid: Dictionary = {}  # Vector2i -> PackedInt32Array of (road * 100000 + segment)
var _spacing: Dictionary = {}  # Vector2i -> Array[Vector3] (x, z, radius)
var _noise: Dictionary = {}  # zone index -> FastNoiseLite
var _palette: Dictionary = {}  # "zone:cx:cz" -> PackedStringArray
var _slice_rects: Array[Rect2] = []
## Result lists, parallel arrays.
var out_species: PackedInt32Array = PackedInt32Array()
var out_pos: PackedVector3Array = PackedVector3Array()
var out_yaw: PackedFloat32Array = PackedFloat32Array()
var out_scale: PackedFloat32Array = PackedFloat32Array()


static func create(field_in: HeightField) -> VegetationScatter:
	var s: VegetationScatter = VegetationScatter.new()
	if not s.setup(field_in):
		return null
	return s


func setup(field_in: HeightField) -> bool:
	field = field_in
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(RECIPE_PATH))
	if not parsed is Dictionary:
		push_error("VegetationScatter: cannot read %s" % RECIPE_PATH)
		return false
	recipe = parsed
	seed_value = JsonUtil.get_int(recipe, "seed")
	cell_size = JsonUtil.get_float(recipe, "cell_size", 16.0)
	species_info = JsonUtil.get_dict(recipe, "species")
	var keys: Array = species_info.keys()
	keys.sort()
	for k: Variant in keys:
		species_names.append(str(k))
	for entry: Variant in JsonUtil.get_array(recipe, "slice_rects"):
		var r: Array = entry
		_slice_rects.append(Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), JsonUtil.to_float(r[2]) - JsonUtil.to_float(r[0]), JsonUtil.to_float(r[3]) - JsonUtil.to_float(r[1])))
	return _load_roads() and _load_pois() and _load_footprints()


func _load_pois() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	if not parsed is Dictionary:
		return false
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		if JsonUtil.get_float(poi, "radius") > 0.0:
			pois.append(poi)
	return true


func _load_footprints() -> bool:
	if not FileAccess.file_exists(FOOTPRINTS_PATH):
		return true
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(FOOTPRINTS_PATH))
	if not parsed is Dictionary:
		return false
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "rects"):
		var r: Dictionary = entry
		foot_rects.append({
			"c": Vector2(JsonUtil.get_float(r, "x"), JsonUtil.get_float(r, "z")),
			"h": Vector2(JsonUtil.get_float(r, "hx"), JsonUtil.get_float(r, "hz")),
			"t": deg_to_rad(JsonUtil.get_float(r, "yaw")),
		})
	for entry: Variant in JsonUtil.get_array(root, "circles"):
		var c: Dictionary = entry
		foot_circles.append(Vector3(JsonUtil.get_float(c, "x"), JsonUtil.get_float(c, "z"), JsonUtil.get_float(c, "r")))
	return true


## True when (x, z) is outside every building footprint and plaza circle.
func footprint_clear(x: float, z: float, margin: float) -> bool:
	for c: Vector3 in foot_circles:
		if Vector2(x, z).distance_to(Vector2(c.x, c.y)) < c.z + margin:
			return false
	for r: Dictionary in foot_rects:
		var centre: Vector2 = r["c"]
		var half: Vector2 = r["h"]
		var yaw: float = r["t"]
		var d: Vector2 = Vector2(x, z) - centre
		var lx: float = d.x * cos(yaw) - d.y * sin(yaw)
		var lz: float = d.x * sin(yaw) + d.y * cos(yaw)
		if absf(lx) < half.x + margin and absf(lz) < half.y + margin:
			return false
	return true


# ---------------------------------------------------------------------------------------------- roads
func _load_roads() -> bool:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROADS_PATH))
	if not parsed is Dictionary:
		return false
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var curve: PackedVector2Array = catmull(pts, ROAD_SEGMENT_LENGTH)
		var info: Dictionary = {
			"id": JsonUtil.get_string(road, "id"),
			"half": JsonUtil.get_float(road, "width") * 0.5,
			"a": PackedVector2Array(),
			"b": PackedVector2Array(),
		}
		var starts: PackedVector2Array = PackedVector2Array()
		var ends: PackedVector2Array = PackedVector2Array()
		for i: int in range(curve.size() - 1):
			starts.append(curve[i])
			ends.append(curve[i + 1])
		info["a"] = starts
		info["b"] = ends
		var road_index: int = roads.size()
		roads.append(info)
		for i: int in range(starts.size()):
			_register_segment(road_index, i, starts[i], ends[i])
	return true


## Catmull-Rom through `points`, same as content_src/world/height_base.py catmull(), sampled every `step` m.
static func catmull(points: PackedVector2Array, step: float) -> PackedVector2Array:
	var n: int = points.size()
	var ext: PackedVector2Array = PackedVector2Array()
	ext.append(points[0] * 2.0 - points[1])
	ext.append_array(points)
	ext.append(points[n - 1] * 2.0 - points[n - 2])
	var out: PackedVector2Array = PackedVector2Array()
	for k: int in range(1, ext.size() - 2):
		var p0: Vector2 = ext[k - 1]
		var p1: Vector2 = ext[k]
		var p2: Vector2 = ext[k + 1]
		var p3: Vector2 = ext[k + 2]
		var m: int = maxi(2, int(p1.distance_to(p2) / step))
		for j: int in range(m):
			var t: float = float(j) / float(m)
			var t2: float = t * t
			var t3: float = t2 * t
			out.append(((p1 * 2.0) + (p2 - p0) * t + (p0 * 2.0 - p1 * 5.0 + p2 * 4.0 - p3) * t2 + (p1 * 3.0 - p0 - p2 * 3.0 + p3) * t3) * 0.5)
	out.append(points[n - 1])
	return out


func _register_segment(road_index: int, seg: int, a: Vector2, b: Vector2) -> void:
	var lo: Vector2i = Vector2i(floori(minf(a.x, b.x) / ROAD_GRID), floori(minf(a.y, b.y) / ROAD_GRID))
	var hi: Vector2i = Vector2i(floori(maxf(a.x, b.x) / ROAD_GRID), floori(maxf(a.y, b.y) / ROAD_GRID))
	for cx: int in range(lo.x, hi.x + 1):
		for cz: int in range(lo.y, hi.y + 1):
			var key: Vector2i = Vector2i(cx, cz)
			var list: PackedInt32Array = _road_grid.get(key, PackedInt32Array())
			list.append(road_index * 100000 + seg)
			_road_grid[key] = list


## Distance from (x, z) to the nearest road centreline (only roads in `only_ids` if given), searching up
## to `max_dist`. Returns {dist, margin, road}: margin = dist - road half width of that road.
func nearest_road(x: float, z: float, max_dist: float, only_ids: PackedStringArray = PackedStringArray()) -> Dictionary:
	var best_dist: float = INF
	var best_margin: float = INF
	var best_road: int = -1
	var reach: int = ceili(max_dist / ROAD_GRID)
	var cx: int = floori(x / ROAD_GRID)
	var cz: int = floori(z / ROAD_GRID)
	var p: Vector2 = Vector2(x, z)
	for ix: int in range(cx - reach, cx + reach + 1):
		for iz: int in range(cz - reach, cz + reach + 1):
			var list: PackedInt32Array = _road_grid.get(Vector2i(ix, iz), PackedInt32Array())
			for code: int in list:
				var ri: int = code / 100000
				var seg: int = code % 100000
				var road: Dictionary = roads[ri]
				if not only_ids.is_empty() and not only_ids.has(str(road["id"])):
					continue
				var sa: PackedVector2Array = road["a"]
				var sb: PackedVector2Array = road["b"]
				var q: Vector2 = Geometry2D.get_closest_point_to_segment(p, sa[seg], sb[seg])
				var d: float = p.distance_to(q)
				var half: float = road["half"]
				if d - half < best_margin:
					best_margin = d - half
					best_dist = d
					best_road = ri
	return {"dist": best_dist, "margin": best_margin, "road": best_road}


# ---------------------------------------------------------------------------------------------- rules
func inside_slice(x: float, z: float, margin: float) -> bool:
	var big: Rect2 = _slice_rects[0]
	if x >= big.position.x + margin and x <= big.end.x - margin and z >= big.position.y + margin and z <= big.end.y - margin:
		return true
	if _slice_rects.size() > 1:
		var strip: Rect2 = _slice_rects[1]
		if x >= strip.position.x + margin and x <= strip.end.x - margin and z >= strip.position.y - 20.0 and z <= strip.end.y - margin:
			return true
	return false


func on_hole(x: float, z: float) -> bool:
	var m: float = JsonUtil.get_float(recipe, "hole_margin", 2.0)
	return field.is_hole_at(x, z) or field.is_hole_at(x + m, z) or field.is_hole_at(x - m, z) \
		or field.is_hole_at(x, z + m) or field.is_hole_at(x, z - m)


func poi_clear(x: float, z: float, extra_in: float) -> bool:
	var extra: float = JsonUtil.get_float(recipe, "poi_keepout_extra", 6.0) + extra_in
	for poi: Dictionary in pois:
		var d: float = Vector2(x, z).distance_to(Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z")))
		if d < JsonUtil.get_float(poi, "radius") + extra:
			return false
	return true


func road_clear(x: float, z: float, footprint: float) -> bool:
	var need: float = JsonUtil.get_float(recipe, "road_clear_extra", 2.0) + footprint
	var near: Dictionary = nearest_road(x, z, need + 8.0)
	var margin: float = near["margin"]
	return margin >= need


func slope_deg(x: float, z: float) -> float:
	var dx: float = (field.height_at(x + 1.0, z) - field.height_at(x - 1.0, z)) * 0.5
	var dz: float = (field.height_at(x, z + 1.0) - field.height_at(x, z - 1.0)) * 0.5
	return rad_to_deg(atan(sqrt(dx * dx + dz * dz)))


## All hard rules for one instance of `species` at (x, z).
func site_ok(x: float, z: float, species: String) -> bool:
	var info: Dictionary = JsonUtil.get_dict(species_info, species)
	var footprint: float = JsonUtil.get_float(info, "footprint")
	if not inside_slice(x, z, JsonUtil.get_float(recipe, "boundary_margin", 5.0)):
		return false
	if on_hole(x, z):
		return false
	if not road_clear(x, z, footprint):
		return false
	if JsonUtil.get_string(info, "keepout") == "footprint" and not foot_rects.is_empty():
		return footprint_clear(x, z, JsonUtil.get_float(info, "keepout_margin", 1.0) + footprint)
	return poi_clear(x, z, 0.0)


# ---------------------------------------------------------------------------------------------- scatter
func _hash(parts: Array[int]) -> int:
	var h: int = seed_value
	for v: int in parts:
		h = hash([h, v])
	return h


func _rng(parts: Array[int]) -> RandomNumberGenerator:
	var r: RandomNumberGenerator = RandomNumberGenerator.new()
	r.seed = _hash(parts)
	return r


func _zone_noise(zone_index: int, freq: float) -> FastNoiseLite:
	if _noise.has(zone_index):
		var cached: FastNoiseLite = _noise[zone_index]
		return cached
	var n: FastNoiseLite = FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.seed = _hash([zone_index, 7]) & 0x7fffffff
	n.frequency = freq
	_noise[zone_index] = n
	return n


## Density factor (0 = none, 1 = the recipe's area_per_item) of `zone` at (x, z), without the hard rules.
func zone_factor(zone: Dictionary, zone_index: int, x: float, z: float) -> float:
	var shape: Dictionary = JsonUtil.get_dict(zone, "shape")
	var f: float = 1.0
	var shape_type: String = JsonUtil.get_string(shape, "type")
	var feather: float = maxf(JsonUtil.get_float(shape, "feather"), 0.001)
	if shape_type == "rect":
		var r: Array = JsonUtil.get_array(shape, "rect")
		var inside: float = minf(minf(x - JsonUtil.to_float(r[0]), JsonUtil.to_float(r[2]) - x), minf(z - JsonUtil.to_float(r[1]), JsonUtil.to_float(r[3]) - z))
		if inside <= 0.0:
			return 0.0
		f = smoothstep(0.0, feather, inside) if JsonUtil.get_float(shape, "feather") > 0.0 else 1.0
	elif shape_type == "corridor":
		var zr: Array = JsonUtil.get_array(shape, "z_range")
		if z < JsonUtil.to_float(zr[0]) or z > JsonUtil.to_float(zr[1]):
			return 0.0
		var ids: PackedStringArray = PackedStringArray()
		for id: Variant in JsonUtil.get_array(shape, "roads"):
			ids.append(str(id))
		var outer: float = JsonUtil.get_float(shape, "outer")
		var near: Dictionary = nearest_road(x, z, outer + 4.0, ids)
		var d: float = near["dist"]
		if d < JsonUtil.get_float(shape, "inner") or d > outer:
			return 0.0
		f = 1.0 - smoothstep(outer - feather, outer, d)
		var edge_z: float = minf(z - JsonUtil.to_float(zr[0]), JsonUtil.to_float(zr[1]) - z)
		f *= smoothstep(0.0, 20.0, edge_z)
	var ramp: Array = JsonUtil.get_array(zone, "ramp")
	if ramp.size() == 4:
		var dist: float = Vector2(x, z).length()
		f *= smoothstep(JsonUtil.to_float(ramp[0]), JsonUtil.to_float(ramp[1]), dist) * (1.0 - smoothstep(JsonUtil.to_float(ramp[2]), JsonUtil.to_float(ramp[3]), dist))
	var clump: Dictionary = JsonUtil.get_dict(zone, "clump")
	if not clump.is_empty():
		var noise: FastNoiseLite = _zone_noise(zone_index, JsonUtil.get_float(clump, "freq", 0.03))
		var n01: float = (noise.get_noise_2d(x, z) + 1.0) * 0.5
		var t: float = smoothstep(JsonUtil.get_float(clump, "edge0", 0.3), JsonUtil.get_float(clump, "edge1", 0.7), n01)
		f *= lerpf(JsonUtil.get_float(clump, "lo", 1.0), JsonUtil.get_float(clump, "hi", 1.0), t)
	var bias: float = JsonUtil.get_float(zone, "slope_bias")
	if bias > 0.0 and f > 0.0:
		var steep: float = clampf(slope_deg(x, z) / JsonUtil.get_float(recipe, "slope_bias_deg", 12.0), 0.0, 2.5)
		f *= 1.0 + bias * steep
	return f


func _palette_for(zone: Dictionary, zone_index: int, cx: int, cz: int) -> PackedStringArray:
	var key: String = "%d:%d:%d" % [zone_index, cx, cz]
	if _palette.has(key):
		var cached: PackedStringArray = _palette[key]
		return cached
	var mix: Dictionary = JsonUtil.get_dict(zone, "mix")
	var names: Array = mix.keys()
	names.sort()
	var weights: Dictionary = {}
	for n: Variant in names:
		weights[str(n)] = JsonUtil.get_float(mix, str(n))
	var r: RandomNumberGenerator = _rng([zone_index, cx, cz, 91])
	var wanted: int = mini(JsonUtil.get_int(zone, "palette", 3), names.size())
	var picked: PackedStringArray = PackedStringArray()
	for pick: int in range(wanted):
		var total: float = 0.0
		for n: Variant in names:
			if not picked.has(str(n)):
				total += JsonUtil.to_float(weights[str(n)])
		var roll: float = r.randf() * total
		for n: Variant in names:
			var name: String = str(n)
			if picked.has(name):
				continue
			roll -= JsonUtil.to_float(weights[name])
			if roll <= 0.0:
				picked.append(name)
				break
		if picked.size() <= pick:
			for n: Variant in names:
				if not picked.has(str(n)):
					picked.append(str(n))
					break
	_palette[key] = picked
	return picked


func _zone_bounds(zone: Dictionary) -> Rect2:
	var shape: Dictionary = JsonUtil.get_dict(zone, "shape")
	if JsonUtil.get_string(shape, "type") == "rect":
		var r: Array = JsonUtil.get_array(shape, "rect")
		return Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), JsonUtil.to_float(r[2]) - JsonUtil.to_float(r[0]), JsonUtil.to_float(r[3]) - JsonUtil.to_float(r[1]))
	var outer: float = JsonUtil.get_float(shape, "outer")
	var ids: PackedStringArray = PackedStringArray()
	for id: Variant in JsonUtil.get_array(shape, "roads"):
		ids.append(str(id))
	var box: Rect2 = Rect2()
	var first: bool = true
	for road: Dictionary in roads:
		if not ids.has(str(road["id"])):
			continue
		var sa: PackedVector2Array = road["a"]
		for p: Vector2 in sa:
			var pr: Rect2 = Rect2(p - Vector2(outer, outer), Vector2(outer, outer) * 2.0)
			box = pr if first else box.merge(pr)
			first = false
	return box


func _spacing_ok(x: float, z: float, radius: float) -> bool:
	var cx: int = floori(x / SPACING_GRID)
	var cz: int = floori(z / SPACING_GRID)
	for ix: int in range(cx - 2, cx + 3):
		for iz: int in range(cz - 2, cz + 3):
			var list: Array = _spacing.get(Vector2i(ix, iz), [])
			for entry: Variant in list:
				var e: Vector3 = entry
				if Vector2(x, z).distance_to(Vector2(e.x, e.y)) < radius + e.z:
					return false
	return true


func _register_spacing(x: float, z: float, radius: float) -> void:
	var key: Vector2i = Vector2i(floori(x / SPACING_GRID), floori(z / SPACING_GRID))
	var list: Array = _spacing.get(key, [])
	list.append(Vector3(x, z, radius))
	_spacing[key] = list


## Runs every zone in recipe order. Fills out_*; returns the number of instances.
func scatter() -> int:
	out_species.clear()
	out_pos.clear()
	out_yaw.clear()
	out_scale.clear()
	_spacing.clear()
	var step: float = JsonUtil.get_float(recipe, "candidate_step", 2.5)
	_place_authored()
	var zones: Array = JsonUtil.get_array(recipe, "zones")
	for zi: int in range(zones.size()):
		var zone: Dictionary = zones[zi]
		var box: Rect2 = _zone_bounds(zone)
		var area_per_item: float = maxf(JsonUtil.get_float(zone, "area_per_item", 60.0), 1.0)
		var gx0: int = floori(box.position.x / step)
		var gx1: int = ceili(box.end.x / step)
		var gz0: int = floori(box.position.y / step)
		var gz1: int = ceili(box.end.y / step)
		for gx: int in range(gx0, gx1):
			for gz: int in range(gz0, gz1):
				_candidate(zone, zi, gx, gz, step, area_per_item)
	_swap()
	_move()
	_set_down_rocks()
	_set_down()
	return out_species.size()


## Recipe key `swap`: [{rect: [x, z, width, depth], species: {from: to}, keep, vary_m}]. In that rectangle every tree of one species becomes the other
## (MOOD-10: firs become tall bare pines): place and turning stay, the size goes to the same share of the new species' range.
## The rectangle lies on the 32 m grid of VegetationField's coarse cells, so that no cell holds both and none is added.
## `keep` {species, one_in, scale}: one in so many of that species stays, as low undergrowth that still hides a man.
func _swap() -> void:
	for entry: Variant in JsonUtil.get_array(recipe, "swap"):
		var swap: Dictionary = entry
		var r: Array = JsonUtil.get_array(swap, "rect")
		var rect: Rect2 = Rect2(JsonUtil.to_float(r[0]), JsonUtil.to_float(r[1]), JsonUtil.to_float(r[2]), JsonUtil.to_float(r[3]))
		var pairs: Dictionary = JsonUtil.get_dict(swap, "species")
		var keep: Dictionary = JsonUtil.get_dict(swap, "keep")
		var keep_id: int = species_names.find(JsonUtil.get_string(keep, "species"))
		for from: Variant in pairs.keys():
			var old_id: int = species_names.find(str(from))
			var new_id: int = species_names.find(str(pairs[from]))
			var was: Array = JsonUtil.get_array(JsonUtil.get_dict(species_info, species_names[old_id]), "scale")
			var now: Array = JsonUtil.get_array(JsonUtil.get_dict(species_info, species_names[new_id]), "scale")
			for i: int in range(out_species.size()):
				if out_species[i] != old_id or not rect.has_point(Vector2(out_pos[i].x, out_pos[i].z)):
					continue
				if old_id == keep_id and _stays(out_pos[i], JsonUtil.get_int(keep, "one_in", 1)):
					out_scale[i] = snappedf(out_scale[i] * JsonUtil.get_float(keep, "scale", 1.0), 0.01)
					continue
				var share: float = clampf(inverse_lerp(JsonUtil.to_float(was[0]), JsonUtil.to_float(was[1]), out_scale[i]), 0.0, 1.0)
				out_species[i] = new_id
				out_scale[i] = snappedf(lerpf(JsonUtil.to_float(now[0]), JsonUtil.to_float(now[1]), share), 0.01)
		_vary(rect, pairs.values(), JsonUtil.get_float(swap, "vary_m"))


const TURNS: int = 24                      # sides tried for each tree
const SIZES: int = 7                       # sizes tried for each tree
const SIDE_SHARPNESS: float = 4.0          # power of the cosine: only turnings close to each other count as the same side
const SIZE_ALIKE: float = 0.1              # scales closer than this count as alike
const CLEARLY_LESS: float = 0.0001         # below this two choices are equal and the first stays, on every machine
const YAW_STEP: float = 0.001              # the file holds radians and scales rounded so
const SCALE_STEP: float = 0.01


## Swap key `vary_m`: no two trees of one model within that distance show the same side or the same size. Tree by tree, each takes
## the turning and the size (in its species' range) furthest from those already standing near it, the nearest counting most.
func _vary(rect: Rect2, models: Array, reach: float) -> void:
	if reach <= 0.0:
		return
	var done: Dictionary[int, PackedInt32Array] = {}
	for i: int in range(out_species.size()):
		var id: int = out_species[i]
		if not models.has(species_names[id]) or not rect.has_point(Vector2(out_pos[i].x, out_pos[i].z)):
			continue
		var near: PackedInt32Array = PackedInt32Array()
		var before: PackedInt32Array = done.get(id, PackedInt32Array())
		for j: int in before:
			if out_pos[i].distance_to(out_pos[j]) < reach:
				near.append(j)
		before.append(i)
		done[id] = before
		if near.is_empty():
			continue
		var span: Array = JsonUtil.get_array(JsonUtil.get_dict(species_info, species_names[id]), "scale")
		var own_yaw: float = out_yaw[i]
		var least: float = INF
		for k: int in range(TURNS):
			var yaw: float = fposmod(own_yaw + TAU * float(k) / float(TURNS), TAU)
			var alike: float = 0.0
			for j: int in near:
				alike += pow(maxf(0.0, cos(yaw - out_yaw[j])), SIDE_SHARPNESS) * (1.0 - out_pos[i].distance_to(out_pos[j]) / reach)
			if alike < least - CLEARLY_LESS:
				least = alike
				out_yaw[i] = snappedf(yaw, YAW_STEP)
		least = INF
		for k: int in range(SIZES):
			var size: float = lerpf(JsonUtil.to_float(span[0]), JsonUtil.to_float(span[1]), float(k) / float(SIZES - 1))
			var alike: float = 0.0
			for j: int in near:
				alike += maxf(0.0, 1.0 - absf(size - out_scale[j]) / SIZE_ALIKE) * (1.0 - out_pos[i].distance_to(out_pos[j]) / reach)
			if alike < least - CLEARLY_LESS:
				least = alike
				out_scale[i] = snappedf(size, SCALE_STEP)


## The same trees stay in every run: the choice comes from the place, to the centimetre.
static func _stays(at: Vector3, one_in: int) -> bool:
	return posmod(roundi(at.x * 100.0) * 7919 + roundi(at.z * 100.0) * 104729, 10007) % maxi(one_in, 1) == 0


const SAME_PLACE_M: float = 0.05           # the recipe names a thing by its place, to this distance


## Recipe key `move`: [species, from x, from z, to x, to z]. One thing goes to another place and stands on the ground there; its
## turning and size stay, and so does everything else, because the scatter is already done and no random number is drawn.
## An entry that does not name exactly one thing moves nothing and is an error. Returns the number of things moved.
func _move() -> int:
	var moved: int = 0
	for entry: Variant in JsonUtil.get_array(recipe, "move"):
		var a: Array = entry
		if a.size() != 5:
			push_error("VegetationScatter: move needs [species, from x, from z, to x, to z]: %s" % str(a))
			continue
		var species: int = species_names.find(str(a[0]))
		var place: Vector2 = Vector2(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
		var found: PackedInt32Array = PackedInt32Array()
		for i: int in range(out_species.size()):
			if out_species[i] == species and place.distance_to(Vector2(out_pos[i].x, out_pos[i].z)) < SAME_PLACE_M:
				found.append(i)
		if found.size() != 1:
			push_error("VegetationScatter: move names %d of %s at %.2f, %.2f, not one" % [found.size(), str(a[0]), place.x, place.y])
			continue
		var x: float = JsonUtil.to_float(a[3])
		var z: float = JsonUtil.to_float(a[4])
		out_pos[found[0]] = Vector3(snappedf(x, 0.01), snappedf(field.height_at(x, z), 0.001), snappedf(z, 0.01))
		moved += 1
	return moved


const OUTLINE_SECTORS: int = 12            # sides of a rock at which its foot is looked at
const OUTLINE_LOW: float = 0.25            # its foot: the outermost corner per side in the lowest share of its height
const LIFTED_FOOT_M: float = 0.3           # a foot that curves up (p.y > 0) is brought down to the ground too where the slope falls this much under it; on flat ground it stays as it is
const DEEPEST_SHARE: float = 0.6           # no rock is let in deeper than this share of its height

var _outlines: Dictionary = {}             # species name -> {foot: PackedVector3Array, height: float}


## Things stand upright with their middle on the ground, so on a slope the downhill side of a big rock hangs in the air
## (P3-89). Every species with `let_into_slope` is let into the slope by the drop of the ground over its own footprint; x, z and turning stay.
func _set_down_rocks() -> void:
	for i: int in range(out_species.size()):
		var info: Dictionary = JsonUtil.get_dict(species_info, species_names[out_species[i]])
		if not JsonUtil.get_bool(info, "let_into_slope", false):    # kind "rock" also means stumps and twisted trees
			continue
		var drop: float = rock_drop(species_names[out_species[i]], out_pos[i], out_yaw[i], out_scale[i])
		out_pos[i] = Vector3(out_pos[i].x, snappedf(out_pos[i].y - drop, 0.001), out_pos[i].z)


## How far a rock at `at` must go down so that the ground under no side of its foot lies lower than under its middle
## would allow: a corner that reaches below the rock's origin counts as that much already in the ground.
func rock_drop(species: String, at: Vector3, yaw: float, scale_value: float) -> float:
	var outline: Dictionary = rock_outline(species)
	if outline.is_empty():
		return 0.0
	var foot: PackedVector3Array = outline["foot"]
	var height: float = outline["height"]
	var turn: Basis = Basis(Vector3.UP, yaw)
	var middle: float = field.height_at(at.x, at.z)
	var drop: float = 0.0
	for corner: Vector3 in foot:
		var p: Vector3 = turn * (corner * scale_value)
		var fall: float = middle - field.height_at(at.x + p.x, at.z + p.z)
		drop = maxf(drop, fall + (p.y * clampf(fall / LIFTED_FOOT_M, 0.0, 1.0) if p.y > 0.0 else p.y))
	return minf(drop, DEEPEST_SHARE * height * scale_value)


## The foot of a rock species' mesh at scale 1, in the rock's own frame: per side the outermost corner near the bottom.
func rock_outline(species: String) -> Dictionary:
	if _outlines.has(species):
		var cached: Dictionary = _outlines[species]
		return cached
	var found: Dictionary = {}
	var path: String = JsonUtil.get_string(JsonUtil.get_dict(species_info, species), "mesh")
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		push_error("VegetationScatter: cannot load the mesh of %s" % species)
	else:
		var root: Node3D = packed.instantiate() as Node3D
		var mi: MeshInstance3D = root.find_children("*", "MeshInstance3D", true, false)[0]
		var xform: Transform3D = mi.transform
		var holder: Node3D = mi.get_parent() as Node3D
		while holder != null and holder != root:
			xform = holder.transform * xform
			holder = holder.get_parent() as Node3D
		var verts: PackedVector3Array = PackedVector3Array()
		for surface: int in range(mi.mesh.get_surface_count()):
			var own: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			verts.append_array(xform * own)
		root.free()
		var box: AABB = AABB(verts[0], Vector3.ZERO)
		for v: Vector3 in verts:
			box = box.expand(v)
		var outer: Dictionary[int, Vector3] = {}
		for v: Vector3 in verts:
			if v.y > box.position.y + OUTLINE_LOW * box.size.y:
				continue
			var side: int = posmod(floori(atan2(v.z, v.x) / TAU * OUTLINE_SECTORS), OUTLINE_SECTORS)
			if not outer.has(side) or Vector2(v.x, v.z).length_squared() > Vector2(outer[side].x, outer[side].z).length_squared():
				outer[side] = v
		found = {"foot": PackedVector3Array(outer.values()), "height": box.size.y}
	_outlines[species] = found
	return found


## Recipe key `set_down`: [species, x, z, metres]. One thing goes this much further into the ground, on top of what the
## rule for rocks gave it: for a place where one still sees it hang.
func _set_down() -> void:
	for entry: Variant in JsonUtil.get_array(recipe, "set_down"):
		var a: Array = entry
		var species: int = species_names.find(str(a[0]))
		var place: Vector2 = Vector2(JsonUtil.to_float(a[1]), JsonUtil.to_float(a[2]))
		for i: int in range(out_species.size()):
			if out_species[i] == species and place.distance_to(Vector2(out_pos[i].x, out_pos[i].z)) < 0.05:
				out_pos[i] = Vector3(out_pos[i].x, snappedf(out_pos[i].y - JsonUtil.to_float(a[3]), 0.001), out_pos[i].z)


## Trees authored by tools/world/author_dressing.py (recipe key `authored`): [species, x, z, yaw, scale] at fixed places
## (plots, churchyard, square). They go in first so the random zones keep their distance from them.
func _place_authored() -> void:
	var path: String = JsonUtil.get_string(recipe, "authored")
	if path == "" or not FileAccess.file_exists(path):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		return
	var root: Dictionary = parsed
	for entry: Variant in JsonUtil.get_array(root, "trees"):
		var a: Array = entry
		var species: String = str(a[0])
		var idx: int = species_names.find(species)
		if idx < 0:
			push_warning("VegetationScatter: authored species %s is not in the recipe" % species)
			continue
		var x: float = JsonUtil.to_float(a[1])
		var z: float = JsonUtil.to_float(a[2])
		var info: Dictionary = JsonUtil.get_dict(species_info, species)
		var spacing: float = JsonUtil.get_float(info, "spacing")
		if spacing > 0.0:
			_register_spacing(x, z, spacing)
		out_species.append(idx)
		out_pos.append(Vector3(snappedf(x, 0.01), snappedf(field.height_at(x, z), 0.001), snappedf(z, 0.01)))
		out_yaw.append(snappedf(JsonUtil.to_float(a[3]), 0.001))
		out_scale.append(snappedf(JsonUtil.to_float(a[4]), 0.01))


func _candidate(zone: Dictionary, zi: int, gx: int, gz: int, step: float, area_per_item: float) -> void:
	var r: RandomNumberGenerator = _rng([zi, gx, gz])
	var cx_m: float = (float(gx) + 0.5) * step
	var cz_m: float = (float(gz) + 0.5) * step
	var f: float = zone_factor(zone, zi, cx_m, cz_m)
	if f <= 0.0:
		return
	var expected: float = step * step / area_per_item * f
	var count: int = floori(expected)
	if r.randf() < expected - float(count):
		count += 1
	for k: int in range(count):
		var x: float = (float(gx) + r.randf()) * step
		var z: float = (float(gz) + r.randf()) * step
		var yaw: float = r.randf() * TAU
		var pick: float = r.randf()
		var scale_roll: float = r.randf()
		var cell_x: int = floori(x / cell_size)
		var cell_z: int = floori(z / cell_size)
		var palette: PackedStringArray = _palette_for(zone, zi, cell_x, cell_z)
		if palette.is_empty():
			continue
		var mix: Dictionary = JsonUtil.get_dict(zone, "mix")
		var total: float = 0.0
		for n: String in palette:
			total += JsonUtil.get_float(mix, n)
		var roll: float = pick * total
		var species: String = palette[palette.size() - 1]
		for n: String in palette:
			roll -= JsonUtil.get_float(mix, n)
			if roll <= 0.0:
				species = n
				break
		var info: Dictionary = JsonUtil.get_dict(species_info, species)
		if not site_ok(x, z, species):
			continue
		var spacing: float = JsonUtil.get_float(info, "spacing")
		if spacing > 0.0 and not _spacing_ok(x, z, spacing):
			continue
		if spacing > 0.0:
			_register_spacing(x, z, spacing)
		var sc: Array = JsonUtil.get_array(info, "scale")
		var scale_value: float = lerpf(JsonUtil.to_float(sc[0]), JsonUtil.to_float(sc[1]), scale_roll * scale_roll * 0.5 + scale_roll * 0.5)
		out_species.append(species_names.find(species))
		out_pos.append(Vector3(snappedf(x, 0.01), snappedf(field.height_at(x, z), 0.001), snappedf(z, 0.01)))
		out_yaw.append(snappedf(yaw, 0.001))
		out_scale.append(snappedf(scale_value, 0.01))


# ---------------------------------------------------------------------------------------------- output
## The data file: species list and cells {cx, cz, d: [species, x, y, z, yaw, scale, ...]}, sorted by cell.
func to_dictionary() -> Dictionary:
	var by_cell: Dictionary = {}
	for i: int in range(out_species.size()):
		var p: Vector3 = out_pos[i]
		var key: Vector2i = Vector2i(floori(p.x / cell_size), floori(p.z / cell_size))
		var list: Array = by_cell.get(key, [])
		list.append(i)
		by_cell[key] = list
	var keys: Array = by_cell.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var cells: Array = []
	for k: Variant in keys:
		var key: Vector2i = k
		var data: Array = []
		var list: Array = by_cell[key]
		for idx: Variant in list:
			var i: int = idx
			var p: Vector3 = out_pos[i]
			data.append_array([out_species[i], p.x, p.y, p.z, out_yaw[i], out_scale[i]])
		cells.append({"cx": key.x, "cz": key.y, "d": data})
	return {
		"seed": seed_value,
		"cell_size": cell_size,
		"species": Array(species_names),
		"count": out_species.size(),
		"cells": cells,
	}
