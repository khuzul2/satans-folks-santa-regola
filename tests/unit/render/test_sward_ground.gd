extends TestCase
## MOOD-6: the ground under the turf is tinted where the cards of grass_cover.gdshader stand. shaders/inc/sward.gdshaderinc
## holds the ground's copy of those rules: it must not drift from the cards.

const CARDS: String = "res://shaders/grass_cover.gdshader"
const GROUND_COPY: String = "res://shaders/inc/sward.gdshaderinc"


func test_the_ground_shapes_the_patches_as_the_cards_do() -> void:
	var cards: String = FileAccess.get_file_as_string(CARDS)
	var ground: String = FileAccess.get_file_as_string(GROUND_COPY)
	var body: String = _body(cards, "float sward_margin(vec2 p, float share) {")
	body = body.replace("gn(", "gn_of(noise, ").replace("noise_tex", "noise")
	assert_eq(_body(ground, "float sward_margin_of(sampler2D noise, vec2 p, float share) {"), body, "the same outline")
	assert_eq(_body(ground, "float sward_cover(float density, float fade) {"), _body(cards, "float sward_cover(float density, float fade) {"), "the same cover")
	for line: String in ["float sd = mix(0.82, 1.0, smoothstep(0.1, 0.5, meadow));", "sd *= 1.0 - smoothstep(0.25, 0.75, sw.b);",
			"sd = mix(sd, 0.32 * sd, yard_k);", "sd *= 1.0 - smoothstep(0.02, 0.3, cobble);", "sd = mix(sd, 0.5 * sd, ring_k);",
			"sd *= 1.0 - smoothstep(0.3, 0.6, msk.g);"]:
		assert_true(cards.contains(line) and ground.contains(line), "same density rule: " + line)


func test_the_ground_takes_the_field_values() -> void:
	var tuning: GrassTuning = load("res://content/light/grass_tuning.tres") as GrassTuning
	assert_true(tuning.sward_ground_tint > 0.0 and tuning.sward_ground_tint < 0.5, "a soft tint")
	var code: String = (load("res://shaders/master_world.gdshader") as Shader).code
	assert_true(code.contains("sward_margin_of(sward_noise") and code.contains("day_k > 0.0"), "tinted by day only")


func _body(code: String, head: String) -> String:
	var from: int = code.find(head)
	if from < 0:
		return ""
	return code.substr(from + head.length(), code.find("\n}", from) - from - head.length())
