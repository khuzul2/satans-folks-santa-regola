extends TestCase
## VIS-7: the far forest (placement, budget, exclusions) and the far fog's limits.


func _tuning() -> FarLandTuning:
	return load(FarHaze.TUNING_PATH) as FarLandTuning


func _all(cells: Dictionary) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for key: Vector2i in cells:
		var list: Array = cells[key]
		for xf: Transform3D in list:
			out.append(xf)
	return out


func test_placement_is_the_same_every_time() -> void:
	var field: HeightField = HeightField.shared()
	var t: FarLandTuning = _tuning()
	var a: Array[Transform3D] = _all(FarForest.slice_cells(field, t)) + _all(FarForest.ring_cells(BackdropGround.load_near(), t))
	var b: Array[Transform3D] = _all(FarForest.slice_cells(field, t)) + _all(FarForest.ring_cells(BackdropGround.load_near(), t))
	assert_eq(a.size(), b.size(), "count")
	assert_true(a == b, "same transforms")


func test_counts_and_triangles_stay_within_the_budget() -> void:
	var t: FarLandTuning = _tuning()
	var slice: int = _all(FarForest.slice_cells(HeightField.shared(), t)).size()
	var ring: int = _all(FarForest.ring_cells(BackdropGround.load_near(), t)).size()
	var card: Mesh = FarForest.card_mesh()
	var verts: PackedVector3Array = card.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), 3, "one triangle per tree")
	var tris: int = (slice + ring) * (verts.size() / 3)
	print("[FARHILLS] slice=%d ring=%d tris=%d" % [slice, ring, tris])
	assert_true(slice > 1000 and ring > 4000, "a forest, got %d and %d" % [slice, ring])
	assert_true(slice + ring <= FarForest.BUDGET_INSTANCES, "instances %d" % (slice + ring))
	assert_true(tris <= FarForest.BUDGET_TRIANGLES, "triangles %d" % tris)


func test_no_tree_in_the_village_on_the_road_or_above_the_tree_line() -> void:
	var t: FarLandTuning = _tuning()
	var ground: BackdropGround = BackdropGround.load_near()
	var slice: Array[Transform3D] = _all(FarForest.slice_cells(HeightField.shared(), t))
	var ring: Array[Transform3D] = _all(FarForest.ring_cells(ground, t))
	var bad: int = 0
	for xf: Transform3D in slice + ring:
		var at: Vector2 = Vector2(xf.origin.x, xf.origin.z)
		if at.length() < t.village_radius or t.village_rect.has_point(at):
			bad += 1
		if absf(at.x) < t.road_clear and at.y > t.road_clear_from_z:
			bad += 1
		if xf.origin.y > t.tree_line + t.tree_line_jitter:
			bad += 1
	assert_eq(bad, 0, "trees where none belong")
	var off: int = 0
	for xf: Transform3D in ring:
		var hit: Vector2 = ground.sample(xf.origin.x, xf.origin.z)
		if absf(hit.x - FarForest.SINK - xf.origin.y) > 0.01 or FarForest.slice_distance(Vector2(xf.origin.x, xf.origin.z)) > t.ring_reach:
			off += 1
	assert_eq(off, 0, "ring trees on the ring's surface")
	var max_y: float = cos(deg_to_rad(t.max_slope_deg))
	var steep: int = 0
	for xf: Transform3D in ring:
		if ground.sample(xf.origin.x, xf.origin.z).y < max_y - 0.001:
			steep += 1
	assert_eq(steep, 0, "no ring tree on a face steeper than max_slope_deg")


func test_ridges_are_layered_only_in_clear_daylight() -> void:
	var t: FarLandTuning = _tuning()
	assert_almost(FarHaze.day_weight(0.31, 484.0, t), 1.0, 0.0001, "clear noon")
	assert_almost(FarHaze.day_weight(0.013, 99.0, t), 0.0, 0.0001, "clear night")
	assert_almost(FarHaze.day_weight(0.28, 224.0, t), 0.0, 0.0001, "fog weather by day")


func test_the_far_materials_follow_the_environment() -> void:
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	var haze: FarHaze = ctrl.get_node("FarHaze") as FarHaze
	assert_not_null(haze)
	ctrl.force_state(Enums.Weather.CLEAR, 1)
	ctrl.apply_hour(12.0, 0.0)
	haze.sync()
	var mat: ShaderMaterial = FarHaze.tree_material(false)
	var env: Environment = ctrl.environment
	var end: float = mat.get_shader_parameter(&"far_fog_end")
	assert_almost(end, env.fog_depth_end, 0.001, "fog end")
	var day: float = mat.get_shader_parameter(&"far_day")
	assert_almost(day, 1.0, 0.001, "clear noon layers the ridges")
	ctrl.apply_hour(23.0, 0.0)
	haze.sync()
	day = mat.get_shader_parameter(&"far_day")
	assert_almost(day, 0.0, 0.001, "night keeps the engine's fog")
	ctrl.free()
