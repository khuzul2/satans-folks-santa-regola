class_name DreamTownLight
extends Node3D
## The drowned village's light (DreamTown): a cold moon from behind the church (the only shadow), mist in the square
## and in three lanes where it can make shafts, and warm candles: afloat in loose lines that lead from the well to the
## church, the forge, the rectory and the inn's roof, on sills and doorsteps, a few hanging in the air. Few windows
## burn, one house more than the others.

const COLD: Color = Color(0.72, 0.83, 1.0)
const WARM: Color = Color(1.0, 0.55, 0.2)
const MOON_DEGREES: Vector3 = Vector3(-33.0, 157.0, 0.0)
const MOON_ENERGY: float = 1.35
const MOON_FOG_ENERGY: float = 2.1
const MIST_DENSITY: float = 0.012
## Lines from the well outward (town xz).
var _paths: Array[PackedVector2Array] = [
	PackedVector2Array([Vector2(-0.6, -1.6), Vector2(-2.6, -11.0), Vector2(-5.4, -22.0), Vector2(-5.6, -36.6)]),
	PackedVector2Array([Vector2(1.6, 0.6), Vector2(13.0, 6.5), Vector2(27.0, 14.0), Vector2(38.5, 19.5)]),
	PackedVector2Array([Vector2(1.5, -1.3), Vector2(4.5, -12.0), Vector2(14.0, -26.0), Vector2(30.0, -41.0)]),
	PackedVector2Array([Vector2(0.5, 1.8), Vector2(-0.5, 14.0), Vector2(3.0, 36.0), Vector2(8.0, 62.0), Vector2(12.5, 82.0)]),
]
## Which of them is double, like the way down a nave.
const DOUBLE: int = 0
const STEP_M: Vector2 = Vector2(1.3, 2.3)
const LAMP_EVERY_M: float = 6.5
const LAMP_ENERGY: float = 0.9
## Whose windows burn, besides the loud house's.
const LIT: Array[StringName] = [&"poi_rectory", &"poi_smith", &"poi_inn", &"poi_square_row_3", &"poi_baker",
		&"poi_priest_house", &"poi_church"]
const LIT_LEVEL: float = 0.55
const WINDOW_ENERGY: float = 0.9
const LOUD_ENERGY: float = 2.8
const ROOF_TOWARD_M: float = 6.0                 # from a drowned house's middle toward the well
const ROOF_LAMP_Y: float = 3.0


class Glows extends RefCounted:
	var at: PackedVector4Array = PackedVector4Array()
	var loud_count: int = 0

var moon: DirectionalLight3D = null
var mist: Array[FogVolume] = []
var candles: DreamCandles = null
var lamps: Array[OmniLight3D] = []
var line_lamps: int = 0                          # those of them that stand along the lines of candles
var drowned: Array[Vector4] = []                 # the panes under the water, town space: xyz, and the way they face
var drowned_place: Array[StringName] = []        # whose each of them is
var panes: Dictionary[StringName, MeshInstance3D] = {}
var loud: StringName = &""
var _window_lamps: Dictionary[StringName, Array] = {}
var _share: float = 1.0
var _order: PackedInt32Array = PackedInt32Array()       # the candles that go out with the player's own, farthest first
var _rng: RandomNumberGenerator = DreamDressing._rng(41)


## `share`: of the free candles and line lamps, how many burn (DreamTownShadow); `bare`: no free candle stands there.
func build(town: DreamTownBuild.Town, keep_clear: PackedVector2Array, held: int, share: float = 1.0,
		bare: PackedVector2Array = PackedVector2Array()) -> void:
	name = "TownLight"
	_build_moon()
	_build_mist()
	var list: Array[DreamCandles.Candle] = []
	_share = share
	_lines(town, keep_clear, list)
	var sills: Array[DreamCandles.Candle] = []
	_sills_and_steps(town, sills)
	list.append_array(_thin(sills))
	var roof: Array[DreamCandles.Candle] = []
	_roof(town, roof)
	list.append_array(_thin(roof))
	var air: Array[DreamCandles.Candle] = []
	_air(air)
	list.append_array(_thin(air))
	for spot: Vector2 in bare:
		list.assign(list.filter(func(c: DreamCandles.Candle) -> bool: return Vector2(c.at.x, c.at.z).distance_to(spot) > 1.1))
	var reach: Array[Vector2] = []
	for i: int in range(list.size()):
		reach.append(Vector2(Vector2(list[i].at.x, list[i].at.z).length(), float(i)))
	reach.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	for r: Vector2 in reach:
		_order.append(int(r.y))
	for i: int in range(held):
		list.append(DreamCandles.Candle.new(DreamCandles.Where.PLACE, Vector3(0.0, -5.0, 0.0), 0.0, 0.0))
	candles = DreamCandles.new()
	add_child(candles)
	candles.build(list)
	var under: Array[DreamTownBuild.Pane] = []
	for w: DreamTownBuild.Pane in town.windows:
		if w.at.y < -0.25 and w.at.y > -6.5 and Vector2(w.at.x, w.at.z).length() < 100.0:
			under.append(w)
	under.sort_custom(func(a: DreamTownBuild.Pane, b: DreamTownBuild.Pane) -> bool:
		return Vector2(a.at.x, a.at.z).length_squared() < Vector2(b.at.x, b.at.z).length_squared())
	for w: DreamTownBuild.Pane in under:
		drowned.append(Vector4(w.at.x, w.at.y, w.at.z, atan2(w.out.x, w.out.z)))
		drowned_place.append(w.place)


## The candles the fading of the player's own takes with it, farthest first.
func order() -> PackedInt32Array:
	return _order


## Lights one building's windows more than all others. One whose windows are all under the water (the inn) burns above it.
func set_loud_house(id: StringName, town: DreamTownBuild.Town) -> void:
	loud = id
	for house: StringName in panes:
		var level: float = 1.0 if house == id else (LIT_LEVEL if LIT.has(house) else 0.0)
		panes[house].set_instance_shader_parameter(&"night_level", level)
	for house: StringName in _window_lamps:
		for lamp: OmniLight3D in _window_lamps[house]:
			lamp.queue_free()
			lamps.erase(lamp)
	_window_lamps.clear()
	var per_house: Dictionary[StringName, int] = {}
	for w: DreamTownBuild.Pane in town.windows:
		var is_loud: bool = w.place == id
		if w.at.y < 0.2 or not (is_loud or LIT.has(w.place)):
			continue
		var n: int = per_house.get(w.place, 0)
		if n >= (5 if is_loud else 2):
			continue
		per_house[w.place] = n + 1
		var lamp: OmniLight3D = _omni(w.at + w.out * 0.45, LOUD_ENERGY if is_loud else WINDOW_ENERGY, 9.0 if is_loud else 5.5)
		if not _window_lamps.has(w.place):
			_window_lamps[w.place] = []
		_window_lamps[w.place].append(lamp)
	var home: DreamTownBuild.House = town.house(id)
	if home != null and not per_house.has(id):
		var toward: Vector2 = -Vector2(home.at.x, home.at.z).normalized() * ROOF_TOWARD_M
		_window_lamps[id] = [_omni(Vector3(home.at.x + toward.x, ROOF_LAMP_Y, home.at.z + toward.y), LOUD_ENERGY, 14.0)]


## The drowned panes for the water to glow with, at most `most`: the loud house's first, then the nearest the well.
## `loud_count` in the answer's x is how many of them are the loud house's.
func glows(most: int, depth: float) -> Glows:
	var out: Glows = Glows.new()
	for pass_: int in range(2):
		for i: int in range(drowned.size()):
			if (drowned_place[i] == loud) == (pass_ == 0) and out.at.size() < most:
				out.at.append(drowned[i] + Vector4(0.0, depth, 0.0, 0.0))
				out.loud_count += 1 if pass_ == 0 else 0
	return out


## Everything warm that is not a candle goes down with the candles: `left` is 1..0.
func dim(left: float) -> void:
	for lamp: OmniLight3D in lamps:
		var reach: float = Vector2(lamp.position.x, lamp.position.z).length()
		lamp.light_energy = JsonUtil.to_float(lamp.get_meta(&"energy")) * clampf((left * 110.0 - reach) / 10.0 + 0.15, 0.0, 1.0)


func _build_moon() -> void:
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = COLD
	moon.light_energy = MOON_ENERGY
	moon.light_cull_mask = 0xFFFFF & ~DreamPlace.VILLAGE_LAYER
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 80.0
	moon.light_volumetric_fog_energy = MOON_FOG_ENERGY
	moon.light_angular_distance = 0.0
	moon.shadow_blur = 1.6
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.rotation_degrees = MOON_DEGREES
	add_child(moon)


func _build_mist() -> void:
	_fog(Vector3(0.0, 4.0, -6.0), Vector3(24.0, 10.0, 26.0), 0.0, MIST_DENSITY)
	_fog(Vector3(-4.0, 5.0, -30.0), Vector3(14.0, 13.0, 20.0), 0.0, MIST_DENSITY)
	_fog(Vector3(22.0, 4.0, 11.0), Vector3(9.0, 10.0, 26.0), 1.1, MIST_DENSITY)
	_fog(Vector3(1.0, 3.0, 27.0), Vector3(12.0, 8.0, 30.0), 0.1, MIST_DENSITY)


func _fog(at: Vector3, size: Vector3, yaw: float, density: float) -> void:
	var fog: FogVolume = FogVolume.new()
	fog.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fog.size = size
	fog.position = at
	fog.rotation.y = yaw
	var mat: FogMaterial = FogMaterial.new()
	mat.density = density
	mat.albedo = DreamLook.FOG_ALBEDO
	mat.edge_fade = 0.4
	mat.height_falloff = 0.05
	fog.material = mat
	add_child(fog)
	mist.append(fog)


func _omni(at: Vector3, energy: float, reach: float) -> OmniLight3D:
	var lamp: OmniLight3D = OmniLight3D.new()
	lamp.position = at
	lamp.light_color = WARM
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.3
	lamp.light_volumetric_fog_energy = 0.6
	lamp.light_cull_mask = DreamPlace.RENDER_LAYER | DreamTown.FAR_LAYER
	lamp.set_meta(&"energy", energy)
	add_child(lamp)
	lamps.append(lamp)
	return lamp


## A candle at town xz: afloat, or on the ground where it stands out of the water.
func _set_down(town: DreamTownBuild.Town, xz: Vector2, list: Array[DreamCandles.Candle]) -> void:
	var y: float = maxf(town.ground_y(xz.x, xz.y), 0.0) - 0.02
	list.append(DreamCandles.Candle.new(DreamCandles.Where.WATER, Vector3(xz.x, y, xz.y),
			_rng.randf_range(0.08, 0.2), _rng.randf_range(0.035, 0.05)))


func _lines(town: DreamTownBuild.Town, keep_clear: PackedVector2Array, list: Array[DreamCandles.Candle]) -> void:
	for n: int in range(_paths.size()):
		var path: PackedVector2Array = _paths[n]
		var length: float = 0.0
		for i: int in range(path.size() - 1):
			length += path[i].distance_to(path[i + 1])
		var sides: PackedFloat32Array = PackedFloat32Array([-0.85, 0.85] if n == DOUBLE else [0.0])
		for side: float in sides:
			var along: float = _rng.randf_range(0.0, 1.0)
			var line: Array[DreamCandles.Candle] = []
			while along < length:
				var left: float = along
				var i: int = 0
				while i < path.size() - 2 and left > path[i].distance_to(path[i + 1]):
					left -= path[i].distance_to(path[i + 1])
					i += 1
				var dir: Vector2 = (path[i + 1] - path[i]).normalized()
				var xz: Vector2 = path[i] + dir * left \
						+ Vector2(-dir.y, dir.x) * (side + _rng.randf_range(-0.45, 0.45))
				var free: bool = xz.length() > 1.7 and not town.indoors(xz, 0.3)
				for c: Vector2 in keep_clear:
					free = free and xz.distance_to(c) > 1.1
				if free:
					_set_down(town, xz, line)
				along += _rng.randf_range(STEP_M.x, STEP_M.y)
			# the two sides of the double line lose theirs by turns
			list.append_array(_thin(line, 0.25 if side > 0.0 else 0.5))
		var at: float = 3.5
		var lit: float = 0.5
		while at < length:
			var left: float = at
			var i: int = 0
			while i < path.size() - 2 and left > path[i].distance_to(path[i + 1]):
				left -= path[i].distance_to(path[i + 1])
				i += 1
			var xz: Vector2 = path[i] + (path[i + 1] - path[i]).normalized() * left
			if not town.indoors(xz, 0.2):
				lit += _share
				if lit >= 0.999:
					lit -= 1.0
					_omni(Vector3(xz.x, maxf(town.ground_y(xz.x, xz.y), 0.0) + 0.45, xz.y), LAMP_ENERGY, 5.5)
					line_lamps += 1
			at += LAMP_EVERY_M


## Every so many of `line` go out, evenly along it, the same ones each time.
func _thin(line: Array[DreamCandles.Candle], phase: float = 0.5) -> Array[DreamCandles.Candle]:
	var out: Array[DreamCandles.Candle] = []
	var owed: float = phase
	for c: DreamCandles.Candle in line:
		owed += _share
		if owed >= 0.999:
			owed -= 1.0
			out.append(c)
	return out


func _sills_and_steps(town: DreamTownBuild.Town, list: Array[DreamCandles.Candle]) -> void:
	var per_house: Dictionary[StringName, int] = {}
	for w: DreamTownBuild.Pane in town.windows:
		var n: int = per_house.get(w.place, 0)
		if w.at.y < 0.45 or w.at.y > 8.0 or n >= 3 or Vector2(w.at.x, w.at.z).length() > 70.0 \
				or (not LIT.has(w.place) and _rng.randf() > 0.25):
			continue
		per_house[w.place] = n + 1
		var at: Vector3 = w.at + w.out * 0.13 + Vector3(0.0, -0.42, 0.0)
		list.append(DreamCandles.Candle.new(DreamCandles.Where.STEP, at, _rng.randf_range(0.08, 0.16), 0.03))
	var doors: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/out/doors.json"))
	var all: Dictionary = doors
	var by_house: Dictionary = JsonUtil.get_dict(all, "doors")
	for house: DreamTownBuild.House in town.houses:
		var id: String = String(house.id)
		if not by_house.has(id) or house.far_from_well > 70.0:
			continue
		var door: Array = JsonUtil.get_array(by_house, id)[0]
		var hinge: Vector3 = Vector3(JsonUtil.to_float(door[0]), 0.0, JsonUtil.to_float(door[1]))
		for k: int in range(3):
			var local: Vector3 = hinge + Vector3(-0.25 if k == 0 else 1.25 + 0.2 * k, 0.0, 0.35 + 0.25 * float(k % 2))
			var at: Vector3 = house.at + Basis(Vector3.UP, house.yaw) * local
			_set_down(town, Vector2(at.x, at.z), list)


## A row of candles up the inn's roof, which stands out of the water.
func _roof(town: DreamTownBuild.Town, list: Array[DreamCandles.Candle]) -> void:
	var inn: DreamTownBuild.House = town.house(&"poi_inn")
	if inn == null:
		return
	var toward: Vector2 = -Vector2(inn.at.x, inn.at.z).normalized()
	# the engine's own search of the shell's triangles: tried one by one in script they took a sixth of a second
	var shell: TriangleMesh = TriangleMesh.new()
	shell.create_from_faces(town.inn_faces)
	for k: int in range(14):
		var xz: Vector2 = Vector2(inn.at.x, inn.at.z) + toward * (6.0 - 0.75 * float(k)) \
				+ Vector2(_rng.randf_range(-3.0, 3.0), _rng.randf_range(-3.0, 3.0))
		var hit: Dictionary = shell.intersect_ray(Vector3(xz.x, 30.0, xz.y), Vector3.DOWN)     # the first from above
		var top: float = -INF
		if not hit.is_empty():
			var point: Vector3 = hit["position"]
			top = point.y
		if top > 0.1:
			list.append(DreamCandles.Candle.new(DreamCandles.Where.STEP, Vector3(xz.x, top - 0.02, xz.y),
					_rng.randf_range(0.1, 0.22), 0.05))
	_omni(Vector3(inn.at.x + toward.x * 6.0, 3.0, inn.at.z + toward.y * 6.0), 1.6, 9.0)


func _air(list: Array[DreamCandles.Candle]) -> void:
	for i: int in range(34):
		var angle: float = _rng.randf_range(0.0, TAU)
		var dist: float = _rng.randf_range(4.0, 27.0)
		var at: Vector3 = Vector3(sin(angle) * dist, _rng.randf_range(3.0, 9.5), cos(angle) * dist)
		list.append(DreamCandles.Candle.new(DreamCandles.Where.OVERHEAD, at, _rng.randf_range(0.12, 0.28), 0.035))
