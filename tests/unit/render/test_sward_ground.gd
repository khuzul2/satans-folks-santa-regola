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


## The road's rim breaks up in the turf's tone and the day card runs onto it; both read the unmangled road by day.
func test_the_road_edge_is_soft_and_its_middle_stays() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var ground: String = FileAccess.get_file_as_string(GROUND)
	assert_true(ground.contains("under *= smoothstep(-0.7, 0.0, edge_m);"), "nothing deeper in the road than the bites")
	assert_true(ground.contains("vec3 road = textureLod(road_map, wuv, 0.0).rgb;"), "the tint's road is the unmangled one")
	assert_true(cards.contains("ctl.rg = mix(ctl.rg, textureLod(road_map, wuv, 0.0).rg, day_k);"), "the cards' too, by day")
	assert_true(cards.contains("vec4 here = textureLod(road_map, (p.xz - world_origin) / world_size, 0.0);"), "per vertex")
	assert_true(cards.contains("v_sward.z -= road_fade * day_k * (1.0 - smoothstep(-0.7, 0.6, here.r * 8.0 - 3.0))"),
			"the day card clears the road, coming in with the day")


## The centre of a road keeps its value, also where roads meet: the day paths read a road map that the import leaves
## alone (ground_ctl.png loses R and G on the road, which drew a dark band across the lane before the gate).
func test_the_road_centre_at_a_junction_keeps_its_value() -> void:
	var road: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	for p: Vector2i in [Vector2i(0, 18), Vector2i(0, 24), Vector2i(-1, 88), Vector2i(-1, 92), Vector2i(-1, 96), Vector2i(-1, 100), Vector2i(-1, 104), Vector2i(0, 92)]:
		var c: Color = road.get_pixel(p.x + 512, p.y + 512)
		var edge_m: float = c.r * 8.0 - 3.0
		# deeper than the ramp's start plus half a bite (-1.1) the tint is zero
		assert_true(edge_m < -1.1 and c.g > 0.01, "road centre at %s: edge %.2f" % [str(p), edge_m])


## The ground reads the paving's 2.4 m margin from the road map's blue channel instead of looking around each pixel.
func test_the_road_map_holds_the_widened_paving() -> void:
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	var road: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	var short: int = 0
	var paved: int = 0
	for y: int in range(3, splat.get_height() - 3):
		for x: int in range(3, splat.get_width() - 3):
			if splat.get_pixel(x, y).a > 0.5:
				paved += 1
				for at: Vector2i in [Vector2i(x, y), Vector2i(x + 2, y), Vector2i(x - 2, y), Vector2i(x, y + 2), Vector2i(x, y - 2)]:
					short += int(road.get_pixelv(at).b < 0.29)
	assert_true(paved > 100, "paved texels")
	assert_eq(short, 0, "within 2 m of paving the margin is set")


func test_everything_new_is_by_day_only() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var world: String = (load("res://shaders/master_world.gdshader") as Shader).code
	assert_true(world.contains("sward_ground_value < 1.0 && day_k > 0.0"), "the tint")
	assert_true(cards.contains("col *= mix(1.0, turf_day_lift, day_k);"), "the lift")
	assert_true(cards.contains("day_k > 0.0 && margin < edge_band"), "the bitten rim")
	assert_true(cards.contains("float day_k = %s;" % DAY), "the day")
	assert_true(cards.contains("bool grid_here = day_k > 0.0 && length(card_at.xz - CAMERA_POSITION_WORLD.xz) < grid_reach_m;"),
			"the grid card near by day, the old card otherwise and at night")
	assert_true(cards.contains("if (COLOR.g > 0.5 && (COLOR.b > 0.5) != grid_here) {"), "one of the two is thrown out at once")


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
	assert_true(cards.contains("p.y += COLOR.b > 0.5 ? 0.0 : 0.04 * (1.0 - day_k) * (1.0 - rad * rad * 0.5);"), "no dome by day")
	var head: String = "uniform float turf_clear_m = "
	assert_true(blood.substr(blood.find(head) + head.length(), 5).to_float() > 0.042, "blood is drawn above it")
	assert_true(blood.contains("INSTANCE_CUSTOM.w > 0.1 && INSTANCE_CUSTOM.w < 0.5 && day_k > 0.0"), "splashes on turf, by day")
	assert_true(BloodFx.TURF_DECAL > 0.1 and BloodFx.TURF_DECAL < 0.5, "the mark for turf")


func _body(code: String, head: String) -> String:
	var from: int = code.find(head)
	assert_true(from >= 0, head)
	return code.substr(from + head.length(), code.find("\n}", from) - from - head.length())
