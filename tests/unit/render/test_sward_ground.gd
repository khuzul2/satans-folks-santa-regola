extends TestCase
## VIS-36 (soft step): the ground takes the turf's tone from the turf's own rules, by day only; the turf follows the
## ground by day; the night renders as approved.

const CARDS: String = "res://shaders/grass_cover.gdshader"
const GROUND: String = "res://shaders/inc/sward_ground.gdshaderinc"
const DAY: String = "smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day))"
const RULES: String = "res://shaders/inc/sward_density.gdshaderinc"


## One copy of the rules: both include it and neither writes its own.
func test_the_ground_grows_turf_where_the_cards_do() -> void:
	for path: String in [CARDS, GROUND]:
		var code: String = FileAccess.get_file_as_string(path)
		assert_true(code.contains("#include \"%s\"" % RULES), "%s uses the shared rules" % path)
		assert_true(code.contains("sward_density(") and code.contains("sward_cover("), "%s calls them" % path)
		assert_false(code.contains("float sward_density(") or code.contains("float sward_cover(") or code.contains("sd *= "),
				"%s has no rules of its own" % path)


## The road's rim breaks up in the turf's tone and the day card runs onto it; by day both read ground_road.png.
func test_the_road_edge_is_soft_and_read_from_one_map() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var ground: String = FileAccess.get_file_as_string(GROUND)
	assert_true(ground.contains("under = mix(under * smoothstep(0.0, 1.0, edge_m), verge, smoothstep(1.2, 2.2, edge_m));"), "rim")
	assert_true(ground.contains("vec2 road = textureLod(road_map, wuv + off + road_jag(wuv, vec2(1.0 / uv_per_m)), 0.0).rg;"), "the tint's road")
	assert_true(cards.contains("ctl = textureLod(road_map, wuv, 0.0);"), "the cards', by day")
	assert_true(cards.contains("vec4 here = textureLod(road_map, here_uv + road_jag(here_uv, vec2(world_size)), 0.0);"), "per vertex")
	assert_true(cards.contains("v_sward.z -= road_fade * day_k * (1.0 - smoothstep(-0.2, 1.1, here.r * 8.0 - 3.0))"),
			"the day card clears the road, coming in with the day")


## Outside the named areas of content_src/world/splat.py (DAY_TRUE_ROAD, blended over DAY_BLEND_M) the day map holds what
## the game reads from ground_ctl.png after its import, so the approved layout of the turf stays.
func test_outside_the_named_areas_the_road_map_is_the_imported_ground_control() -> void:
	var splat: String = FileAccess.get_file_as_string("res://content_src/world/splat.py")
	var areas: Array[Rect2] = []
	for line: String in ['"gate_junction": (-7.0, 10.0, 100.0, 111.0),', '"square_way": (-5.0, 5.0, 12.0, 27.0),',
			'"forest_road": (-10.0, 10.0, 245.0, 345.0),', "DAY_BLEND_M = 2.5",
			'"gate_to_crossroads": (-6.0, 8.0, 138.0, 198.0, 1.125),',
			'"crossroads_to_forest_road": (-10.0, 5.0, 196.0, 245.0, 1.125),']:
		assert_true(splat.contains(line), "splat.py: %s" % line)
	areas.append(Rect2(-7.0, 100.0, 17.0, 11.0).grow(2.5))
	areas.append(Rect2(-5.0, 12.0, 10.0, 15.0).grow(2.5))
	areas.append(Rect2(-10.0, 245.0, 20.0, 100.0).grow(2.5))
	areas.append(Rect2(-6.0, 138.0, 14.0, 60.0).grow(2.5))     # MOOD-6: the closed track
	areas.append(Rect2(-10.0, 196.0, 15.0, 49.0).grow(2.5))    # VIS-38: the same, past the crossroads
	var ctl: Image = (load("res://assets/forged/world/ground_ctl.png") as Texture2D).get_image()
	var day: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	assert_eq(day.get_size(), ctl.get_size(), "one size")
	ctl.convert(Image.FORMAT_RGBA8)
	day.convert(Image.FORMAT_RGBA8)
	var a: PackedByteArray = ctl.get_data()
	var b: PackedByteArray = day.get_data()
	var width: int = ctl.get_width()
	var differing: int = 0
	var i: int = 0
	while i < a.size():
		if a.decode_u32(i) != b.decode_u32(i):
			var texel: int = i >> 2
			var at: Vector2 = Vector2(texel % width - 512, (texel - texel % width) / float(width) - 512.0)
			var inside: bool = false
			for area: Rect2 in areas:
				inside = inside or area.has_point(at)
			differing += 0 if inside else 1
		i += 4
	assert_eq(differing, 0, "texels outside the areas that differ from the imported ground control")


## In the named areas the road's centre keeps its value, also where roads meet (the import loses it: turf crossed the
## lane before the gate).
func test_the_road_centre_in_the_named_areas_is_road() -> void:
	var road: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	for p: Vector2i in [Vector2i(0, 18), Vector2i(0, 24), Vector2i(0, 101), Vector2i(-1, 104), Vector2i(0, 108), Vector2i(2, 320)]:
		var c: Color = road.get_pixel(p.x + 512, p.y + 512)
		var edge_m: float = c.r * 8.0 - 3.0
		# the tint starts at edge 0 and the bites reach 0.4 m: deeper than that it is zero
		assert_true(edge_m < -0.45 and c.g > 0.01, "road at %s: edge %.2f" % [str(p), edge_m])


## The ground looks for paving 2.4 m around a pixel only near the square: all paving must lie inside that box.
func test_all_paving_lies_inside_the_box_the_ground_looks_in() -> void:
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	assert_true(FileAccess.get_file_as_string(GROUND).contains("sward_paved_box = vec4(-22.0, -54.0, 21.0, 21.0);"), "box")
	var box: Rect2 = Rect2(-22.0 + 2.5, -54.0 + 2.5, 43.0 - 5.0, 75.0 - 5.0)
	var outside: int = 0
	var paved: int = 0
	for y: int in range(splat.get_height()):
		for x: int in range(splat.get_width()):
			if splat.get_pixel(x, y).a > 0.02:
				paved += 1
				outside += 0 if box.has_point(Vector2(x - 512, y - 512)) else 1
	assert_true(paved > 100, "paved texels")
	assert_eq(outside, 0, "paving outside the box")


func test_everything_new_is_by_day_only() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var world: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	assert_true(world.contains("sward_ground_value < 1.0 && day_k > 0.0"), "the tint")
	assert_true(cards.contains("col *= mix(1.0, turf_day_lift, day_k);"), "the lift")
	assert_true(cards.contains("day_k > 0.0 && margin < edge_band"), "the bitten rim")
	assert_true(cards.contains("float day_k = %s;" % DAY), "the day")
	# only one of the two meshes is there (GrassField.set_hour): no card may be dropped for the hour, or the turf blinks
	# out where the shader's day_k and the field's hours differ by a rounding (32-bit day_k is 0 before 20.0 h)
	for line: String in cards.split("\n"):
		if line.strip_edges().begins_with("alive "):
			assert_false(line.contains("COLOR.b") or line.contains("day_k") or line.contains("g_time_of_day"),
					"a card is gated by the hour: %s" % line.strip_edges())


func test_ground_and_turf_come_closer() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	assert_true(t.sward_ground_value < 1.0 and t.sward_ground_value_far < t.sward_ground_value and t.sward_ground_value_far > 0.2,
			"the ground under turf is darker, far off more so")
	assert_true(t.sward_turf_day_lift > 1.0 and t.sward_turf_day_lift < 1.4, "the turf is a little lighter, close to as before")


## Day and night turf are two meshes, one drawn at a time. The night one is the four-corner card as approved; the day one
## carries a middle vertex (one card in DAY_FLAT_EVERY stays flat) and holds the triangle budget of the cover, too
## (test_groundcover measures the night mesh).
func test_day_and_night_turf_are_two_meshes_inside_the_budget() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	for variant: int in range(maxi(t.mesh_variants, 1)):
		var night: ArrayMesh = GrassMeshBuilder.build_cover(t.lod_patch_m[3], t.lod_clumps_per_m2[3], variant + 39, t.cover_sward_share)
		var day: ArrayMesh = GrassMeshBuilder.build_cover(t.lod_patch_m[3], t.lod_clumps_per_m2[3], variant + 39, t.cover_sward_share, true)
		var area: float = t.lod_patch_m[3] * t.lod_patch_m[3]
		for mesh: ArrayMesh in [night, day]:
			var per_m2: float = float(mesh.get_faces().size() / 3) / area
			assert_true(per_m2 <= 88.0 * 1.25, "cover triangles per m2 (%f)" % per_m2)
		var night_cards: Vector2i = _sward_verts(night)
		var day_cards: Vector2i = _sward_verts(day)
		assert_eq(night_cards.y, 0, "no day card at night")
		assert_eq(day_cards.x, 0, "no night card by day")
		var cards: int = floori(night_cards.x / 4.0)
		var flat: int = ceili(float(cards) / float(GrassMeshBuilder.DAY_FLAT_EVERY))
		assert_true(cards > 0, "turf cards")
		assert_eq(day_cards.y, (cards - flat) * 5 + flat * 4, "the same cards by day, with a middle vertex but for some")
		assert_eq(_sward_places(day), _sward_places(night), "each card in its place, one to one")


## Where each turf card stands, in the mesh's order: its root and its random, read at the corner both layouts have once.
func _sward_places(mesh: ArrayMesh) -> Array[Vector4]:
	var out: Array[Vector4] = []
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var roots: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	for i: int in range(colors.size()):
		if colors[i].g > 0.5 and uvs[i].is_equal_approx(Vector2.ZERO):
			out.append(Vector4(roots[i * 4], roots[i * 4 + 2], roots[i * 4 + 3], colors[i].r))
	return out


## Turf card vertices of a cover mesh: x night (four-corner), y day.
func _sward_verts(mesh: ArrayMesh) -> Vector2i:
	var out: Vector2i = Vector2i.ZERO
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	for c: Color in colors:
		if c.g > 0.5:
			if c.b > 0.5:
				out.y += 1
			else:
				out.x += 1
	return out


## The cells swap their mesh at the hours the shader's day_k starts and ends.
func test_the_cells_carry_the_mesh_of_the_hour() -> void:
	var field: GrassField = GrassField.new()
	field.build()
	var key: Vector2i = Vector2i.ZERO
	var cell: MultiMeshInstance3D = field._make_cell(3, key)
	field.cells[3][key] = cell
	var night: Array = field.meshes[3]
	var day: Array = field.day_meshes[3]
	for hour: float in [12.0, 5.19, 5.21, 19.99, 20.01, 23.0, 7.0]:
		field.set_hour(hour)
		var want: Array = day if hour > 5.2 and hour < 20.0 else night
		var expect: ArrayMesh = want[0]
		assert_true(cell.multimesh.mesh == expect, "mesh at %.2f h" % hour)
	field._exit_tree()     # never in the tree: put the terrain material back
	field.free()


## The turf lies on the ground now: blood must be drawn over its flat cards, or a pool on grass is lost.
func test_blood_clears_the_turf_by_day() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var blood: String = (load("res://shaders/blood_decal.gdshader") as Shader).code
	assert_true(cards.contains("base_h = 0.012 + 0.03 * COLOR.r;"), "the highest flat card: 4.2 cm")
	assert_true(cards.contains("p.y += COLOR.b > 0.5 ? 0.0 : 0.04 * (1.0 - rad * rad * 0.5);"), "no dome on the day card")
	var head: String = "uniform float turf_clear_m = "
	assert_true(blood.substr(blood.find(head) + head.length(), 5).to_float() > 0.042, "blood is drawn above it")
	assert_true(blood.contains("INSTANCE_CUSTOM.w > 0.1 && INSTANCE_CUSTOM.w < 0.5 && day_k > 0.0"), "splashes on turf, by day")
	assert_true(BloodFx.TURF_DECAL > 0.1 and BloodFx.TURF_DECAL < 0.5, "the mark for turf")


## Where blood is lifted onto the turf cards: trodden yards by the road too (thin turf stands there), not paving or road.
func test_blood_knows_where_the_turf_stands() -> void:
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	var day: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	var mask: Image = Image.create(GrassField.MASK_SIZE, GrassField.MASK_SIZE, false, Image.FORMAT_RG8)
	assert_true(GrassField.turf_at(-0.2, 146.4, splat, day, mask), "trodden turf beside the lane")
	assert_false(GrassField.turf_at(0.0, 0.0, splat, day, mask), "the square's paving")
	assert_false(GrassField.turf_at(2.0, 320.0, splat, day, mask), "the forest road")


## The inputs of the density are written once too. Where the card (vertex) and the tint (fragment) differ on purpose,
## both sides are held here: the tint's middle takes the yard without the road, and looks for paving only near the square.
func test_the_inputs_are_written_once_and_the_differences_are_held() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var ground: String = FileAccess.get_file_as_string(GROUND)
	for code: String in [cards, ground]:
		for rule: String in ["smoothstep(-0.2, 0.7,", "smoothstep(0.5, 2.2,", "smoothstep(0.35, 0.8,", "smoothstep(0.62, 0.88,",
				"smoothstep(0.12, 0.4,", "* 0.045", "mix(0.72, 1.0,"]:
			assert_false(code.contains(rule), "written again: %s" % rule)
		for head: String in ["sward_meadow(", "sward_patches(", "sward_road_k(", "sward_verge(", "sward_yard_k(", "sward_house(",
				"sward_paved("]:
			assert_true(code.contains(head), "uses %s" % head)
	assert_true(cards.contains("float yard_k = sward_yard_k(sw.r * (1.0 - road_k));"), "cards: no yard on a road")
	assert_true(ground.contains("patches, sward_yard_k(sw.r), paved, ring_k,"), "tint: the rim's own yard")
	assert_true(ground.contains("sward_yard_k(sw.r * (1.0 - road_k)), paved,"), "tint: as the cards, further out")
	assert_true(cards.contains("float cobble = sward_paved(splat_map, wuv, sw.a, vec2(2.4) / world_size);"), "cards: 2.4 m")
	assert_true(ground.contains("paved = sward_paved(splat, wuv, paved, vec2(2.4 * uv_per_m));"), "tint: 2.4 m")


## A splash after build() reads no texture: the copies it needs are taken in build(), the road's as two bytes a texel.
func test_a_splash_after_build_reads_no_texture() -> void:
	var field: GrassField = GrassField.new()
	field.build()
	assert_true(field._splat_image != null and field._road_image != null, "copies taken in build()")
	assert_eq(field._road_image.get_format(), Image.FORMAT_RG8, "two bytes a texel")
	var code: String = FileAccess.get_file_as_string("res://src/render/grass_field.gd")
	var from: int = code.find("func on_turf(")
	var body: String = code.substr(from, code.find("## Whether the turf cards", from) - from)
	assert_false(body.contains("load(") or body.contains("get_image("), "on_turf reads no texture")
	field._exit_tree()     # never in the tree: put the terrain material back
	field.free()


## MOOD-6: the lane's cliff is read a little out of true, by one function for the mud, the tint and the cards, by day only.
func test_the_cliffs_jag_is_one_and_by_day() -> void:
	var jag: String = FileAccess.get_file_as_string("res://shaders/inc/road_jag.gdshaderinc")
	var rx: RegEx = RegEx.create_from_string("uniform vec4 road_cliff = vec4\\(([^)]*)\\)")
	var found: RegExMatch = rx.search(jag)
	assert_not_null(found, "the cliff's place")
	if found == null:
		return
	var parts: PackedStringArray = found.get_string(1).split(",")
	var x: float = parts[0].to_float()
	var road: Image = (load("res://assets/forged/world/ground_road.png") as Texture2D).get_image()
	if road.is_compressed():
		road.decompress()
	var half: int = int(TerrainConsts.WORLD_HALF)
	var rows: int = 0
	var steps: int = 0
	for z: int in range(int(parts[2].to_float()) + 1, int(parts[3].to_float())):
		rows += 1
		var west: float = road.get_pixel(floori(x - 0.5) + half, z + half).r * 8.0 - 3.0
		var east: float = road.get_pixel(floori(x + 0.5) + half, z + half).r * 8.0 - 3.0
		steps += 1 if absf(west - east) > 1.5 else 0
	assert_true(steps * 2 > rows, "the map jumps there: %d of %d rows" % [steps, rows])
	var map: String = FileAccess.get_file_as_string("res://shaders/inc/road_map.gdshaderinc")
	var by_day: int = map.find("if (day_k > 0.0) {")
	assert_true(by_day >= 0 and map.find("road_jag(uv") > by_day, "the mud's: by day only")
	for user: String in ["res://shaders/grass_cover.gdshader", "res://shaders/inc/sward_ground.gdshaderinc"]:
		var code: String = FileAccess.get_file_as_string(user)
		assert_true(code.contains("road_jag("), "the same function: " + user)
		assert_false(code.contains("road_edge_jag"), "no second jag: " + user)
