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
