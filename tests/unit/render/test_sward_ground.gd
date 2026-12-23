extends TestCase
## VIS-36 (soft step): the ground takes the turf's tone from the turf's own rules, by day only; the turf follows the
## ground by day; the night renders as approved.

const CARDS: String = "res://shaders/grass_cover.gdshader"
const GROUND: String = "res://shaders/inc/sward_ground.gdshaderinc"
const DAY: String = "smoothstep(5.2, 7.5, g_time_of_day) * (1.0 - smoothstep(18.0, 20.0, g_time_of_day))"


func test_the_ground_grows_turf_where_the_cards_do() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS).replace("\r", "")
	var ground: String = FileAccess.get_file_as_string(GROUND).replace("\r", "")
	assert_eq(_body(ground, "float sward_cover(float density, float fade) {"),
			_body(cards, "float sward_cover(float density, float fade) {"), "the same cover")
	for line: String in ["float sd = mix(0.82, 1.0, smoothstep(0.1, 0.5, meadow));", "sd *= 1.0 - smoothstep(0.25, 0.75, sw.b);",
			"sd = mix(sd, 0.32 * sd, yard_k);", "sd *= 1.0 - smoothstep(0.02, 0.3, cobble);", "sd = mix(sd, 0.5 * sd, ring_k);",
			"sd *= 1.0 - smoothstep(0.3, 0.6, msk.g);"]:
		assert_true(cards.contains(line) and ground.contains(line), "same density rule: " + line)


## The road's outer metre takes the turf's tone and the day card runs onto it; the middle stays as it was.
func test_the_road_edge_is_soft_and_its_middle_stays() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var ground: String = FileAccess.get_file_as_string(GROUND)
	assert_true(ground.contains("beside * smoothstep(0.1, 0.9, edge_m)"), "nothing inside the road's edge")
	assert_true(cards.contains("v_sward.z -= road_fade * (1.0 - smoothstep(-0.2, 1.1, here.r * 8.0 - 3.0)) * step(0.01, here.g);"),
			"the day card clears the road by where each vertex is")


## The centre of a road keeps its value, also where roads meet: the day paths read a road map that the import leaves
## alone (ground_ctl.png loses R and G on the road, which drew a dark band across the lane before the gate).
func test_the_road_centre_at_a_junction_keeps_its_value() -> void:
	var road: Image = (load(GrassField.ROAD_PATH) as Texture2D).get_image()
	for p: Vector2i in [Vector2i(-1, 88), Vector2i(-1, 92), Vector2i(-1, 96), Vector2i(-1, 100), Vector2i(-1, 104), Vector2i(0, 92)]:
		var c: Color = road.get_pixel(p.x + 512, p.y + 512)
		var edge_m: float = c.r * 8.0 - 3.0
		# at -0.9 and deeper the guard takes the whole tint off
		assert_true(edge_m < -0.85 and c.g > 0.01, "road centre at %s: edge %.2f" % [str(p), edge_m])
	var ground: String = FileAccess.get_file_as_string(GROUND)
	assert_true(ground.contains("under *= mix(1.0, smoothstep(-0.9, -0.2, core.r * 8.0 - 3.0), core_k * step(0.01, core.g));"),
			"no tint on a road's core beyond the turf")


func test_everything_new_is_by_day_only() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var world: String = (load("res://shaders/master_world.gdshader") as Shader).code
	assert_true(world.contains("sward_ground_value < 1.0 && day_k > 0.0"), "the tint")
	assert_true(cards.contains("col *= mix(1.0, turf_day_lift, day_k);"), "the lift")
	assert_true(cards.contains("day_k > 0.0 && margin < edge_band"), "the bitten rim")
	assert_true(cards.contains("alive = alive && (COLOR.b > 0.5) == (%s > 0.0);" % DAY), "grid card by day, old card at night")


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
	assert_true(blood.contains("INSTANCE_CUSTOM.w < 0.5 && day_k > 0.0"), "ground splashes, by day; nights as before")


func _body(code: String, head: String) -> String:
	var from: int = code.find(head)
	assert_true(from >= 0, head)
	return code.substr(from + head.length(), code.find("\n}", from) - from - head.length())
