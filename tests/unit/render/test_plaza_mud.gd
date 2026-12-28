extends TestCase
## MOOD-6: the square and its lanes are mud. Paving shows round the well and the cross; elsewhere only a few whole stones
## press through, and the mud stops at the joints. The ground's own rule (mud_plaza in the include, said again here) on the
## real splat and stone maps, a point every 23 cm, ring by ring from the well.

const INCLUDE: String = "res://shaders/inc/puddle.gdshaderinc"
const STONES_PATH: String = "res://assets/forged/world/cobble_stones.png"
const AO_PATH: String = "res://assets/forged/textures/tex_cobble/ao.png"
const STEP_M: float = 0.23
const TILE_M: float = 2.2      # splat_tile.w: the cobble texture's metres per tile (checked below)

var _lattice: Image


func test_the_stones_show_round_the_well_and_hardly_elsewhere() -> void:
	var splat: Image = _image((load(GrassField.SPLAT_PATH) as Texture2D))
	var stone_map: Image = _image(load(STONES_PATH) as Texture2D)
	_lattice = _image(load("res://shaders/inc/noise_lattice.png") as Texture2D)
	var warp: float = _number("splat_warp")
	var patch: float = _number("cobble_patch")
	var patch_scale: float = _number("cobble_patch_scale")
	var single: float = _number("cobble_single")
	var show: float = _number("cobble_single_show")
	var luck: float = _number("cobble_single_rand")
	var group: float = _number("cobble_single_patch")
	var rx: RegEx = RegEx.create_from_string("uniform vec2 cobble_cross = vec2\\(([^,]+),([^)]+)\\)")
	var found: RegExMatch = rx.search(FileAccess.get_file_as_string(INCLUDE))
	var cross: Vector2 = Vector2(found.get_string(1).to_float(), found.get_string(2).to_float())
	var ends: PackedFloat64Array = PackedFloat64Array([4.5, 10.5, 13.0, 20.0, 40.0])
	var paving: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var stones: PackedFloat64Array = PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
	var far_stone: float = 0.0
	var far_pressing: float = 0.0
	var side: int = roundi(80.0 / STEP_M)
	for j: int in side:
		for i: int in side:
			var xz: Vector2 = Vector2(float(i), float(j)) * STEP_M - Vector2.ONE * 40.0 + Vector2.ONE * 0.013
			var away: float = xz.length()
			if away >= 40.0:
				continue
			var bent: Vector2 = Vector2(_fbm(xz * 0.15), _fbm(xz * 0.15 + Vector2.ONE * 31.0)) - Vector2.ONE * 0.5
			var texel: Vector2 = xz + bent * 2.0 * warp + Vector2.ONE * TerrainConsts.WORLD_HALF - Vector2.ONE * 0.5
			var cobble: float = _cobble(splat, texel)
			if cobble <= 0.0:
				continue
			var uv: Vector2 = xz / TILE_M
			var m: Color = stone_map.get_pixel(posmod(floori(uv.x * stone_map.get_width()), stone_map.get_width()),
					posmod(floori(uv.y * stone_map.get_height()), stone_map.get_height()))
			var centre: Vector2 = uv + (Vector2(m.r, m.g) - Vector2.ONE * 0.5) * 0.5
			var own: float = fposmod(m.b + centre.floor().dot(Vector2(0.3719, 0.6181)), 1.0) * 0.998 + 0.001 if m.b > 0.0 else 0.0
			var at: Vector2 = centre * TILE_M
			var near: float = maxf(1.0 - smoothstep(3.0, 4.5, at.length()), 1.0 - smoothstep(1.8, 3.0, at.distance_to(cross)))
			var score: float = lerpf(_fbm(at * group + Vector2.ONE * 29.0), own, luck)
			var pressing: bool = score >= single and own > 0.0
			var shows: float = show if pressing else 0.0
			if near > 0.0 and patch - 0.09 <= near * (0.45 + 0.7 * _fbm(at * patch_scale + Vector2.ONE * 13.0)):
				shows = 1.0
			var ring: int = 0
			while away >= ends[ring]:
				ring += 1
			paving[ring] += cobble
			stones[ring] += cobble * shows
			if away >= 13.0 and own > 0.0:
				far_stone += cobble
				far_pressing += cobble if pressing else 0.0
	var all_paving: float = 0.0
	var all_stones: float = 0.0
	var table: String = ""
	for ring: int in ends.size():
		assert_true(paving[ring] > 20.0, "paving lies within %.1f m" % ends[ring])
		all_paving += paving[ring]
		all_stones += stones[ring]
		table += "  to %.1f m: %.0f %%" % [ends[ring], 100.0 * stones[ring] / paving[ring]]
	print("stone share%s  all: %.0f %%, whole stones pressing through beyond 13 m: %.1f %%"
			% [table, 100.0 * all_stones / all_paving, 100.0 * far_pressing / far_stone])
	assert_true(stones[0] / paving[0] > 0.55, "the well stands on stones")
	assert_true(stones[1] / paving[1] > 0.02 and stones[1] / paving[1] < 0.14, "the mud begins at once outside: %.2f" % (stones[1] / paving[1]))
	for ring: int in range(2, ends.size()):
		var share: float = stones[ring] / paving[ring]
		assert_true(share > 0.01 and share < 0.1, "single stones only within %.1f m: %.2f" % [ends[ring], share])
	assert_true(far_pressing / far_stone > 0.06 and far_pressing / far_stone < 0.18, "about one stone in nine presses through")


## The rule as the shader says it: whole stones by their centre, the near ones clear, one value for the mud over them.
func test_the_shader_says_the_same_rule() -> void:
	var code: String = FileAccess.get_file_as_string(INCLUDE)
	for line: String in [
			"float near = max(1.0 - smoothstep(3.0, 4.5, length(at)), 1.0 - smoothstep(1.8, 3.0, distance(at, cobble_cross)));",
			"float score = mix(nz_fbm2(at * cobble_single_patch + 29.0), stone.x, cobble_single_rand);",
			"float shows = cobble_single_show * step(cobble_single, score) * step(0.0001, stone.x);",
			"shows = max(shows, step(cobble_patch - 0.09, near * (0.45 + 0.7 * nz_fbm2(at * cobble_patch_scale + 13.0))));",
			"return cobble * mud_cover * (1.0 - mix(shows, max(cobble_far_show, near * 0.6), far));",
			"vec2 centre = uv + (m.rg - 0.5) * 0.5;",
			"float own = m.b > 0.0 ? fract(m.b + dot(floor(centre), vec2(0.3719, 0.6181))) * 0.998 + 0.001 : 0.0;"]:
		assert_true(code.contains(line), line)


## The stone map repeats with the cobble texture: one scale in the shaders, no filtering that would mix two stones, and its
## stones lie where that texture's stones are.
func test_the_stone_map_lies_on_the_cobble_texture() -> void:
	var code: String = FileAccess.get_file_as_string(INCLUDE)
	var ground: String = FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc")
	assert_true(code.contains("uniform sampler2D cobble_stones : filter_nearest, repeat_enable;"), "read nearest")
	assert_true(code.contains("vec2 uv = xz / splat_tile.w;") and code.contains("textureLod(cobble_stones, uv, 0.0)"))
	assert_true(ground.contains("vec4 ts = 1.0 / splat_tile;") and ground.contains("flat_y(tex_cobble_ao, p_stone, dPx, dPy, ts.w)"),
			"the cobble texture is laid at 1 / splat_tile.w")
	# its relief moves the place it is read at close to the eye: the stone map has to be read at the same place
	assert_true(ground.contains("vec3 p_stone = v_world_pos;") and ground.contains("mud_plaza(sw.a, p_stone.xz, stone_far)")
			and ground.contains("mud_inn_stones(p_stone.xz, inn_far)"), "the stone map moves with the texture")
	assert_true(ground.contains("relief_slide(tex_cobble_height, vec4(1.0, 0.0, 0.0, 0.0), v_world_pos.xz, dPx.xz, dPy.xz, 1.0 / splat_tile.w,"),
			"and the height that moves it is laid at the same scale")
	var tile: RegExMatch = RegEx.create_from_string("uniform vec4 splat_tile = vec4\\([^)]*, *([0-9.]+)\\)").search(code)
	assert_eq(tile.get_string(1).to_float(), TILE_M)
	var import: String = FileAccess.get_file_as_string(STONES_PATH + ".import")
	assert_true(import.contains("mipmaps/generate=false") and import.contains("compress/mode=0"), "exact values, no mipmaps")
	var stone_map: Image = _image(load(STONES_PATH) as Texture2D)
	var ao: Image = _image(load(AO_PATH) as Texture2D)
	var stone_light: float = 0.0
	var stone_n: int = 0
	var joint_light: float = 0.0
	var joint_n: int = 0
	for y: int in range(0, stone_map.get_height(), 3):
		for x: int in range(0, stone_map.get_width(), 3):
			var light: float = ao.get_pixel(x * ao.get_width() / stone_map.get_width(), y * ao.get_height() / stone_map.get_height()).r
			if stone_map.get_pixel(x, y).b > 0.0:
				stone_light += light
				stone_n += 1
			else:
				joint_light += light
				joint_n += 1
	assert_true(float(stone_n) / float(stone_n + joint_n) > 0.5, "most of the texture is stone")
	assert_true(stone_light / stone_n - joint_light / joint_n > 0.08, "the map's joints are the texture's dark ones")


func _image(texture: Texture2D) -> Image:
	var image: Image = texture.get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _cobble(splat: Image, at: Vector2) -> float:
	var i: Vector2 = at.floor()
	var f: Vector2 = at - i
	var x: int = int(i.x)
	var y: int = int(i.y)
	var w: Color = splat.get_pixel(x, y).lerp(splat.get_pixel(x + 1, y), f.x).lerp(splat.get_pixel(x, y + 1).lerp(splat.get_pixel(x + 1, y + 1), f.x), f.y)
	return w.a / maxf(w.r + w.g + w.b + w.a, 0.0001)


func _noise(p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	var x0: int = posmod(int(i.x), 256)
	var x1: int = posmod(int(i.x) + 1, 256)
	var y0: int = posmod(int(i.y), 256)
	var y1: int = posmod(int(i.y) + 1, 256)
	return lerpf(lerpf(_lattice.get_pixel(x0, y0).r, _lattice.get_pixel(x1, y0).r, f.x),
			lerpf(_lattice.get_pixel(x0, y1).r, _lattice.get_pixel(x1, y1).r, f.x), f.y)


func _fbm(p: Vector2) -> float:
	return _noise(p) * 0.62 + _noise(p * 2.13 + Vector2(7.7, 3.1)) * 0.38


## A float uniform's default, from the include or the ground shader.
func _number(named: String) -> float:
	var rx: RegEx = RegEx.create_from_string("uniform float %s\\b[^=;]*= *(-?[0-9.]+)" % named)
	var found: RegExMatch = rx.search(FileAccess.get_file_as_string(INCLUDE))
	if found == null:
		found = rx.search(FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc"))
	assert_true(found != null, named)
	return found.get_string(1).to_float() if found != null else 0.0
