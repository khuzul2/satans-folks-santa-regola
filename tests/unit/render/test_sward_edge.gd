extends TestCase
## VIS-36: the dark turf patches end on a ragged line of tufts, not on the circle of a card, and the turf covers about as
## much ground as before. The rules are the shader's, mirrored by GrassField.sward_*.

const OLD_SIZE_M: Vector2 = Vector2(0.85, 1.45)   # card size and disc of the shader before VIS-36
const OLD_DISC: float = 0.49


func _t() -> GrassTuning:
	return load(GrassField.TUNING_PATH) as GrassTuning


func _noise() -> Image:
	return GrassField._make_noise_texture().get_image()


func _tufts() -> Image:
	var img: Image = (load(GrassField.COVER_TUFTS_PATH) as Texture2D).get_image()
	img.decompress()
	return img


func _code() -> String:
	return FileAccess.get_file_as_string("res://shaders/inc/sward_density.gdshaderinc") + FileAccess.get_file_as_string(GrassField.COVER_SHADER_PATH)


## The numbers a line of the shader holds, by a pattern with one group for each.
func _nums(code: String, pattern: String) -> Array[float]:
	var out: Array[float] = []
	var m: RegExMatch = RegEx.create_from_string(pattern).search(code)
	assert_not_null(m, "shader line: " + pattern)
	for i: int in range(1, m.get_group_count() + 1 if m != null else 1):
		out.append(m.get_string(i).to_float())
	return out


## The mirror computes what the shader's own numbers say (noise held at 0.5, so the formulas stand alone).
func test_the_mirror_holds_the_numbers_of_the_shader() -> void:
	var code: String = _code()
	var t: GrassTuning = _t()
	var uniforms: Dictionary = {"sward_gain": t.sward_gain, "sward_bias": t.sward_bias, "edge_big_m": t.sward_edge_big_m,
			"edge_small_m": t.sward_edge_small_m, "edge_small_share": t.sward_edge_small_share, "edge_warp_m": t.sward_edge_warp_m,
			"edge_band": t.sward_edge_band, "edge_lift": t.sward_edge_lift, "stray_share": t.sward_stray_share,
			"turf_day_lift": t.sward_turf_day_lift, "rim_bite": t.sward_rim_bite, "road_fade": t.sward_road_fade}
	for key: String in uniforms:
		var want: float = uniforms[key]
		assert_almost(_nums(code, "uniform float %s = ([0-9.]+);" % key)[0], want, 0.0001, key)
	var flat: Image = Image.create(8, 8, false, Image.FORMAT_RG8)
	flat.fill(Color(0.5, 0.5, 0.0))
	var half: float = flat.get_pixel(0, 0).r
	var mix: Array[float] = _nums(code, "float m = mix\\(([0-9.]+), ([0-9.]+), share\\) \\+ sward_bias - shape;")
	var low: float = _nums(code, "m = mix\\(-1\\.0, m, smoothstep\\(0\\.0, ([0-9.]+), share\\)\\);")[0]
	var high: float = _nums(code, "return mix\\(m, 1\\.0, smoothstep\\(([0-9.]+), 1\\.0, share\\)\\);")[0]
	var offset: float = _nums(code, "margin / edge_band \\+ ([0-9.]+) \\+ \\(small - 0\\.5\\) \\* 2\\.0 \\* edge_small_share")[0]
	var thin: float = _nums(code, "return d \\* smoothstep\\(0\\.0, ([0-9.]+), d\\);")[0]
	var rim: Array[float] = _nums(code, "return ([0-9.]+) \\* \\(1\\.0 - smoothstep\\(([0-9.]+), ([0-9.]+), rr\\)\\);")
	assert_true(code.contains("return (1.0 - exp(-sward_gain * density)) * fade;"), "cover line")
	assert_true(code.contains("bitten += max(gn(v_sward.xy * 2.3 + 9.0) - 0.45, 0.0) * rim_bite * day_k;"),
			"the bite the mirror below repeats, by day only")
	assert_almost(_nums(code, "inside_k < 0\\.5 && margin > (-[0-9.]+);")[0], GrassField.SWARD_ROOT_MARGIN, 0.0001, "root cull")
	assert_true(code.contains("edge_lift * day_k * ("), "the outer blades are lighter by day only")
	var day: Array[float] = _nums(code, "day_k = smoothstep\\(([0-9.]+), ([0-9.]+), g_time_of_day\\) \\* \\(1\\.0 - smoothstep\\(([0-9.]+), ([0-9.]+), g_time_of_day\\)\\);")
	assert_true(day[0] >= 5.0 and day[3] <= 20.0, "no lift at night")
	assert_true(code.contains("if (margin >= 0.25 * edge_band) {"), "the middle is closed a quarter band inside the shape line")
	assert_true(code.contains("min(sward_edge_density(v_sward.xy, margin), max(sward_card_rim(bitten), smoothstep(0.0, edge_band, margin)))"), "rim applied")
	assert_true(code.contains("texture(tuft_tex, v_sward.xy / tuft_tile_m).r > density"), "cut tuft by tuft")
	assert_true(_nums(code, "rr > ([0-9.]+)\\)")[0] <= rim[2], "nothing is kept past the rim")
	for i: int in range(0, 101, 5):
		var share: float = float(i) / 100.0
		var m: float = lerpf(mix[0], mix[1], share) + t.sward_bias - (half + (half - 0.5) * 0.15)
		m = lerpf(-1.0, m, smoothstep(0.0, low, share))
		m = lerpf(m, 1.0, smoothstep(high, 1.0, share))
		assert_almost(GrassField.sward_margin(Vector2(3.0, 7.0), share, flat, t), m, 0.001, "margin at %.2f" % share)
		var margin: float = lerpf(-0.6, 0.6, share)
		var fray: float = 1.0 - smoothstep(0.0, 0.25 * t.sward_edge_band, margin)
		var d: float = clampf(margin / t.sward_edge_band + offset + (half - 0.5) * 2.0 * t.sward_edge_small_share * fray, 0.0, 1.0)
		var want_d: float = 1.0 if margin >= 0.25 * t.sward_edge_band else d * smoothstep(0.0, thin, d)
		assert_almost(GrassField.sward_edge_density(Vector2(3.0, 7.0), margin, flat, t), want_d, 0.001, "density at %.2f" % margin)
		var rr: float = share * 0.5
		assert_almost(GrassField.sward_card_rim(rr), rim[0] * (1.0 - smoothstep(rim[1], rim[2], rr)), 0.001, "rim at %.2f" % rr)
		assert_almost(GrassField.sward_cover(share, 0.7, t), (1.0 - exp(-t.sward_gain * share)) * 0.7, 0.001)


## No ring moves with the player: cover and edge density run without steps.
func test_no_hard_steps() -> void:
	var noise: Image = _noise()
	var t: GrassTuning = _t()
	for p: Vector2 in [Vector2(3.0, 330.0), Vector2(-4.5, 150.0), Vector2(1.0, 62.0)]:
		var prev: float = GrassField.sward_margin(p, 0.0, noise, t)
		assert_true(prev < -t.sward_edge_band, "bare ground is bare")
		for i: int in range(1, 1001):
			var m: float = GrassField.sward_margin(p, float(i) / 1000.0, noise, t)
			assert_true(absf(m - prev) < 0.03, "step %.2f at share %.3f" % [m - prev, float(i) / 1000.0])
			prev = m
		var last: float = GrassField.sward_edge_density(p, -0.8, noise, t)
		for i: int in range(1, 1601):
			var d: float = GrassField.sward_edge_density(p, -0.8 + float(i) * 0.001, noise, t)
			assert_true(absf(d - last) < 0.02, "step in density at margin %.3f" % (-0.8 + float(i) * 0.001))
			last = d
		assert_eq(last, 1.0, "closed middle")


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
		assert_true(sqrt(spread / 48.0) > 0.12 * mean, "radius varies at %s: %.2f of %.2f" % [centre, sqrt(spread / 48.0), mean])


func _h11(n: float) -> float:
	return fposmod(sin(n * 12.9898 + 78.233) * 43758.5453, 1.0)


## Share of the ground under turf before and after, on ground of one sward density: the baked cover patches, the card
## textures and the shaders' rules, point by point.
func _covered(density: float, noise: Image, tufts: Image, sward: Image, night: bool = false) -> Vector2:
	var t: GrassTuning = _t()
	var mesh: ArrayMesh = GrassMeshBuilder.build_cover(t.lod_patch_m[3], t.lod_clumps_per_m2[3], 0, t.cover_sward_share, not night)
	var arrays: Array = mesh.surface_get_arrays(0)
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var roots: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
	var buckets: Dictionary = {}
	var i: int = 0
	while i < colors.size():
		if colors[i].g < 0.5:
			i += 1
			continue
		# a card with a middle vertex starts with it; the others are four corners
		var card_verts: int = 5 if uvs[i].is_equal_approx(Vector2(0.5, 0.5)) else 4
		for px: int in range(4):
			for pz: int in range(4):
				var root: Vector2 = Vector2(roots[i * 4] + 4.0 * float(px), roots[i * 4 + 2] + 4.0 * float(pz))
				var seed: float = fposmod(roots[i * 4 + 3] + _h11(float(px * 7 + pz)), 1.0)
				var yaw: float = _h11(seed * 71.3 + 5.0) * 6.2832
				var k: float = _h11(seed * 13.7 + 2.0)
				var size: float = lerpf(0.7, 1.55, k)
				var margins: Array[float] = []
				for v: int in range(card_verts):
					var at: Vector2 = root + (uvs[i + v] * 2.0 - Vector2.ONE).rotated(yaw) * size * 0.5
					margins.append(GrassField.sward_margin(at, GrassField.sward_cover(density, 1.0, t), noise, t))
				var rooted: float = GrassField.sward_margin(root, GrassField.sward_cover(density, 1.0, t), noise, t)
				var card: Array = [root, yaw, size, lerpf(OLD_SIZE_M.x, OLD_SIZE_M.y, k), _h11(seed * 7.3 + 1.7), rooted, margins]
				for dx: int in range(-1, 2):
					for dz: int in range(-1, 2):
						var key: Vector2i = Vector2i(floori(root.x) + dx, floori(root.y) + dz)
						if not buckets.has(key):
							buckets[key] = []
						var list: Array = buckets[key]
						list.append(card)
		i += card_verts
	var old_hits: int = 0
	var new_hits: int = 0
	var total: int = 0
	for sx: int in range(40):
		for sz: int in range(40):
			var p: Vector2 = Vector2(4.0 + 0.2 * float(sx) + 0.03, 4.0 + 0.2 * float(sz) + 0.07)
			var rank: float = tufts.get_pixel(posmod(floori(p.x / GrassField.TUFT_TILE_M * 512.0), 512),
					posmod(floori(p.y / GrassField.TUFT_TILE_M * 512.0), 512)).r
			var old_in: bool = false
			var new_in: bool = false
			var near: Array = buckets.get(Vector2i(floori(p.x), floori(p.y)), [])
			for entry: Variant in near:
				var card: Array = entry
				var root: Vector2 = card[0]
				var yaw: float = card[1]
				var chance: float = card[4]
				var local: Vector2 = (p - root).rotated(-yaw)
				if not old_in and chance < density:
					var old_size: float = card[3]
					var uv: Vector2 = local / old_size + Vector2(0.5, 0.5)
					old_in = _card_texel(sward, uv, OLD_DISC)
				var rooted: float = card[5]
				if not new_in and chance < smoothstep(0.0, 0.2, density) and rooted > GrassField.SWARD_ROOT_MARGIN:
					var size: float = card[2]
					var uv2: Vector2 = local / size + Vector2(0.5, 0.5)
					if _card_texel(sward, uv2, 0.48):
						var ms: Array[float] = card[6]
						var margin: float = _card_margin(ms, uv2)
						var rr: float = (uv2 - Vector2(0.5, 0.5)).length()
						if margin < t.sward_edge_band and rr > 0.05:
							rr += maxf(GrassField._noise_at(noise, (p * 2.3 + Vector2(9.0, 9.0)) * 0.125).r - 0.45, 0.0) * (0.0 if night else t.sward_rim_bite)
						var d: float = minf(GrassField.sward_edge_density(p, margin, noise, t),
								maxf(GrassField.sward_card_rim(rr), smoothstep(0.0, t.sward_edge_band, margin)))
						new_in = d >= 1.0 or (d > 0.0 and rank <= d)
			old_hits += int(old_in)
			new_hits += int(new_in)
			total += 1
	return Vector2(float(old_hits), float(new_hits)) / float(total)


## The margin at a card's uv, from the card's own vertices and triangles (five: middle, then the corners; or four).
func _card_margin(ms: Array[float], uv: Vector2) -> float:
	var q: Vector2 = uv * 2.0 - Vector2.ONE
	if ms.size() == 4:
		var u: Vector2 = uv
		if q.x >= q.y:
			return ms[0] + (ms[1] - ms[0]) * u.x + (ms[2] - ms[1]) * u.y
		return ms[0] + (ms[2] - ms[3]) * u.x + (ms[3] - ms[0]) * u.y
	var r: float = maxf(absf(q.x), absf(q.y))
	if r <= 0.0:
		return ms[0]
	var edge: int = 0
	var s: float = 0.0
	if absf(q.y) >= absf(q.x):
		edge = 0 if q.y < 0.0 else 2
		s = (q.x / r + 1.0) * 0.5 if edge == 0 else (1.0 - q.x / r) * 0.5
	else:
		edge = 1 if q.x > 0.0 else 3
		s = (q.y / r + 1.0) * 0.5 if edge == 1 else (1.0 - q.y / r) * 0.5
	return lerpf(ms[0], lerpf(ms[1 + edge], ms[1 + (edge + 1) % 4], s), r)


func _card_texel(sward: Image, uv: Vector2, disc: float) -> bool:
	if uv.x < 0.0 or uv.x >= 1.0 or uv.y < 0.0 or uv.y >= 1.0 or (uv - Vector2(0.5, 0.5)).length() > disc:
		return false
	return sward.get_pixel(floori(uv.x * float(sward.get_width())), floori(uv.y * float(sward.get_height()))).a > 0.5


## The owner finds bare ground empty: at every density the turf covers at least nine tenths of what the old cards did.
func test_the_turf_covers_what_it_did() -> void:
	var noise: Image = _noise()
	var tufts: Image = _tufts()
	var sward: Image = (load(GrassField.COVER_SWARD_PATH) as Texture2D).get_image()
	sward.decompress()
	for density: float in [1.0, 0.75, 0.55, 0.4, 0.25, 0.15, 0.08]:
		var share: Vector2 = _covered(density, noise, tufts, sward)
		print("[COVER] density %.2f old %.3f new %.3f" % [density, share.x, share.y])
		assert_true(share.y >= 0.9 * share.x, "cover at density %.2f: %.3f of %.3f" % [density, share.y, share.x])
		# the night card has no bitten rim
		var night: Vector2 = _covered(density, noise, tufts, sward, true)
		assert_true(night.y >= 0.9 * night.x and night.y >= share.y, "night cover at density %.2f: %.3f" % [density, night.y])


func test_the_tufts_thin_towards_the_edge() -> void:
	var ranks: Image = _tufts()
	var prev: float = 1.01
	for density: float in [0.99, 0.75, 0.5, 0.25, 0.02]:
		var kept: int = 0
		var total: int = 0
		for y: int in range(0, ranks.get_height(), 3):
			for x: int in range(0, ranks.get_width(), 3):
				total += 1
				if ranks.get_pixel(x, y).r <= density:
					kept += 1
		var share: float = float(kept) / float(total)
		assert_true(share < prev, "fewer blades further out: %.2f at %.2f" % [share, density])
		prev = share
	assert_true(prev < 0.05, "only single tufts at the very edge")


func test_the_same_place_gives_the_same_outline() -> void:
	var t: GrassTuning = _t()
	var a: Image = _noise()
	var b: Image = _noise()
	for i: int in range(200):
		var p: Vector2 = Vector2(float(i) * 1.7 - 90.0, float(i) * 0.9)
		assert_eq(GrassField.sward_margin(p, 0.5, a, t), GrassField.sward_margin(p, 0.5, b, t))


## Hiding is light, distance and posture (DetectionRules); no rule reads the grass, so the new outline cannot change it.
func test_no_rule_of_hiding_reads_the_grass() -> void:
	for dir: String in ["res://src/rules", "res://src/ai"]:
		_assert_no_grass(dir)


func _assert_no_grass(dir: String) -> void:
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".gd"):
			assert_false(FileAccess.get_file_as_string(dir + "/" + file).contains("GrassField"), dir + "/" + file)
	for sub: String in DirAccess.get_directories_at(dir):
		_assert_no_grass(dir + "/" + sub)
