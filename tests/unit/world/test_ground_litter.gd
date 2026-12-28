extends TestCase
## The small things on the ground (GroundLitter): the committed places name only meshes there are, keep doorsteps and houses clear, and
## what is drawn lies on the terrain, is hidden beyond its reach, casts shadows only where it should and stops nobody.
## (That the committed file is what the recipe builds: python tools/world/scatter_litter.py --check.)

const BUILDINGS: String = "res://content_src/buildings/"
const POIS: String = "res://content_src/world/pois.json"
const FOOTPRINTS: String = "res://content_src/world/out/footprints.json"
const LIKE_FOOTPRINT: Array[String] = ["poi_inn", "poi_gate"]      # no building scene: scatter_litter.py takes their footprints
const DOORSTEP: float = 1.0          # scatter_litter.py's: no stone this close to the point STEP_OUT before a door
const STEP_OUT: float = 0.6
const ROUNDING: float = 0.01         # places are written to the centimetre
const MODULE_M: float = 2.0
const SQUARE_EYE: Vector3 = Vector3(0.0, 2.0, 12.0)

var _was: int = 1
var _litter: GroundLitter = null


func before_each() -> void:
	_was = Settings.graphics_level
	Settings.graphics_level = 1


func after_each() -> void:
	Settings.graphics_level = _was
	if _litter != null:
		_litter.apply_quality()
		_litter.free()
		_litter = null


func test_the_places_name_only_meshes_there_are() -> void:
	var data: Dictionary = _data()
	var kinds: Array = JsonUtil.get_array(data, "kinds")
	var items: Array = JsonUtil.get_array(data, "items")
	assert_true(kinds.size() > 5 and items.size() > 1000, "%d kinds, %d places" % [kinds.size(), items.size()])
	var scene: Node = (load(GroundLitter.MESHES_PATH) as PackedScene).instantiate()
	var meshes: PackedStringArray = PackedStringArray()
	for node: Node in scene.find_children("*", "MeshInstance3D", true, false):
		meshes.append(str(node.name))
	scene.free()
	for kind: Variant in kinds:
		assert_true(meshes.has(str(kind)), "ground_litter.glb has %s" % kind)
	var wrong: int = 0
	for entry: Variant in items:
		var item: Array = entry
		var kind: int = JsonUtil.to_int(item[0])
		wrong += 1 if item.size() != 6 or kind < 0 or kind >= kinds.size() or JsonUtil.to_float(item[4]) <= 0.0 else 0
	assert_eq(wrong, 0, "every place is [a kind, x, z, degrees, scale, how dry]")


func test_no_stone_on_a_doorstep_and_nothing_inside_a_house() -> void:
	var data: Dictionary = _data()
	var kinds: Array = JsonUtil.get_array(data, "kinds")
	var places: Array[Vector2] = []
	var stones: Array[Vector2] = []
	for entry: Variant in JsonUtil.get_array(data, "items"):
		var item: Array = entry
		var at: Vector2 = Vector2(JsonUtil.to_float(item[1]), JsonUtil.to_float(item[2]))
		places.append(at)
		if str(kinds[JsonUtil.to_int(item[0])]).begins_with("stones_"):
			stones.append(at)
	var houses: int = 0
	var doors: int = 0
	var pois: Dictionary = _pois()
	for file: String in DirAccess.get_files_at(BUILDINGS):
		var id: String = file.get_basename()
		if not file.ends_with(".tscn") or not pois.has(id) or id == "poi_square":
			continue
		var poi: Dictionary = pois[id]
		var centre: Vector2 = Vector2(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"))
		var yaw: float = deg_to_rad(JsonUtil.get_float(poi, "yaw"))
		var root: Node = (load(BUILDINGS + file) as PackedScene).instantiate()
		var low: Vector2 = Vector2.INF
		var high: Vector2 = -Vector2.INF
		for child: Node in root.get_children():
			var wall: Node3D = child as Node3D
			if wall == null or not wall.scene_file_path.get_file().contains("_wall-") or wall.position.y > 1.5:
				continue
			for side: float in [-0.5, 0.5]:
				var end: Vector3 = wall.position + wall.transform.basis.x.normalized() * MODULE_M * side
				low = low.min(Vector2(end.x, end.z))
				high = high.max(Vector2(end.x, end.z))
			if wall.scene_file_path.get_file().contains("-door-"):
				doors += 1
				var step: Vector3 = wall.position + wall.transform.basis.z.normalized() * STEP_OUT
				var door: Vector2 = centre + _turned(Vector2(step.x, step.z), yaw)
				for at: Vector2 in stones:
					if at.distance_to(door) < DOORSTEP - ROUNDING:
						fail("%s: a stone %.2f m from its door" % [id, at.distance_to(door)])
		root.free()
		if high.x < low.x:
			continue
		houses += 1
		var inside: int = 0
		for at: Vector2 in places:
			var local: Vector2 = _turned(at - centre, -yaw)
			inside += 1 if local.x > low.x and local.x < high.x and local.y > low.y and local.y < high.y else 0
		assert_eq(inside, 0, "nothing lies inside %s" % id)
	assert_true(houses > 15 and doors > 15 and stones.size() > 100, "%d houses, %d doors, %d stones" % [houses, doors, stones.size()])
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FOOTPRINTS))
	for entry: Variant in JsonUtil.get_array(raw, "rects"):
		var rect: Dictionary = entry
		if not LIKE_FOOTPRINT.has(JsonUtil.get_string(rect, "poi")):
			continue
		var centre: Vector2 = Vector2(JsonUtil.get_float(rect, "x"), JsonUtil.get_float(rect, "z"))
		var half: Vector2 = Vector2(JsonUtil.get_float(rect, "hx"), JsonUtil.get_float(rect, "hz"))
		var inside: int = 0
		for at: Vector2 in places:
			var local: Vector2 = _turned(at - centre, -deg_to_rad(JsonUtil.get_float(rect, "yaw"))).abs()
			inside += 1 if local.x < half.x and local.y < half.y else 0
		assert_eq(inside, 0, "nothing lies inside %s" % JsonUtil.get_string(rect, "poi"))


func test_pieces_near_the_eye_lie_on_the_ground() -> void:
	_make_litter()
	assert_eq(_litter.placed, JsonUtil.get_array(_data(), "items").size(), "every place is taken in")
	_litter.show_round(SQUARE_EYE)
	var field: HeightField = HeightField.shared()
	var checked: int = 0
	var off: int = 0
	for piece: MultiMeshInstance3D in _pieces():
		var cell: Node3D = piece.get_parent() as Node3D
		for i: int in range(piece.multimesh.instance_count):
			var at: Vector3 = cell.position + piece.multimesh.get_instance_transform(i).origin
			checked += 1
			off += 1 if absf(at.y - field.height_at(at.x, at.z)) > 0.005 else 0
	assert_true(checked > 100, "%d pieces round the square" % checked)
	assert_eq(off, 0, "pieces off the ground")


func test_cells_beyond_reach_are_hidden() -> void:
	_make_litter()
	_litter.show_round(SQUARE_EYE)
	var near: Array[Node] = _litter.get_children()
	assert_true(near.size() > 4, "%d cells round the square" % near.size())
	for cell: Node in near:
		assert_true((cell as Node3D).visible, "a cell within reach shows")
	_litter.show_round(SQUARE_EYE + Vector3(300.0, 0.0, 0.0))
	for cell: Node in near:
		assert_false((cell as Node3D).visible, "a cell left far behind is hidden")


func test_flat_things_and_the_low_level_cast_no_shadow() -> void:
	_make_litter()
	_litter.show_round(SQUARE_EYE)
	var high_reach: float = _litter.reach
	var casting: int = 0
	var flat: int = 0
	for piece: MultiMeshInstance3D in _pieces():
		var lies_flat: bool = piece.name.begins_with("straw") or piece.name.begins_with("gravel")
		flat += 1 if lies_flat else 0
		casting += 1 if piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON else 0
		assert_eq(piece.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, lies_flat, "%s at High" % piece.name)
	assert_true(flat > 0 and casting > 0, "%d flat, %d casting" % [flat, casting])
	Settings.graphics_level = 0
	assert_true(_litter.reach < high_reach, "Low lays them less far: %.0f, High %.0f" % [_litter.reach, high_reach])
	for piece: MultiMeshInstance3D in _pieces():
		assert_eq(piece.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s at Low" % piece.name)


func test_a_cell_is_cheap_to_draw() -> void:
	_make_litter()
	_litter.show_round(SQUARE_EYE)
	for cell: Node in _litter.get_children():
		var seen: PackedStringArray = PackedStringArray()
		for child: Node in cell.get_children():
			var family: String = child.name.get_slice("_", 0)
			assert_false(seen.has(family), "one shape of %s in a cell" % family)
			seen.append(family)
			assert_eq((child as MultiMeshInstance3D).layers, WorldEnvironmentController.SMALL_THINGS_LAYER, "%s is a small thing" % child.name)
	var light: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	(Engine.get_main_loop() as SceneTree).root.add_child(light)
	for far: DirectionalLight3D in [light.sun, light.moon]:
		assert_eq(far.shadow_caster_mask & WorldEnvironmentController.SMALL_THINGS_LAYER, 0, "%s draws no shadow of small things" % far.name)
		assert_true(far.light_cull_mask & WorldEnvironmentController.SMALL_THINGS_LAYER != 0, "%s lights them" % far.name)
	light.free()


func test_nothing_of_it_is_solid() -> void:
	_make_litter()
	_litter.show_round(SQUARE_EYE)
	assert_true(_litter.find_children("*", "CollisionObject3D", true, false).is_empty(), "no bodies")
	assert_true(_litter.find_children("*", "CollisionShape3D", true, false).is_empty(), "no shapes")


func _make_litter() -> void:
	_litter = GroundLitter.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_litter)
	_litter.set_process(false)


func _pieces() -> Array[MultiMeshInstance3D]:
	var out: Array[MultiMeshInstance3D] = []
	for cell: Node in _litter.get_children():
		for child: Node in cell.get_children():
			out.append(child as MultiMeshInstance3D)
	return out


func _data() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(GroundLitter.DATA_PATH))


func _pois() -> Dictionary:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(POIS))
	var out: Dictionary = {}
	for entry: Variant in JsonUtil.get_array(raw, "pois"):
		var poi: Dictionary = entry
		out[JsonUtil.get_string(poi, "id")] = poi
	return out


## A place in a building's own metres, turned as Godot turns it.
static func _turned(at: Vector2, yaw: float) -> Vector2:
	return Vector2(at.x * cos(yaw) + at.y * sin(yaw), -at.x * sin(yaw) + at.y * cos(yaw))
