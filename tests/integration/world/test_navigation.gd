extends TestCase
## M1-16: every point of interest inside the built area is reachable on the navigation meshes from
## the arrival point (0, 470). Uses the static slice world: all 48 chunk regions are present.
## P3-103: the ground knows houses, so a POI whose centre lies inside one (or in the church, or in the well) is asked for
## at the point in front of its door instead (the `outside` of an exported place). With the solids in, the ground has
## three times the polygons, so the paths are searched without the default limit of 4096 (NavProbe.whole_path).
const PLACE_FOR_POI: Dictionary[String, StringName] = {"poi_church": &"plc_church_door", "poi_square": &"plc_well",
		"poi_smith": &"plc_forge_work"}

const POIS_PATH: String = "res://content_src/world/pois.json"

var _world: Node3D
var _field: HeightField
var _map: RID


## before_each is not awaited by the runner, so each test awaits this itself.
func _setup_world() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	_field = HeightField.load_default()
	var packed: PackedScene = load(TerrainConsts.SLICE_STATIC_PATH) as PackedScene
	assert_true(packed != null, "slice_world_static.tscn loads")
	_world = packed.instantiate() as Node3D
	tree.root.add_child(_world)
	_map = tree.root.world_3d.navigation_map
	NavigationServer3D.map_set_use_async_iterations(_map, false)     # ready when asked, however fast the frames run
	# The server builds the map asynchronously and merges region edges in later iterations. Wait on server
	# state, never on a frame count (frames are not wall-clock under --fixed-fps): force a synchronisation each
	# frame until every POI of the built area has a probe path ending at it. The tests below still assert every
	# POI path themselves; if the map never gets ready they fail loudly.
	var guard: int = 0
	while not _probe_ready() and guard < 900:
		NavigationServer3D.map_force_update(_map)
		await tree.physics_frame
		guard += 1


func _probe_ready() -> bool:
	var start: Vector3 = _ground(0.0, 470.0)
	for entry: Dictionary in _pois():
		var goal: Vector3 = _goal(entry)
		var path: PackedVector3Array = NavProbe.whole_path(_map, start, goal)
		if path.size() < 2:
			return false
		var last: Vector3 = path[path.size() - 1]
		if Vector2(last.x, last.z).distance_to(Vector2(goal.x, goal.z)) >= 1.5:
			return false
	return true


func after_each() -> void:
	if _world != null:
		_world.queue_free()


func _in_built_area(x: float, z: float) -> bool:
	var in_a: bool = x >= -128.0 and x <= 256.0 and z >= -128.0 and z <= 320.0
	var in_b: bool = x >= -64.0 and x <= 64.0 and z >= 320.0 and z <= 512.0
	return in_a or in_b


func _pois() -> Array[Dictionary]:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(POIS_PATH))
	var root: Dictionary = parsed
	var list: Array = root["pois"]
	var out: Array[Dictionary] = []
	for entry: Dictionary in list:
		var x: float = entry["x"]
		var z: float = entry["z"]
		if _in_built_area(x, z):
			out.append(entry)
	return out


## Where a POI is asked for: its centre, or the point in front of its door.
func _goal(entry: Dictionary) -> Vector3:
	var id: String = entry["id"]
	var place_id: StringName = PLACE_FOR_POI.get(id, StringName("plc_home_" + id.trim_prefix("poi_")))
	if Content.has_def(place_id):
		return Content.place(place_id).outside
	var x: float = entry["x"]
	var z: float = entry["z"]
	return _ground(x, z)


func _ground(x: float, z: float) -> Vector3:
	return Vector3(x, _field.height_at(x, z), z)


func test_regions_exist_for_every_chunk() -> void:
	await _setup_world()
	var count: int = 0
	for node: Node in _world.find_children("Nav", "NavigationRegion3D", true, false):
		var region: NavigationRegion3D = node as NavigationRegion3D
		if region.navigation_mesh != null and region.navigation_mesh.get_polygon_count() > 0:
			count += 1
	assert_eq(count, TerrainConsts.slice_chunks().size(), "one baked region per chunk")


func test_path_from_arrival_to_every_poi() -> void:
	await _setup_world()
	var start: Vector3 = _ground(0.0, 470.0)
	var pois: Array[Dictionary] = _pois()
	assert_true(pois.size() >= 20, "found the POIs of the built area (%d)" % pois.size())
	var first: Vector3 = NavigationServer3D.map_get_closest_point(_map, start)
	assert_true(Vector2(first.x, first.z).distance_to(Vector2(start.x, start.z)) < 2.0, "arrival is on the navmesh")
	for entry: Dictionary in pois:
		var poi_id: String = entry["id"]
		var goal: Vector3 = _goal(entry)
		var x: float = goal.x
		var z: float = goal.z
		var path: PackedVector3Array = NavProbe.whole_path(_map, start, goal)
		assert_true(path.size() >= 2, "%s: a path exists" % poi_id)
		if path.size() < 2:
			continue
		var last: Vector3 = path[path.size() - 1]
		var miss: float = Vector2(last.x, last.z).distance_to(Vector2(x, z))
		assert_true(miss < 1.5, "%s: the path ends at the POI (misses by %.2f m)" % [poi_id, miss])
		var length: float = 0.0
		for k: int in range(1, path.size()):
			length += path[k - 1].distance_to(path[k])
		var straight: float = Vector2(start.x, start.z).distance_to(Vector2(x, z))
		assert_true(length < straight * 2.5 + 20.0, "%s: path of %.0f m is not absurd for %.0f m straight" % [poi_id, length, straight])
