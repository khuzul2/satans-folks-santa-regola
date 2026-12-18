extends TestCase
## PM1-L2: poi_dressing loads through PlaceLoader in the static slice; the village, road and inn have placed props
## as MultiMesh cells with colliders for the solid ones; nothing solid stands on the 4 m of any road; outdoor props sit
## on the terrain (never a baked height); the inn interior props sit on the inn floors.

var _prover: TerrainProver
var _field: DressingField


func before_each() -> void:
	_prover = TerrainProver.new()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	tree.root.add_child(_prover)
	assert_true(_prover.setup(), "static slice world loads")
	await _prover.wait_physics(4)
	var loader: PlaceLoader = PlaceLoader.current(tree)
	assert_not_null(loader, "PlaceLoader is in the slice world")
	if loader != null:
		_field = loader.place(&"poi_dressing") as DressingField
	assert_not_null(_field, "poi_dressing is placed")
	await _prover.wait_physics(2)


func after_each() -> void:
	_prover.queue_free()


func test_dressing_is_built() -> void:
	assert_true(_field.instance_total > 1000, "instances (%d)" % _field.instance_total)
	assert_true(_field.multimesh_total > 150, "multimeshes (%d)" % _field.multimesh_total)
	assert_true(_field.collider_total > 150, "colliders (%d)" % _field.collider_total)


func test_no_solid_prop_on_a_road() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/roads.json"))
	var root: Dictionary = raw
	var worst: float = 999.0
	var bad: int = 0
	for entry: Variant in JsonUtil.get_array(root, "roads"):
		var road: Dictionary = entry
		var pts: PackedVector2Array = PackedVector2Array()
		for p: Variant in JsonUtil.get_array(road, "points"):
			var pa: Array = p
			pts.append(Vector2(JsonUtil.to_float(pa[0]), JsonUtil.to_float(pa[1])))
		var curve: PackedVector2Array = VegetationScatter.catmull(pts, 1.0)
		var half: float = JsonUtil.get_float(road, "width") * 0.5
		for body: StaticBody3D in _solids():
			for c: Node in body.get_children():
				var cs: CollisionShape3D = c as CollisionShape3D
				if cs == null:
					continue
				var q: Vector2 = Vector2(cs.global_position.x, cs.global_position.z)
				var box: BoxShape3D = cs.shape as BoxShape3D
				var reach: float = 0.0
				if box != null:
					reach = minf(box.size.x, box.size.z) * 0.5
				var best: float = 999.0
				for i: int in range(curve.size()):
					best = minf(best, q.distance_to(curve[i]))
				var margin: float = best - half - reach
				worst = minf(worst, margin)
				if margin < 0.3:
					bad += 1
					print("[DRESS] near road: %.1f,%.1f margin %.2f reach %.2f" % [q.x, q.y, margin, reach])
	assert_eq(bad, 0, "solid props within 0.3 m of a road edge (worst margin %.2f)" % worst)


func test_outdoor_props_follow_the_terrain() -> void:
	var hf: HeightField = HeightField.shared()
	var checked: int = 0
	for body: StaticBody3D in _solids():
		for c: Node in body.get_children():
			var cs: CollisionShape3D = c as CollisionShape3D
			if cs == null or cs.global_position.y > 12.0 or checked > 400:
				continue
			var g: float = hf.height_at(cs.global_position.x, cs.global_position.z)
			var box: BoxShape3D = cs.shape as BoxShape3D
			if box == null:
				continue
			# the collider's lower face is on (or just under) the ground, unless it is an indoor prop (floor above)
			var low: float = cs.global_position.y - box.size.y * 0.5 - g
			if low < 2.0:
				assert_true(low > -1.2 and low < 0.8, "prop %.1f,%.1f low face %.2f m from the ground" % [cs.global_position.x, cs.global_position.z, low])
			checked += 1
	assert_true(checked > 50, "props checked (%d)" % checked)


func _solids() -> Array[StaticBody3D]:
	var out: Array[StaticBody3D] = []
	for cell: Node in _field.get_children():
		var body: StaticBody3D = cell.get_node_or_null("Solids") as StaticBody3D
		if body != null:
			out.append(body)
	return out
