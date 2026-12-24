extends TestCase
## MOOD-6: the inn yard is told twice, to the ground shader and to the turf. The two agree, and the turf leaves the
## churned rim of the path bare while grass still grows between some of its stones.

const INCLUDE: String = "res://shaders/inc/puddle.gdshaderinc"


func test_the_turf_and_the_ground_share_one_yard() -> void:
	var yard: PackedFloat64Array = _uniform("inn_yard")
	assert_almost(GrassField.INN_YARD.x, yard[0], 0.001)
	assert_almost(GrassField.INN_YARD.y, yard[1], 0.001)
	assert_true(GrassField.INN_YARD.z > yard[2] and GrassField.INN_YARD.z <= yard[3], "between the yard's core and outer radius")
	assert_almost(GrassField.INN_CORE, yard[2], 0.001, "turf is kept in the core only")
	var mud: PackedFloat64Array = _uniform("inn_mud_bare")
	assert_true(GrassField.INN_BARE >= mud[0] and GrassField.INN_BARE <= mud[1], "the turf ends where the mud begins")
	assert_true(mud[0] > 0.56, "the ground off the path (0.55 bare) is no mud and keeps its turf")


func test_the_turf_is_cleared_from_the_path_only() -> void:
	var field: GrassField = GrassField.new()
	field.mask_image = Image.create(1024, 1024, false, Image.FORMAT_RG8)
	field.call("_paint_inn_yard")
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var half: float = TerrainConsts.WORLD_HALF
	var rim_left: int = 0
	var off_path: int = 0
	var paved: int = 0
	var paved_cut: int = 0
	for pz: int in range(int(half) + 80, int(half) + 114):
		for px: int in range(int(half) - 6, int(half) + 31):
			var at: Vector2 = Vector2(float(px) + 0.5 - half, float(pz) + 0.5 - half)
			var w: Color = splat.get_pixel(px, pz)
			var bare: float = w.r / maxf(w.r + w.g + w.b + w.a, 0.0001)
			var cut: bool = field.mask_image.get_pixel(px, pz).g > 0.5
			var inside: bool = at.distance_to(Vector2(GrassField.INN_YARD.x, GrassField.INN_YARD.y)) <= GrassField.INN_YARD.z
			if cut and (not inside or bare < GrassField.INN_BARE):
				off_path += 1
			var core: bool = at.distance_to(Vector2(GrassField.INN_YARD.x, GrassField.INN_YARD.y)) <= GrassField.INN_CORE
			if core and bare >= GrassField.INN_PAVED:
				paved += 1
				paved_cut += 1 if cut else 0
			elif inside and bare >= GrassField.INN_BARE and not cut:
				rim_left += 1
	field.free()
	assert_eq(off_path, 0, "no turf is cleared off the path or outside the yard")
	assert_eq(rim_left, 0, "none stands on the churned rim")
	assert_true(paved > 8, "the yard has a path")
	assert_true(paved_cut > paved / 4 and paved_cut < paved, "grass grows between some of the stones: %d of %d cleared" % [paved_cut, paved])


## The ground's own rule for the yard's mud (mud_yard and mud_inn in the include and the baked stones, said again here) at
## 16 points a square metre, against the turf's mask. The mask is a metre coarse and knows no noise, so some mud stays
## under turf: about 12 m2 of 41 when this was written (its rim, the stones sunk in the core, and past the mask's radius).
func test_little_of_the_yards_mud_stands_under_turf() -> void:
	var field: GrassField = GrassField.new()
	field.mask_image = Image.create(1024, 1024, false, Image.FORMAT_RG8)
	field.call("_paint_inn_yard")
	var splat: Image = (load(GrassField.SPLAT_PATH) as Texture2D).get_image()
	if splat.is_compressed():
		splat.decompress()
	var lattice: Image = (load("res://shaders/inc/noise_lattice.png") as Texture2D).get_image()
	if lattice.is_compressed():
		lattice.decompress()
	var yard_at: PackedFloat64Array = _uniform("inn_yard")
	var bare_at: PackedFloat64Array = _uniform("inn_mud_bare")
	var stone_map: Image = (load("res://assets/forged/world/cobble_stones.png") as Texture2D).get_image()
	if stone_map.is_compressed():
		stone_map.decompress()
	var half: float = TerrainConsts.WORLD_HALF
	var muddy: int = 0
	var under_turf: int = 0
	for sz: int in range(84 * 4, 111 * 4):
		for sx: int in range(-2 * 4, 27 * 4):
			var xz: Vector2 = Vector2(float(sx) + 0.5, float(sz) + 0.5) / 4.0
			var away: float = xz.distance_to(Vector2(yard_at[0], yard_at[1]))
			var yard: float = 1.0 - smoothstep(yard_at[2], yard_at[3], away + (_noise(lattice, xz * 0.7) - 0.5) * 3.0)
			if away >= yard_at[3] + 2.0 or yard <= 0.0:
				continue
			var share: float = _bare(splat, xz + Vector2.ONE * half - Vector2.ONE * 0.5)
			var stones: float = _stones(splat, lattice, stone_map, xz)
			var rough_edge: float = share + (_noise(lattice, xz * 1.3 + Vector2.ONE * 7.0) - 0.5) * 0.08
			var mud: float = smoothstep(0.0, 0.15, yard) * smoothstep(bare_at[0], bare_at[1], rough_edge) * (1.0 - stones)
			if mud >= 0.5:
				muddy += 1
				var cell: Vector2i = Vector2i((xz + Vector2.ONE * half).floor())
				under_turf += 1 if field.mask_image.get_pixel(cell.x, cell.y).g <= 0.5 else 0
	field.free()
	var mud_m2: float = float(muddy) / 16.0
	var under_m2: float = float(under_turf) / 16.0
	assert_true(mud_m2 > 25.0, "the yard has its mud: %.1f m2" % mud_m2)
	assert_true(under_m2 < 14.0, "of %.1f m2 of mud %.1f m2 lie under turf" % [mud_m2, under_m2])


## The shader reads the rule from a picture (content_src/world/inn_stones.py): it is the rule said here, and the shader
## reads it as baked. Run the bake again after a change of the yard's numbers or of the splat map.
func test_the_baked_yard_is_the_rule() -> void:
	var code: String = FileAccess.get_file_as_string(INCLUDE).replace("\r", "")
	for line: String in ["return textureLod(inn_bake, (at - inn_yard.xy) / (2.0 * inn_bake_half) + 0.5, 0.0).rg;",
			"float field = mud_inn_baked(xz).r;",
			"return stone.x <= 0.0 ? field : mix(step(0.5, mud_inn_baked(stone.yz).g), field, far);",
			"return d < inn_yard.w + 2.0 ? 1.0 - smoothstep(inn_yard.z, inn_yard.w, d + (nz_value(xz * 0.7) - 0.5) * 3.0) : 0.0;",
			"return distance(xz, inn_yard.xy) < inn_yard.w + 2.3;"]:
		assert_true(code.contains(line), line)
	# read as stored: lossless, no smaller copies, never re-packed for the GPU, and no colour conversion on the way
	var settings: String = FileAccess.get_file_as_string("res://assets/forged/world/inn_stones.png.import")
	for line: String in ["compress/mode=0", "mipmaps/generate=false", "detect_3d/compress_to=0"]:
		assert_true(settings.contains(line), line)
	assert_true(code.contains("uniform sampler2D inn_bake : hint_default_black, filter_linear, repeat_disable;"), "plain values, held at the edge")
	# the yard's numbers the picture was made with (a changed step alone moves too few stones for the samples below)
	var used: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/forged/world/inn_stones.json"))
	for named: String in ["inn_yard", "inn_door"]:
		var made_with: Array = used[named]
		assert_eq(PackedFloat64Array(made_with), _uniform(named), named + ": run inn_stones.py again")
	for named: String in ["inn_stone_step", "inn_bake_half"]:
		var made_with: Array = used[named]
		var number: float = made_with[0]
		assert_almost(number, _number(named), 0.0001, named + ": run inn_stones.py again")
	var baked: Image = _image("res://assets/forged/world/inn_stones.png")
	var splat: Image = _image(GrassField.SPLAT_PATH)
	var lattice: Image = _image("res://shaders/inc/noise_lattice.png")
	var yard_at: PackedFloat64Array = _uniform("inn_yard")
	var half: float = _number("inn_bake_half")
	var step_m: float = _number("inn_stone_step")
	var worst: float = 0.0
	var wrong: int = 0
	var paving: int = 0
	for row: int in range(3, baked.get_height(), 7):
		for col: int in range(3, baked.get_width(), 7):
			var share: Vector2 = Vector2(float(col) + 0.5, float(row) + 0.5) / Vector2(baked.get_size())
			var at: Vector2 = Vector2(yard_at[0], yard_at[1]) + (share * 2.0 - Vector2.ONE) * half
			var here: float = _field_at(splat, lattice, at)
			var beside: float = 1.0
			for offset: Vector2 in [Vector2(step_m, 0.0), Vector2(-step_m, 0.0), Vector2(0.0, step_m), Vector2(0.0, -step_m)]:
				beside = minf(beside, _field_at(splat, lattice, at + offset))
			var whole: bool = here >= 0.5 or beside >= 0.5
			var c: Color = baked.get_pixel(col, row)
			worst = maxf(worst, absf(c.r - here))
			wrong += 1 if (c.g > 0.5) != whole else 0
			paving += 1 if whole else 0
	assert_true(paving > 200, "the yard has its paving: %d" % paving)
	assert_true(worst < 0.03, "the field: off by %.3f at most" % worst)
	assert_true(wrong <= 3, "the stones: %d of them differ" % wrong)
	for x: int in baked.get_width():
		assert_true(baked.get_pixel(x, 0).r + baked.get_pixel(x, baked.get_height() - 1).r
				+ baked.get_pixel(0, x).r + baked.get_pixel(baked.get_width() - 1, x).r == 0.0, "nothing at the picture's edge")


func _image(path: String) -> Image:
	var image: Image = (load(path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	return image


func _number(named: String) -> float:
	var rx: RegEx = RegEx.create_from_string("uniform float %s = ([0-9.]+);" % named)
	return rx.search(FileAccess.get_file_as_string(INCLUDE)).get_string(1).to_float()


## The rule of the baked stones: mud or stone by the whole stone, and a single covered stone among stones stays stone.
func _stones(splat: Image, lattice: Image, stone_map: Image, xz: Vector2) -> float:
	var uv: Vector2 = xz / 2.2      # splat_tile.w (test_plaza_mud holds the map to the texture's scale)
	var m: Color = stone_map.get_pixel(posmod(floori(uv.x * stone_map.get_width()), stone_map.get_width()),
			posmod(floori(uv.y * stone_map.get_height()), stone_map.get_height()))
	if m.b <= 0.0:
		return _field_at(splat, lattice, xz)
	var at: Vector2 = (uv + (Vector2(m.r, m.g) - Vector2.ONE * 0.5) * 0.5) * 2.2
	if _field_at(splat, lattice, at) >= 0.5:
		return 1.0
	var step_m: float = _number("inn_stone_step")
	var beside: float = 1.0
	for offset: Vector2 in [Vector2(step_m, 0.0), Vector2(-step_m, 0.0), Vector2(0.0, step_m), Vector2(0.0, -step_m)]:
		beside = minf(beside, _field_at(splat, lattice, at + offset))
	return 1.0 if beside >= 0.5 else 0.0


## How much a place is paving, the yard judged there (content_src/world/inn_stones.py field).
func _field_at(splat: Image, lattice: Image, xz: Vector2) -> float:
	var yard_at: PackedFloat64Array = _uniform("inn_yard")
	var door: PackedFloat64Array = _uniform("inn_door")
	var away: float = xz.distance_to(Vector2(yard_at[0], yard_at[1]))
	var yard: float = 1.0 - smoothstep(yard_at[2], yard_at[3], away + (_noise(lattice, xz * 0.7) - 0.5) * 3.0)
	var share: float = _bare(splat, xz + Vector2.ONE * TerrainConsts.WORLD_HALF - Vector2.ONE * 0.5)
	var at_door: float = 1.0 - smoothstep(1.5, door[2], xz.distance_to(Vector2(door[0], door[1])))
	var ragged: float = (_noise(lattice, xz * 1.7 + Vector2.ONE * 3.0) - 0.5) * 0.22 + (_noise(lattice, xz * 5.0) - 0.5) * 0.08
	return smoothstep(0.35, 0.7, yard + (_noise(lattice, xz * 3.1 + Vector2.ONE * 11.0) - 0.5) * 0.55) \
			* smoothstep(0.67, 0.86, share + ragged - 0.14 * at_door)


## The share of bare path at a texel position of the splat map, read between four texels as the ground reads it.
func _bare(splat: Image, texel: Vector2) -> float:
	var at: Vector2i = Vector2i(texel.floor())
	var f: Vector2 = texel - texel.floor()
	var w: Color = splat.get_pixelv(at).lerp(splat.get_pixelv(at + Vector2i(1, 0)), f.x).lerp(
			splat.get_pixelv(at + Vector2i(0, 1)).lerp(splat.get_pixelv(at + Vector2i(1, 1)), f.x), f.y)
	return w.r / maxf(w.r + w.g + w.b + w.a, 0.0001)


## nz_value as the ground reads it, from the baked lattice.
func _noise(lattice: Image, p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
	var x0: int = posmod(int(i.x), 256)
	var x1: int = posmod(int(i.x) + 1, 256)
	var y0: int = posmod(int(i.y), 256)
	var y1: int = posmod(int(i.y) + 1, 256)
	return lerpf(lerpf(lattice.get_pixel(x0, y0).r, lattice.get_pixel(x1, y0).r, f.x),
			lerpf(lattice.get_pixel(x0, y1).r, lattice.get_pixel(x1, y1).r, f.x), f.y)


## The numbers of a uniform's default, read from the include.
func _uniform(named: String) -> PackedFloat64Array:
	var rx: RegEx = RegEx.create_from_string("uniform vec[234] %s = vec[234]\\(([^)]*)\\)" % named)
	var found: RegExMatch = rx.search(FileAccess.get_file_as_string(INCLUDE))
	var out: PackedFloat64Array = PackedFloat64Array()
	assert_not_null(found, named)
	if found != null:
		for part: String in found.get_string(1).split(","):
			out.append(part.strip_edges().to_float())
	return out
