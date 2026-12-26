extends TestCase
## LORE-2: the Dance of Death on the church's long wall. Its dance.json tells the code of the arrows where each breast is.

const DANCE: String = "res://assets/forged/textures/tex_dance/"
const CHURCH: String = "res://scenes/world/buildings/poi_church.tscn"
const MATERIAL: String = "res://assets/forged/materials/mat_dance.tres"
const CAST: Array[String] = ["npc_priest", "npc_housekeeper", "npc_innkeeper", "npc_herbalist", "npc_blacksmith", "npc_baker", "npc_hunter",
	"npc_madman", "npc_miclet", "npc_inquisitor", "npc_sacristan", "npc_captain", "npc_carter", "child", "devil"]
const PROUD_MIN: float = 0.03      # the stones of the kit wall stand out 3.3 cm at most
const PROUD_MAX: float = 0.12


func _json(file: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DANCE + file))
	var out: Dictionary = parsed
	return out


func _vec(list: Array) -> Vector3:
	return Vector3(JsonUtil.to_float(list[0]), JsonUtil.to_float(list[1]), JsonUtil.to_float(list[2]))


func test_every_figure_has_its_place_on_the_plaster() -> void:
	var made: Dictionary = _json("dance.json")
	var panel: Dictionary = JsonUtil.get_dict(made, "panel")
	var wide: float = JsonUtil.get_float(panel, "width_m")
	var high: float = JsonUtil.get_float(panel, "height_m")
	var outline: PackedVector2Array = PackedVector2Array()
	for entry: Variant in JsonUtil.get_array(_json("edge.json"), "outline_m"):
		var point: Array = entry
		outline.append(Vector2(JsonUtil.to_float(point[0]), JsonUtil.to_float(point[1])))
	var seen: Array[String] = []
	var last_u: float = 0.0
	for entry: Variant in JsonUtil.get_array(made, "figures"):
		var figure: Dictionary = entry
		var id: String = JsonUtil.get_string(figure, "id")
		var at: Vector2 = Vector2(JsonUtil.get_float(figure, "u_m"), JsonUtil.get_float(figure, "v_m"))
		seen.append(id)
		assert_true(at.x > last_u + 0.2 and at.x < wide and at.y > 0.4 and at.y < high - 0.4, "%s at %s" % [id, at])
		assert_true(Geometry2D.is_point_in_polygon(at, outline), "%s stands on plaster that is still there" % id)
		last_u = at.x
	for id: String in CAST:
		assert_eq(seen.count(id), 1, id)
	assert_eq(seen.size(), CAST.size())


func test_the_painting_hangs_on_the_wall_towards_the_graves() -> void:
	var panel: Dictionary = JsonUtil.get_dict(_json("dance.json"), "panel")
	var origin: Vector3 = _vec(JsonUtil.get_array(panel, "origin"))
	var right: Vector3 = _vec(JsonUtil.get_array(panel, "right"))
	var normal: Vector3 = _vec(JsonUtil.get_array(panel, "normal"))
	var size: Vector2 = Vector2(JsonUtil.get_float(panel, "width_m"), JsonUtil.get_float(panel, "height_m"))
	assert_true(right.cross(Vector3.UP).is_equal_approx(normal), "right, up and normal belong together")
	var church: Node3D = (load(CHURCH) as PackedScene).instantiate() as Node3D
	var mesh: Mesh = (church.get_node(^"Mesh") as MeshInstance3D).mesh
	var found: int = -1
	for i: int in range(mesh.get_surface_count()):
		if mesh.surface_get_material(i).resource_path == MATERIAL:
			found = i
	assert_true(found >= 0, "the baked church carries the painting")
	if found >= 0:
		var arrays: Array = mesh.surface_get_arrays(found)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var front: int = 0
		for i: int in range(points.size()):
			var off: Vector3 = points[i] - origin
			var spot: Vector2 = Vector2(off.dot(right), off.y)
			assert_true(uvs[i].is_equal_approx(Vector2(spot.x / size.x, 1.0 - spot.y / size.y)), "picture and metres agree at %s" % spot)
			if normals[i].dot(normal) > 0.99:
				front += 1
				assert_almost(off.dot(normal), 0.0, 0.001)
		assert_true(front > 100, "the sheet looks at the graveyard (%d corners)" % front)
	assert_true(origin.x - 4.0 > PROUD_MIN and origin.x - 4.0 < PROUD_MAX, "proud of the stone by %.3f m" % (origin.x - 4.0))
	church.free()


## No red in it, nothing chalk white, and the bones stand well off the ground behind them.
func test_the_colours_are_bone_soot_and_grey() -> void:
	var report: Dictionary = _json("report.json")
	assert_true(JsonUtil.get_float(report, "max_chroma") <= 24.0, "colour")
	assert_true(JsonUtil.get_float(report, "contrast_bones_to_field_linear") >= 3.0, "contrast")
	assert_true(JsonUtil.get_float(report, "bones_mean") <= 225.0, "never pure white")
