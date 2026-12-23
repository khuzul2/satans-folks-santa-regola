extends TestCase
## VIS-36: the dark turf patches end on a ragged line that thins out, not on the circle of a card. The outline is the
## shader's, mirrored by GrassField.sward_margin.


func _t() -> GrassTuning:
	return load(GrassField.TUNING_PATH) as GrassTuning


func _noise() -> Image:
	return GrassField._make_noise_texture().get_image()


## Distance from `centre` to the first point outside the patch, along `angle`, for a share falling from 1 at the centre to 0
## at `reach` metres (what an isolated spot of thin ground looks like).
func _radius(centre: Vector2, angle: float, reach: float, noise: Image) -> float:
	var dir: Vector2 = Vector2.from_angle(angle)
	var r: float = 0.0
	while r < reach:
		var share: float = clampf(1.0 - r / reach, 0.0, 1.0)
		if GrassField.sward_margin(centre + dir * r, share, noise, _t()) <= 0.0:
			return r
		r += 0.05
	return reach


func test_the_outline_is_not_a_circle() -> void:
	var noise: Image = _noise()
	for centre: Vector2 in [Vector2(3.0, 330.0), Vector2(-4.5, 150.0), Vector2(1.0, 62.0), Vector2(20.0, -35.0)]:
		var radii: Array[float] = []
		var sum: float = 0.0
		for i: int in range(48):
			var r: float = _radius(centre, TAU * float(i) / 48.0, 2.0, noise)
			radii.append(r)
			sum += r
		var mean: float = sum / 48.0
		var spread: float = 0.0
		for r: float in radii:
			spread += (r - mean) * (r - mean)
		assert_true(sqrt(spread / 48.0) > 0.2 * mean, "radius varies at %s: %.2f of %.2f" % [centre, sqrt(spread / 48.0), mean])


func test_cover_falls_towards_the_edge() -> void:
	var noise: Image = _noise()
	var t: GrassTuning = _t()
	var prev: float = 1.1
	for density: float in [1.0, 0.4, 0.2, 0.08, 0.0]:
		var inside: int = 0
		for i: int in range(3600):
			var p: Vector2 = Vector2(float(i % 60), float(floori(float(i) / 60.0))) * 0.37
			if GrassField.sward_margin(p, GrassField.sward_cover(density, 1.0, t), noise, t) > 0.0:
				inside += 1
		var share: float = float(inside) / 3600.0
		assert_true(share < prev, "less grass on thinner ground: %.2f at %.2f" % [share, density])
		prev = share
	assert_eq(prev, 0.0, "none on bare ground")
	assert_eq(GrassField.sward_cover(1.0, 0.0, t), 0.0, "gone past the fade")
	assert_true(GrassField.sward_cover(1.0, 1.0, t) >= 0.97, "full meadow stays closed")


func test_the_same_place_gives_the_same_outline() -> void:
	var t: GrassTuning = _t()
	var a: Image = _noise()
	var b: Image = _noise()
	for i: int in range(200):
		var p: Vector2 = Vector2(float(i) * 1.7 - 90.0, float(i) * 0.9)
		assert_eq(GrassField.sward_margin(p, 0.5, a, t), GrassField.sward_margin(p, 0.5, b, t))


## Inside, a patch is closed; only its edge zone loses tufts, each with every one of its blades.
func test_only_the_edge_zone_loses_tufts() -> void:
	var noise: Image = _noise()
	var t: GrassTuning = _t()
	for i: int in range(400):
		var p: Vector2 = Vector2(float(i) * 0.31, float(i) * 0.77)
		assert_eq(GrassField.sward_edge_density(p, t.sward_edge_band, noise, t), 1.0, "closed middle")
		assert_eq(GrassField.sward_edge_density(p, -t.sward_edge_band, noise, t), 0.0, "bare outside")
	var ranks: Image = GrassField._make_tuft_image()
	assert_eq(ranks.get_data(), GrassField._make_tuft_image().get_data(), "the same tufts every time")
	var prev: float = 1.01
	for density: float in [0.99, 0.75, 0.5, 0.25, 0.02]:
		var kept: int = 0
		for y: int in range(0, ranks.get_height(), 3):
			for x: int in range(0, ranks.get_width(), 3):
				if ranks.get_pixel(x, y).r <= density:
					kept += 1
		var share: float = float(kept) / float(ceili(ranks.get_height() / 3.0) * ceili(ranks.get_width() / 3.0))
		assert_true(share < prev, "fewer blades further out: %.2f at %.2f" % [share, density])
		prev = share
	assert_true(prev < 0.05, "only single tufts at the very edge")


## The shader cuts with the same rule the mirror tests.
func test_the_shader_cuts_by_the_world_outline() -> void:
	var code: String = FileAccess.get_file_as_string(GrassField.COVER_SHADER_PATH)
	assert_true(code.contains("return mix(0.1, 0.9, share) - shape;"), "the mirrored rule")
	assert_true(code.contains("density < 1.0 && rank > density"), "the sward is cut tuft by tuft")


## Hiding is light, distance and posture (DetectionRules); no rule reads the grass, so the new outline cannot change it.
func test_no_rule_of_hiding_reads_the_grass() -> void:
	for dir: String in ["res://src/rules", "res://src/ai"]:
		for file: String in DirAccess.get_files_at(dir):
			if file.ends_with(".gd"):
				assert_false(FileAccess.get_file_as_string(dir + "/" + file).contains("GrassField"), file)
