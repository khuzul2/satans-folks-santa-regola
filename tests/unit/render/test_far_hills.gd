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
	var indices: PackedInt32Array = card.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
	var tris: int = (slice + ring) * (indices.size() / 3)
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


func test_ridges_are_layered_only_in_clear_daylight() -> void:
	var t: FarLandTuning = _tuning()
	assert_almost(FarHaze.day_weight(0.31, 484.0, t), 1.0, 0.0001, "clear noon")
	assert_almost(FarHaze.day_weight(0.013, 99.0, t), 0.0, 0.0001, "clear night")
	assert_almost(FarHaze.day_weight(0.28, 224.0, t), 0.0, 0.0001, "fog weather by day")


func test_fog_never_outshines_the_sky_by_day_and_night_is_untouched() -> void:
	var t: FarLandTuning = _tuning()
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	for weather: int in [Enums.Weather.CLEAR, Enums.Weather.FOG, Enums.Weather.RAIN]:
		ctrl.force_state(weather, 1)
		for hour: float in [8.0, 8.5, 12.0, 15.0, 18.0]:
			ctrl.apply_hour(hour, 0.0)
			var env: Environment = ctrl.environment
			var sky: float = ctrl.sky_luminance(t.sky_elevation_mix)
			if sky < t.day_sky_hi:
				continue
			var fog: float = env.fog_light_color.srgb_to_linear().get_luminance() * env.fog_light_energy
			var behind: float = lerpf(sky, fog, env.fog_sky_affect)
			var hill: float = fog * env.fog_density
			assert_true(hill <= behind, "weather %d at %.1f: hill %.3f sky %.3f" % [weather, hour, hill, behind])
		for hour: float in [21.0, 23.0, 1.0]:
			ctrl.apply_hour(hour, 0.0)
			assert_almost(ctrl.environment.fog_light_energy, ctrl.last.fog_energy, 0.0001, "night fog %d %.1f" % [weather, hour])
	ctrl.free()
