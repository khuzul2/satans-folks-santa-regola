extends TestCase
## P3-82: by day the road into the square does not end in a step. The road map's carried-on way stops square at z 12;
## the mud's road share along the walk (map, then the shader's fade, noise left out) must change gently, and the way's
## wheel tracks must reach on past the map's end. Nights keep the control map.

const MUD_PATH: String = "res://assets/forged/world/road_mud.png"
const PUDDLE_PATH: String = "res://shaders/inc/puddle.gdshaderinc"
const STEP_M: float = 0.5
const MOST_PER_STEP: float = 0.2


func test_the_road_share_along_the_square_entrance_has_no_step() -> void:
	var mud: Image = _image(MUD_PATH)
	var end: PackedFloat64Array = _numbers("uniform vec3 road_way_end = vec3(")
	for x: float in [-1.0, 0.0, 1.5] as Array[float]:
		var last: float = -1.0
		var worst: float = 0.0
		var worst_z: float = 0.0
		var z: float = 34.0
		while z >= -16.0:
			var share: float = _road_share(mud, x, z, end)
			if last >= 0.0 and absf(share - last) > worst:
				worst = absf(share - last)
				worst_z = z
			last = share
			z -= STEP_M
		assert_true(worst <= MOST_PER_STEP,
				"x %.1f: the road share steps by %.2f at z %.1f" % [x, worst, worst_z])


func test_the_ground_uses_the_fade_and_the_tracks_run_on() -> void:
	var code: String = FileAccess.get_file_as_string(PUDDLE_PATH)
	for line: String in ["road_k *= k;", "rut *= k;", "day_rut *= k;", "mud_way_tracks(xz) * day_k"]:
		assert_true(code.contains(line), "puddle.gdshaderinc: %s" % line)
	var end: PackedFloat64Array = _numbers("uniform vec3 road_way_end = vec3(")
	var run: PackedFloat64Array = _numbers("uniform vec2 road_way_run = vec2(")
	assert_true(end.size() == 3 and run.size() == 2, "the fade's and the tracks' numbers")
	if end.size() == 3 and run.size() == 2:
		assert_true(end[2] - end[1] >= 4.0, "the road fades over some metres")
		assert_true(run[1] <= end[1] - 4.0, "the tracks reach on into the square")


# The share of road mud at (x, z) by day: mud_road's smoothstep over the map's distance, times the way's fade.
func _road_share(mud: Image, x: float, z: float, end: PackedFloat64Array) -> float:
	var u: float = x + 512.0 - 0.5
	var v: float = z + 512.0 - 0.5
	var i: int = floori(u)
	var j: int = floori(v)
	var top: float = lerpf(mud.get_pixel(i, j).r, mud.get_pixel(i + 1, j).r, u - i)
	var bottom: float = lerpf(mud.get_pixel(i, j + 1).r, mud.get_pixel(i + 1, j + 1).r, u - i)
	var share: float = 1.0 - smoothstep(-0.45, 0.55, lerpf(top, bottom, v - j) * 8.0 - 3.0)
	if end.size() == 3 and absf(x) < end[0] and z > end[1] - 2.0 and z < end[2] + 1.0:
		share *= smoothstep(end[1], end[2], z)
	return share


# The numbers of a uniform's default in the shader, empty when it is not there.
func _numbers(start: String) -> PackedFloat64Array:
	var code: String = FileAccess.get_file_as_string(PUDDLE_PATH)
	var from: int = code.find(start)
	if from < 0:
		return PackedFloat64Array()
	from += start.length()
	return code.substr(from, code.find(")", from) - from).split_floats(",")


func _image(path: String) -> Image:
	var image: Image = (load(path) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	image = image.duplicate() as Image
	image.convert(Image.FORMAT_RGBA8)
	return image
