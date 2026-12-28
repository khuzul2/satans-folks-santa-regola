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
	var south: int = _all(FarForest.south_cells(HeightField.shared(), t)).size()
	var card: Mesh = FarForest.card_mesh()
	var verts: PackedVector3Array = card.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_eq(verts.size(), 3, "one triangle per tree")
	var tris: int = (slice + ring + south) * (verts.size() / 3)
	print("[FARHILLS] slice=%d ring=%d south=%d tris=%d" % [slice, ring, south, tris])
	assert_true(slice > 1000 and ring > 4000, "a forest, got %d and %d" % [slice, ring])
	assert_true(slice + ring + south <= FarForest.BUDGET_INSTANCES, "instances %d" % (slice + ring + south))
	assert_true(tris <= FarForest.BUDGET_TRIANGLES, "triangles %d" % tris)


## P3-86: behind the arrival the floor beyond the road's end and both walls are wooded; the road itself stays open.
func test_trees_close_the_south_end_behind_the_arrival() -> void:
	var t: FarLandTuning = _tuning()
	var ahead: int = 0
	var west: int = 0
	var east: int = 0
	var on_road: int = 0
	for xf: Transform3D in _all(FarForest.south_cells(HeightField.shared(), t)):
		var at: Vector2 = Vector2(xf.origin.x, xf.origin.z)
		ahead += 1 if absf(at.x) < 10.0 and at.y >= t.south_from_z - t.south_ragged_m else 0
		west += 1 if at.x < -40.0 else 0
		east += 1 if at.x > 40.0 else 0
		on_road += 1 if absf(at.x) < t.south_walls_x - t.south_ragged_m and at.y < t.south_from_z - t.south_ragged_m else 0
	assert_true(ahead > 10 and west > 40 and east > 40, "ahead %d, west %d, east %d" % [ahead, west, east])
	assert_eq(on_road, 0, "trees on the last stretch of the road")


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
		if absf(at.x) < t.road_clear and at.y > t.road_clear_from_z and at.y < t.road_clear_to_z:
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


func test_every_far_material_caps_its_fog_under_the_sky() -> void:
	var t: FarLandTuning = _tuning()
	assert_true(t.fog_sky_gain < 1.0 and t.fog_sky_gain_dim < 1.0, "a gain of 1 or more lets a hill be paler than the sky")
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	var haze: FarHaze = ctrl.get_node("FarHaze") as FarHaze
	var materials: Array[ShaderMaterial] = [FarHaze.tree_material(true), FarHaze.tree_material(false), FarHaze.stand_in_material(),
			load(FarHaze.TERRAIN_MATERIAL) as ShaderMaterial]
	for path: String in FarHaze.BACKDROP_MESHES:
		materials.append((load(path) as Mesh).surface_get_material(0) as ShaderMaterial)
	for case: Array in [[Enums.Weather.CLEAR, 12.0, t.fog_sky_gain], [Enums.Weather.FOG, 12.0, t.fog_sky_gain_dim],
			[Enums.Weather.CLEAR, 23.0, t.fog_sky_gain_dim]]:
		var weather: int = case[0]
		var hour: float = case[1]
		var gain: float = case[2]
		ctrl.force_state(weather, 1)
		ctrl.apply_hour(hour, 0.0)
		haze.sync()
		var sky: ProceduralSkyMaterial = ctrl.sky_material
		var horizon: Color = sky.sky_horizon_color.srgb_to_linear() * sky.sky_energy_multiplier
		var top: Color = sky.sky_top_color.srgb_to_linear() * sky.sky_energy_multiplier
		var label: String = "weather %d at %.0f:00" % [weather, hour]
		for mat: ShaderMaterial in materials:
			var got: float = mat.get_shader_parameter(&"far_sky_gain")
			assert_almost(got, gain, 0.005, label + " gain")
			var h: Vector3 = mat.get_shader_parameter(&"far_sky_horizon")
			assert_true(h.is_equal_approx(Vector3(horizon.r, horizon.g, horizon.b)), label + " horizon")
			var up: Vector3 = mat.get_shader_parameter(&"far_sky_top")
			assert_true(up.is_equal_approx(Vector3(top.r, top.g, top.b)), label + " top")
			var curve: float = mat.get_shader_parameter(&"far_sky_curve")
			assert_almost(curve, sky.sky_curve, 0.0001, label + " curve")
			var affect: float = mat.get_shader_parameter(&"far_sky_affect")
			assert_almost(affect, ctrl.environment.fog_sky_affect, 0.0001, label + " sky affect")
	ctrl.free()


func test_unloaded_chunks_and_only_those_have_a_visible_stand_in() -> void:
	var streamer: WorldStreamer = WorldStreamer.new()   # outside the tree: it streams nothing by itself
	var stand_in: FarTerrain = FarTerrain.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(stand_in)
	var keys: Array[Vector2i] = TerrainConsts.slice_chunks()
	var held: Array[Vector2i] = [keys[0], keys[keys.size() - 1]]
	for loaded: Array[Vector2i] in [held, [] as Array[Vector2i], keys]:
		streamer._loaded.clear()
		for key: Vector2i in loaded:
			streamer._loaded[key] = null
		stand_in.sync(streamer)
		var wrong: int = 0
		for key: Vector2i in keys:
			var node: MeshInstance3D = stand_in.get_node_or_null(TerrainConsts.chunk_name(key.x, key.y)) as MeshInstance3D
			if node == null or node.visible == loaded.has(key) or node.material_override != FarHaze.stand_in_material():
				wrong += 1
		assert_eq(wrong, 0, "with %d chunks loaded" % loaded.size())
	stand_in.free()
	streamer.free()


func test_the_stand_in_ground_is_not_part_of_the_forest_the_indoor_cull_hides() -> void:
	var poi: Node = (load("res://scenes/world/poi/poi_far_forest.tscn") as PackedScene).instantiate()
	assert_true(poi.get_node_or_null("FarForest") is FarForest, "forest")
	assert_true(poi.get_node_or_null("FarTerrain") is FarTerrain, "stand-in ground beside it")
	assert_false(poi is FarForest, "the root is not the forest")
	poi.free()


## VIS-16: no far hill is paler than the sky behind it, whatever the fog's own colour; and the fog written is that one.
func test_the_far_fog_shader_caps_its_colour_under_the_sky() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/far_fog.gdshaderinc")
	assert_true(code.contains("vec3 fog = far_fog_color * min(1.0, far_sky_gain * dot(sky, luma) / max(over, 0.00001));"), "the cap")
	assert_true(code.contains("return ((1.0 - mist) * amount * fog + mist * far_mist_color - engine * far_fog_color) * keep;"), "used")


func test_the_stand_in_ground_follows_the_streamer_each_frame() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var streamer: WorldStreamer = WorldStreamer.new()
	streamer.chunk_dir = "res://no_chunks_here/"     # it streams nothing
	tree.root.add_child(streamer)
	var stand_in: FarTerrain = FarTerrain.new()
	tree.root.add_child(stand_in)
	var key: Vector2i = TerrainConsts.slice_chunks()[0]
	var path: NodePath = NodePath(TerrainConsts.chunk_name(key.x, key.y))
	for held: bool in [true, false]:
		if held:
			streamer._loaded[key] = null
		else:
			streamer._loaded.erase(key)
		stand_in._process(0.0)
		var node: MeshInstance3D = stand_in.get_node_or_null(path) as MeshInstance3D
		assert_not_null(node, "built by sync")
		if node != null:
			assert_eq(node.visible, not held, "held %s" % held)
	stand_in.free()
	streamer.free()


## VIS-16: the stand-in draws the road from the splat's unbroken track, not from the road maps alone.
func test_the_far_road_is_taken_from_the_whole_track() -> void:
	var code: String = (load("res://shaders/far_terrain.gdshader") as Shader).code
	assert_true(code.contains("road_k = max(road_k, smoothstep(0.35, 0.75, sw.r)"))
	var splat: Image = (load("res://assets/forged/world/splat.png") as Texture2D).get_image()
	var holes: int = 0
	var roads: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content_src/world/roads.json"))
	for road: Variant in JsonUtil.get_array(roads, "roads"):
		var row: Dictionary = road
		if JsonUtil.get_string(row, "id") != "south_road":
			continue
		var points: Array = JsonUtil.get_array(row, "points")
		for i: int in range(points.size() - 1):
			var a: Array = points[i]
			var b: Array = points[i + 1]
			var from: Vector2 = Vector2(JsonUtil.to_float(a[0]), JsonUtil.to_float(a[1]))
			var to: Vector2 = Vector2(JsonUtil.to_float(b[0]), JsonUtil.to_float(b[1]))
			for step_i: int in range(int(from.distance_to(to))):
				var at: Vector2 = from.move_toward(to, float(step_i))
				if at.y >= 469.0:      # the road's first point lies in the bare arrival yard's edge (P3-86)
					continue
				# the drawn line is a spline through the points: look for the track beside the straight run too
				var best: float = 0.0
				for side: int in range(-4, 5):
					best = maxf(best, splat.get_pixel(int(at.x) + side + 512, int(at.y) + 512).r)
				if best < 0.75:
					holes += 1
	assert_eq(holes, 0, "the track has no gap along the south road")


## LORE-3: a corner of the terrain 130 m from the well's west side stood out as a pale slab, for the far tone was only half laid on
## there. At the terrain's edge it is whole wherever the village sees that edge, and the ground and its stand-in agree on it.
func test_the_terrains_edge_has_the_far_tone_before_the_backdrop_shows() -> void:
	var ground: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	var stand_in: String = FileAccess.get_file_as_string("res://shaders/far_terrain.gdshader")
	for head: String in ["float far_edge_k(vec2 xz) {", "float far_hill_near(float dist, float edge_k) {"] as Array[String]:
		var body: String = ground.get_slice(head, 1).get_slice("\n}", 0)
		assert_true(ground.contains(head) and body.contains("return"), head)
		assert_eq(stand_in.get_slice(head, 1).get_slice("\n}", 0), body, "the same in both: " + head)
	for code: String in [ground, stand_in] as Array[String]:
		assert_false(code.contains("smoothstep(far_hill_dist"), "the plain distance is not used past far_hill_near")
		var band: PackedFloat64Array = code.get_slice("uniform vec2 far_edge_dist = vec2(", 1).get_slice(")", 0).split_floats(", ")
		assert_true(band.size() == 2 and band[0] > 0.0 and band[0] < band[1], "a soft start, got %s" % band)
		# the north-west corner, and the houses nearest to it
		assert_true(band.size() == 2 and band[1] < Vector2(-128.0, -128.0).distance_to(Vector2(-74.0, -10.0)), "whole at the corner, got %s" % band)
	assert_true((load(GroundMaterials.TERRAIN) as ShaderMaterial).get_shader_parameter(&"far_edge_dist") == null, "the terrain keeps the shader's own")


## LORE-3: and beyond a certain distance that edge is drawn as the backdrop's wood itself, by the same colours and the same sums.
func test_the_terrains_far_edge_is_the_backdrops_wood() -> void:
	var backdrop: String = FileAccess.get_file_as_string("res://src/world/backdrop_rock.gdshader")
	var copy: String = FileAccess.get_file_as_string("res://shaders/inc/far_canopy.gdshaderinc")
	for pair: Array in [["forest_dark : source_color = ", "far_canopy_dark : source_color = "], ["forest_light : source_color = ", "far_canopy_light : source_color = "],
			["float crowns = ", "float crowns = "], ["vec3 canopy = mix(forest_dark, forest_light, ", "return mix(far_canopy_dark, far_canopy_light, "]]:
		var there: String = pair[0]
		var here: String = pair[1]
		var want: String = backdrop.get_slice(there, 1).get_slice(";", 0)
		assert_true(backdrop.contains(there), there)
		assert_eq(copy.get_slice(here, 1).get_slice(";", 0).replace("far_canopy_noise(", "vnoise("), want, here)
	for path: String in ["res://shaders/inc/master_world.gdshaderinc", "res://shaders/far_terrain.gdshader"] as Array[String]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_true(code.contains("far_canopy(v_world_pos)") and code.contains("(1.0 - far_wood)"), path + " takes its colour and loses its gloss")
