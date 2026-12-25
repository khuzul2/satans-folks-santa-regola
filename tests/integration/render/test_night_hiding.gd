extends TestCase
## MOOD-2 and MOOD-3: the darker rooms and the pale night change the look only. What a rule reads stays the same at fixed places on
## a night road, in the square and in the inn's rooms: which lamps cover a spot (AmbushLight, the shades of game-design.md 8.8), how
## far an observer sees there and how fast suspicion grows (Perception, DetectionRules). The expected values were recorded from the
## game before these changes.

const DT: float = 0.1
const NIGHT_HOUR: float = 23.0
const POIS_PATH: String = "res://content_src/world/pois.json"
const ENVIRONMENT: String = "res://scenes/world/environment.tscn"
const PLACES: Array[String] = ["poi_square", "poi_church", "poi_inn"]
const WARMUP_FRAMES: int = 90
## Spot name -> place ("" = world), x, height above the ground of the place, z.
const SPOTS: Dictionary = {
	"road_330": ["", 0.0, 1.0, 330.0],
	"road_300": ["", 2.0, 1.0, 300.0],
	"road_200": ["", 0.0, 1.0, 200.0],
	"square_centre": ["", 0.0, 1.0, 0.0],
	"square_south": ["", 0.0, 1.0, 14.0],
	"square_west": ["", -4.0, 1.0, -3.0],           # until MOOD-8 the old cross stood here and hid it
	"behind_cross": ["", -5.6, 1.0, -1.4],
	"square_far": ["", 9.0, 1.0, 10.0],
	"tap_floor": ["poi_inn", 0.0, 1.0, -3.0],
	"tap_dark_corner": ["poi_inn", -5.0, 1.0, -5.5],
	"room_candle": ["poi_inn", 0.6, 4.0, -5.2],
	"room_bed": ["poi_inn", 2.75, 4.0, -4.45],
	"room_door": ["poi_inn", 1.6, 4.0, -5.6],
	"loft": ["poi_inn", -3.0, 4.0, -3.0],
	"corridor": ["poi_inn", 1.0, 4.0, -7.0],
	"church_nave": ["poi_church", 0.0, 1.0, -6.0],
}
## Recorded before MOOD-2 and MOOD-3 (hour 23, clear): spot -> the lamps whose light covers it.
const COVERED_CLEAR: Dictionary = {
	"church_nave": "altar_light_68 belfry_lamp_179 dormer_lamp_188 nave_light_69 porch_lamp_189 street_lamp_117 street_lamp_123 tower_lantern_185",
	"corridor": "Corridor Hearth LanternPole Loft RoomBed TableA TableB",
	"loft": "Hearth LanternPole Loft RoomBed RoomBench StairFoot StairTop TableA TableB",
	"road_200": "",
	"road_300": "",
	"road_330": "",
	"room_bed": "Corridor Hearth LanternPole Loft RoomBed RoomBench TableA TableB",
	"room_candle": "Corridor Hearth LanternPole Loft RoomBed RoomBench StairFoot TableA TableB",
	"room_door": "Corridor Hearth LanternPole Loft RoomBed RoomBench TableA TableB",
	"square_centre": "street_lamp_10 street_lamp_16 street_lamp_22",
	"square_far": "door_lamp_56 street_lamp_16 window_spill_52",
	"square_south": "street_lamp_10 street_lamp_16 window_spill_52 window_spill_99",
	"square_west": "street_lamp_10 street_lamp_22",
	"behind_cross": "street_lamp_10 street_lamp_22",
	"tap_dark_corner": "Hearth LanternPole Loft StairFoot StairTop TableA TableB",
	"tap_floor": "Hearth LanternPole Loft RoomBed RoomBench StairFoot TableA TableB",
}
const COVERED_RAIN: Dictionary = {
	"church_nave": "altar_light_68 belfry_lamp_179 dormer_lamp_188 nave_light_69 porch_lamp_189 tower_lantern_185",
	"corridor": "Corridor Hearth LanternPole Loft RoomBed TableB",
	"loft": "Hearth LanternPole Loft StairFoot TableA",
	"road_200": "",
	"road_300": "",
	"road_330": "",
	"room_bed": "Hearth LanternPole RoomBed TableB",
	"room_candle": "Corridor Hearth LanternPole Loft RoomBed TableA TableB",
	"room_door": "Corridor Hearth LanternPole Loft RoomBed TableB",
	"square_centre": "",
	"square_far": "door_lamp_56 street_lamp_16 window_spill_52",
	"square_south": "street_lamp_10 street_lamp_16",
	"square_west": "street_lamp_22",
	"behind_cross": "",
	"tap_dark_corner": "LanternPole StairFoot TableA",
	"tap_floor": "Hearth LanternPole StairFoot TableA TableB",
}
## Sight of an observer 6 m away after 0.5 s: [sight range m, suspicion without a light, suspicion with a lit lantern].
const SEEN: Dictionary = {
	"road_330": [13.100, 4.878, 45.000],
	"road_300": [13.100, 4.878, 45.000],
	"road_200": [13.100, 4.878, 45.000],
	"square_centre": [13.100, 4.878, 45.000],
	"square_south": [13.100, 4.878, 45.000],
	"square_west": [13.100, 4.878, 45.000],
	"behind_cross": [13.100, 0.000, 45.000],
	"square_far": [13.100, 4.878, 45.000],
	"tap_floor": [13.100, 0.000, 45.000],
	"tap_dark_corner": [13.100, 4.878, 45.000],
	"room_candle": [13.100, 0.000, 45.000],
	"room_bed": [13.100, 0.000, 45.000],
	"room_door": [13.100, 0.000, 45.000],
	"loft": [13.100, 0.000, 45.000],
	"corridor": [13.100, 0.000, 45.000],
	# The observer stands before the great doors, shut for good. He saw 4.878 through the 2 cm slit between the leaves until MOOD-9
	# put a solid box into the arch (arch_solid, VillageBuilder.arch_wall).
	"church_nave": [13.100, 0.000, 45.000],
}

var _tree: SceneTree
var _world: Node3D
var _env: WorldEnvironmentController
var _weather: WeatherSystem
var _field: HeightField
var _pois: Dictionary = {}


func _setup_world() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	Clock.set_hour(NIGHT_HOUR)
	_world = (load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene).instantiate() as Node3D
	_tree.root.add_child(_world)
	_env = (load(ENVIRONMENT) as PackedScene).instantiate() as WorldEnvironmentController
	_env.follow_clock = false
	_env.grass_on = false
	_world.add_child(_env)
	_weather = (load("res://scenes/world/weather/weather_system.tscn") as PackedScene).instantiate() as WeatherSystem
	_weather.follow_clock = false
	_world.add_child(_weather)
	_field = HeightField.load_default()
	var root_dict: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	for entry: Variant in JsonUtil.get_array(root_dict, "pois"):
		var poi: Dictionary = entry
		_pois[JsonUtil.get_string(poi, "id")] = poi
	var loader: PlaceLoader = PlaceLoader.current(_tree)
	for id: String in PLACES:
		loader.place(StringName(id))
	_env.apply_hour(NIGHT_HOUR)
	for i: int in range(WARMUP_FRAMES):
		await _tree.physics_frame


func after_each() -> void:
	if _world != null:
		_world.get_parent().remove_child(_world)
		_world.free()
		_world = null


func _spot(name: String) -> Vector3:
	var row: Array = SPOTS[name]
	var id: String = row[0]
	var x: float = row[1]
	var y: float = row[2]
	var z: float = row[3]
	if id == "":
		return Vector3(x, _field.height_at(x, z) + y, z)
	var poi: Dictionary = _pois[id]
	var centre: Vector3 = Vector3(JsonUtil.get_float(poi, "x"), 0.0, JsonUtil.get_float(poi, "z"))
	var turned: Vector3 = Basis(Vector3.UP, deg_to_rad(JsonUtil.get_float(poi, "yaw"))) * Vector3(x, 0.0, z)
	return Vector3(centre.x + turned.x, _field.height_at(centre.x, centre.z) + y, centre.z + turned.z)


## The rule of AmbushLight.lamp_lit, but naming every lamp that covers the spot: stricter than yes or no.
func _covering(p: Vector3, margin_m: float) -> String:
	var names: PackedStringArray = PackedStringArray()
	for node: Node in _tree.get_nodes_in_group(GroupNames.LAMP):
		var l: OmniLight3D = node as OmniLight3D
		if l != null and l.is_visible_in_tree() and l.light_energy > 0.05 and l.global_position.distance_to(p) < l.omni_range + margin_m:
			names.append(String(l.name))
	names.sort()
	return " ".join(names)


func _check_coverage(expected: Dictionary, label: String) -> void:
	var tuning: AmbushTuning = load("res://content/rules/ambush_tuning.tres") as AmbushTuning
	var found: Dictionary = {}
	for name: String in SPOTS:
		var p: Vector3 = _spot(name)
		found[name] = _covering(p, tuning.shade_lamp_margin_m)
		assert_eq(AmbushLight.lamp_lit(_tree, p, tuning.shade_lamp_margin_m), found[name] != "", "%s: AmbushLight agrees" % name)
	print("[HIDING] %s %s" % [label, JSON.stringify(found)])
	for name: String in SPOTS:
		assert_eq(found[name], expected.get(name, "not recorded"), "%s (%s)" % [name, label])


func test_the_lamps_cover_the_same_spots_at_night() -> void:
	await _setup_world()
	_check_coverage(COVERED_CLEAR, "clear")


func test_the_lamps_cover_the_same_spots_in_rain() -> void:
	await _setup_world()
	_weather.force_weather(Enums.Weather.RAIN)
	_weather.snap()
	for i: int in range(WARMUP_FRAMES):
		await _tree.physics_frame
	_check_coverage(COVERED_RAIN, "rain")


func test_perception_gives_the_same_result_at_each_spot() -> void:
	await _setup_world()
	var rules: DetectionTuning = load("res://content/rules/detection.tres") as DetectionTuning
	for name: String in SPOTS:
		var p: Vector3 = _spot(name)
		var observer: Node3D = Node3D.new()
		var target: Node3D = Node3D.new()
		_world.add_child(observer)
		_world.add_child(target)
		target.global_position = p
		observer.global_position = p + Vector3(0.0, 0.0, 6.0)
		var sense: Perception = Perception.new(observer, rules, false, rules.sight_cone_deg, 1.6)
		# the walls between are not part of what is tested: the same ray is cast before and after
		for i: int in range(5):
			sense.tick(DT, target)
		var dark: float = sense.suspicion
		var sight: float = DetectionRules.sight_range(true, sense._sample_light(target), false, rules)
		sense.detach()
		var lit_light: float = DetectionRules.player_light(sense._sample_light(target), true, rules)
		var row: Array = SEEN.get(name, [-1.0, -1.0, -1.0])
		var want_sight: float = row[0]
		var want_dark: float = row[1]
		var want_lantern: float = row[2]
		var with_lantern: float = DetectionRules.sight_range(true, lit_light, true, rules)
		assert_almost(sight, want_sight, 0.001, "%s: sight range" % name)
		assert_almost(dark, want_dark, 0.01, "%s: suspicion" % name)
		assert_almost(with_lantern, want_lantern, 0.001, "%s: sight range with a lantern" % name)
		print("[HIDING] seen \"%s\": [%.3f, %.3f, %.3f]," % [name, sight, dark, with_lantern])
		observer.free()
		target.free()
