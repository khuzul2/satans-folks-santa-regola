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
	assert_true(ground.contains("vec2 road = textureLod(road_map, wuv + off, 0.0).rg;"), "the tint's road")
	assert_true(cards.contains("ctl = textureLod(road_map, wuv, 0.0);"), "the cards', by day")
	assert_true(cards.contains("vec4 here = textureLod(road_map, (p.xz - world_origin) / world_size, 0.0);"), "per vertex")
	assert_true(cards.contains("v_sward.z -= road_fade * day_k * (1.0 - smoothstep(-0.2, 1.1, here.r * 8.0 - 3.0))"),
			"the day card clears the road, coming in with the day")


## Outside the named areas of content_src/world/splat.py (DAY_TRUE_ROAD, blended over DAY_BLEND_M) the day map holds what
## the game reads from ground_ctl.png after its import, so the approved layout of the turf stays.
func test_outside_the_named_areas_the_road_map_is_the_imported_ground_control() -> void:
	var splat: String = FileAccess.get_file_as_string("res://content_src/world/splat.py")
	var areas: Array[Rect2] = []
	for line: String in ['"gate_junction": (-7.0, 10.0, 100.0, 111.0),', '"square_way": (-5.0, 5.0, 12.0, 27.0),',
			'"forest_road": (-10.0, 10.0, 245.0, 345.0),', "DAY_BLEND_M = 2.5"]:
		assert_true(splat.contains(line), "splat.py: %s" % line)
	areas.append(Rect2(-7.0, 100.0, 17.0, 11.0).grow(2.5))
	areas.append(Rect2(-5.0, 12.0, 10.0, 15.0).grow(2.5))
	areas.append(Rect2(-10.0, 245.0, 20.0, 100.0).grow(2.5))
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
	var world: String = (load("res://shaders/master_world.gdshader") as Shader).code
	assert_true(world.contains("sward_ground_value < 1.0 && day_k > 0.0"), "the tint")
	assert_true(cards.contains("col *= mix(1.0, turf_day_lift, day_k);"), "the lift")
	assert_true(cards.contains("day_k > 0.0 && margin < edge_band"), "the bitten rim")
	assert_true(cards.contains("float day_k = %s;" % DAY), "the day")
	assert_true(cards.contains("alive = alive && (COLOR.b > 0.5) == (day_k > 0.0);"), "grid card by day, old card at night")


func test_ground_and_turf_come_closer() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	assert_true(t.sward_ground_value < 1.0 and t.sward_ground_value_far < t.sward_ground_value and t.sward_ground_value_far > 0.2,
			"the ground under turf is darker, far off more so")
	assert_true(t.sward_turf_day_lift > 1.0 and t.sward_turf_day_lift < 1.4, "the turf is a little lighter, close to as before")


## Every sward card is there twice, the second time as a grid whose vertices follow the ground between the corners.
func test_each_sward_card_has_its_grid_twin() -> void:
	var t: GrassTuning = load(GrassField.TUNING_PATH) as GrassTuning
	var mesh: ArrayMesh = GrassMeshBuilder.build_cover(t.lod_patch_m[3], t.lod_clumps_per_m2[3], 0, t.cover_sward_share)
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var flat: int = 0
	var grid: int = 0
	for c: Color in colors:
		if c.g > 0.5:
			if c.b > 0.5:
				grid += 1
			else:
				flat += 1
	assert_true(flat > 0, "sward cards")
	assert_eq(grid * 4, flat * 9, "one grid of nine for each card of four")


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


func _body(code: String, head: String) -> String:
	var from: int = code.find(head)
	assert_true(from >= 0, head)
	return code.substr(from + head.length(), code.find("\n}", from) - from - head.length())
