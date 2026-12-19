extends TestCase
## PM1-R3-F: ground-cover cards, arching ferns, the cover atlas and the tightened building footprints.


func test_cover_mesh_is_no_dearer_than_the_old_blade_carpet() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	var mesh: ArrayMesh = GrassMeshBuilder.build_cover(t.lod_patch_m[3], t.lod_clumps_per_m2[3], 0, t.cover_sward_share)
	var tris: int = mesh.get_faces().size() / 3
	var per_m2: float = float(tris) / (t.lod_patch_m[3] * t.lod_patch_m[3])
	# main carried 44 clumps/m2 x 2 blades x 1 triangle (88 per m2); the cards (plus the sward underlay, 2 triangles on a sixth of the clumps) stay within 25 % of that
	assert_true(per_m2 <= 88.0 * 1.25, "cover triangles per m2 (%f)" % per_m2)
	var arrays: Array = mesh.surface_get_arrays(0)
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	for i: int in range(0, uvs.size(), 31):
		assert_true(uvs[i].x >= 0.0 and uvs[i].x <= 1.0 and uvs[i].y >= 0.0 and uvs[i].y <= 1.0, "uv inside the cell")


func test_cover_shader_and_atlas_load() -> void:
	var shader: Shader = load(GrassField.COVER_SHADER_PATH) as Shader
	assert_not_null(shader)
	assert_true(shader.get_shader_uniform_list().size() > 8, "uniforms parsed")
	var atlas: Texture2D = load(GrassField.COVER_ATLAS_PATH) as Texture2D
	assert_not_null(atlas)
	assert_eq(atlas.get_width(), 768, "3 cells of 256")
	assert_eq(atlas.get_height(), 512, "2 cells of 256")
	var img: Image = atlas.get_image()
	if img.is_compressed():
		img.decompress()
	for cell: int in range(6):
		var opaque: int = 0
		for y: int in range(0, 256, 4):
			for x: int in range(0, 256, 4):
				if img.get_pixel((cell % 3) * 256 + x, (cell / 3) * 256 + y).a > 0.5:
					opaque += 1
		assert_true(opaque > 150 and opaque < 3600, "cell %d is a cut-out, not empty and not a full square (%d)" % [cell, opaque])


func test_fern_is_small_and_arches() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	var mesh: ArrayMesh = GrassMeshBuilder.build_fern(t.fern_fronds, t.fern_segments, t.fern_radius_m, t.fern_frond_half_width_m)
	var box: AABB = mesh.get_aabb()
	assert_true(box.size.x > 1.8 and box.size.x < 3.4 and box.size.z < 3.4, "a full clump like the kit fern (2.8 m across before the 1.2-2.2 scale), not a tuft (%s)" % str(box.size))
	assert_true(box.size.y > 0.4 and box.size.y < 1.0, "arching, not flat (%f)" % box.size.y)
	assert_true(mesh.get_faces().size() / 3 < 260, "light")
	assert_true(t.fern_fronds >= 12, "many fronds: lacy, not an agave")
	assert_not_null(load(GrassField.FERN_SHADER_PATH) as Shader)


func test_building_footprints_reach_past_the_walls() -> void:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(GrassField.FOOTPRINTS_PATH))
	assert_true(raw is Dictionary)
	var root: Dictionary = raw
	var rects: Array = JsonUtil.get_array(root, "rects")
	var boxes: Array[Dictionary] = GrassField._building_boxes()
	assert_true(boxes.size() > 5, "buildings found")
	var checked: int = 0
	for r: Variant in rects:
		var rd: Dictionary = r
		var poi: String = JsonUtil.get_string(rd, "poi")
		if poi.ends_with("_yard"):
			continue
		var size: Vector3 = boxes[checked]["size"]
		assert_true(size.x >= JsonUtil.get_float(rd, "hx") * 2.0 - 0.001, "footprint is not shrunk inside the wall (%s)" % poi)
		checked += 1
		if checked >= boxes.size():
			break
