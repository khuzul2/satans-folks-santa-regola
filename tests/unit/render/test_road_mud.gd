extends TestCase
## MOOD-6: the turf's road (ground_road.png) and the mud's road (road_mud.png) are one layout: the same widths on every
## texel, the turf's edge at most its shift further out. Outside the named areas the mud keeps the imported control map,
## and by day the road from the gate past the crossroads to the forest road has no break.

const MUD_PATH: String = "res://assets/forged/world/road_mud.png"
const SPLAT_PY: String = "res://content_src/world/splat.py"
const SHIFT_STEPS: int = 18     # DAY_EDGE_SHIFT_M of splat.py (0.55 m) in steps of 8/255 m


func test_turf_and_mud_read_one_layout() -> void:
	var road: Image = _image(GrassField.ROAD_PATH)
	var mud: Image = _image(MUD_PATH)
	var ctl: Image = _image(GrassField.CTL_PATH)
	assert_eq(mud.get_size(), road.get_size(), "one size")
	var a: PackedByteArray = road.get_data()
	var b: PackedByteArray = mud.get_data()
	var c: PackedByteArray = ctl.get_data()
	var widths: int = 0
	var edges: int = 0
	var outside: int = 0
	var i: int = 0
	while i < a.size():
		widths += 1 if a[i + 1] != b[i + 1] else 0
		var past: int = a[i] - b[i]
		edges += 1 if past < 0 or past > SHIFT_STEPS else 0
		if b[i + 2] == 0 and (b[i] != c[i] or b[i + 1] != c[i + 1]):
			outside += 1
		i += 4
	assert_eq(widths, 0, "texels whose road width differs")
	assert_eq(edges, 0, "texels whose edge differs by more than the turf's shift")
	assert_eq(outside, 0, "texels outside the areas that differ from the imported ground control")


func test_the_road_from_the_gate_to_the_forest_road_is_unbroken_by_day() -> void:
	var mud: Image = _image(MUD_PATH)
	var breaks: Array[int] = []
	for z: int in range(114, 246):
		var found: bool = false
		for x: int in range(-7, 10):
			var c: Color = mud.get_pixel(x + 512, z + 512)
			found = found or (c.r * 8.0 - 3.0 < -0.3 and c.g > 0.01)
		if not found:
			breaks.append(z)
	assert_eq(breaks, [] as Array[int], "metres without road")


## VIS-38: ground_ctl.png is the approved source of both road maps; the generator reads it and never writes it.
## (That the committed maps are what it builds: python content_src/world/splat.py --check.)
func test_the_generator_keeps_the_approved_ground_control() -> void:
	var code: String = FileAccess.get_file_as_string(SPLAT_PY)
	assert_true(code.contains('ctl = np.asarray(Image.open(GAME_MAPS / "ground_ctl.png")'), "built from the approved map")
	assert_false(code.contains("def ctl_map("), "no second ground control")
	assert_false(FileAccess.file_exists("res://content_src/world/out/ground_ctl.png"), "no other ground control beside it")


func _image(path: String) -> Image:
	var image: Image = (load(path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image = image.duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	return image
