extends TestCase
## The smoke over the roofs: the daily courses, the data, the one MultiMesh and the chimney mouths on their houses.

const HOUSE_SCENES: String = "res://scenes/world/poi/%s.tscn"
const MOUTH_REACH_M: float = 0.8
const MOUTH_OFF_M: float = 0.15

var _made: Array[Node] = []


func after_each() -> void:
	for node: Node in _made:
		if is_instance_valid(node):
			node.free()
	_made.clear()


func _poses() -> Dictionary:
	var out: Dictionary = {}
	var root: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DressingField.POIS_PATH))
	for entry: Variant in JsonUtil.get_array(root, "pois"):
		var poi: Dictionary = entry
		out[JsonUtil.get_string(poi, "id")] = Vector3(JsonUtil.get_float(poi, "x"), JsonUtil.get_float(poi, "z"), JsonUtil.get_float(poi, "yaw"))
	return out


func _hearths() -> Array:
	return JsonUtil.get_array(HearthSmoke.read(HearthSmoke.DATA_PATH), "hearths")


func _mouth(spec: Dictionary) -> Vector3:
	var at: Array = JsonUtil.get_array(spec, "at")
	return Vector3(JsonUtil.to_float(at[0]), JsonUtil.to_float(at[1]), JsonUtil.to_float(at[2]))


func test_a_course_at_its_keys_between_them_and_round_midnight() -> void:
	var course: Array = [[4.0, 0.2], [8.0, 1.0], [20.0, 0.6]]
	assert_almost(HearthSmoke.strength_at(course, 4.0), 0.2)
	assert_almost(HearthSmoke.strength_at(course, 8.0), 1.0)
	assert_almost(HearthSmoke.strength_at(course, 20.0), 0.6)
	assert_almost(HearthSmoke.strength_at(course, 6.0), 0.6)
	assert_almost(HearthSmoke.strength_at(course, 14.0), 0.8)
	assert_almost(HearthSmoke.strength_at(course, 0.0), 0.4)
	assert_almost(HearthSmoke.strength_at(course, 24.0), 0.4)
	assert_almost(HearthSmoke.strength_at(course, 22.0), 0.5)
	assert_almost(HearthSmoke.strength_at(course, 2.0), 0.3)


func test_the_file_names_real_houses_and_courses() -> void:
	var data: Dictionary = HearthSmoke.read(HearthSmoke.DATA_PATH)
	var fires: Dictionary = JsonUtil.get_dict(data, "fires")
	var poses: Dictionary = _poses()
	assert_true(_hearths().size() > 0, "hearths")
	for entry: Variant in _hearths():
		var spec: Dictionary = entry
		var house: String = JsonUtil.get_string(spec, "house")
		assert_true(poses.has(house), "house " + house)
		assert_true(fires.has(JsonUtil.get_string(spec, "fire")), "fire of " + house)
		assert_true(JsonUtil.get_string(spec, "kind") in [HearthSmoke.KIND_CHIMNEY, HearthSmoke.KIND_THATCH], "kind of " + house)
	for course_name: String in fires:
		var before: float = -1.0
		for key_entry: Variant in JsonUtil.get_array(fires, course_name):
			var key: Array = key_entry
			var hour: float = JsonUtil.to_float(key[0])
			var strength: float = JsonUtil.to_float(key[1])
			assert_true(hour > before and hour < 24.0, "%s: hours ascend" % course_name)
			assert_true(strength >= 0.0 and strength <= 1.0, "%s: strength %f" % [course_name, strength])
			before = hour


func test_every_hearth_is_one_multimesh() -> void:
	var t: HearthSmokeTuning = load(HearthSmokeTuning.PATH) as HearthSmokeTuning
	var smoke: HearthSmoke = HearthSmoke.new()
	_made.append(smoke)
	smoke.build(_poses(), HeightField.shared(), Vector3.ZERO)
	var expected: int = 0
	for entry: Variant in _hearths():
		var spec: Dictionary = entry
		expected += t.puffs_thatch if JsonUtil.get_string(spec, "kind") == HearthSmoke.KIND_THATCH else t.puffs_chimney
	var draws: Array[Node] = smoke.find_children("*", "MultiMeshInstance3D", true, false)
	assert_eq(draws.size(), 1)
	assert_eq((draws[0] as MultiMeshInstance3D).multimesh.instance_count, expected)
	assert_eq(smoke.puff_count(), expected)
	smoke.refresh(7.5)
	for i: int in range(smoke.puff_count()):
		var data: Color = smoke.puff_data(i)
		assert_true(data.r >= 0.0 and data.r <= 1.0 and data.g >= 0.0 and data.g <= 1.0, "seed and phase of %d" % i)
		assert_true(data.b == 0.0 or data.b == 1.0, "kind of %d" % i)
		assert_true(data.a > 0.0 and data.a <= 1.0, "strength of %d" % i)


func test_chimney_mouths_lie_on_their_houses() -> void:
	var checked: int = 0
	for entry: Variant in _hearths():
		var spec: Dictionary = entry
		var house: String = JsonUtil.get_string(spec, "house")
		if house != "poi_baker" and house != "poi_house_5":
			continue
		var mouth: Vector3 = _mouth(spec)
		var place: Node3D = (load(HOUSE_SCENES % house) as PackedScene).instantiate() as Node3D
		_made.append(place)
		var top: float = -INF
		for node: Node in place.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = node as MeshInstance3D
			var xf: Transform3D = mi.transform
			var up: Node = mi.get_parent()
			while up != place:
				var parent: Node3D = up as Node3D
				if parent != null:
					xf = parent.transform * xf
				up = up.get_parent()
			for vertex: Vector3 in mi.mesh.get_faces():
				var v: Vector3 = xf * vertex
				if Vector2(v.x - mouth.x, v.z - mouth.z).length() <= MOUTH_REACH_M:
					top = maxf(top, v.y)
		assert_almost(top, mouth.y, MOUTH_OFF_M, "top of the chimney of " + house)
		checked += 1
	assert_eq(checked, 2)
