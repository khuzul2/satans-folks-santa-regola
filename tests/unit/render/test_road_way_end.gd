extends TestCase
## P3-82: by day the road into the square does not end in a step. The road map's carried-on way stops square at z 12;
## along the walk the road's share must change gently, the mud must not thin out where it gives way to the square's,
## and each wheel track must run on whole. The shader's sums are done here without their noise. Nights keep the map.

const MUD_PATH: String = "res://assets/forged/world/road_mud.png"
const SPLAT_PATH: String = "res://assets/forged/world/splat.png"
const PUDDLE_PATH: String = "res://shaders/inc/puddle.gdshaderinc"
const GROUND_PATH: String = "res://shaders/inc/master_world.gdshaderinc"
const STEP_M: float = 0.5
const MOST_PER_STEP: float = 0.2
const LEAST_MUD: float = 0.85
const LEAST_TRACK: float = 0.8


func test_the_road_share_along_the_square_entrance_has_no_step() -> void:
	var mud: Image = _image(MUD_PATH)
	for x: float in [-1.0, 0.0, 1.5] as Array[float]:
		var last: float = -1.0
		var worst: float = 0.0
		var z: float = 34.0
		while z >= -16.0:
			var share: float = _road_share(mud, x, z)
			if last >= 0.0:
				worst = maxf(worst, absf(share - last))
			last = share
			z -= STEP_M
		assert_true(worst <= MOST_PER_STEP, "x %.1f: the road share steps by %.2f" % [x, worst])


func test_the_mud_does_not_thin_where_the_road_gives_way_to_the_square() -> void:
	var mud: Image = _image(MUD_PATH)
	var splat: Image = _image(SPLAT_PATH)
	for x: float in [-1.0, 0.0, 1.5] as Array[float]:
		var least: float = 1.0
		var least_z: float = 0.0
		var z: float = 19.0
		while z >= 9.0:
			var road: float = _road_share(mud, x, z)
			var covered: float = minf(road + _plaza(splat, x, z, road), 1.0)
			if covered < least:
				least = covered
				least_z = z
			z -= STEP_M
		assert_true(least >= LEAST_MUD, "x %.1f: only %.2f mud at z %.1f" % [x, least, least_z])
	var code: String = FileAccess.get_file_as_string(GROUND_PATH)
	assert_true(code.contains("min(plaza_mud + road_k, 1.0), day_k)"), "the ground adds the two muds up by day")


func test_each_wheel_track_runs_on_without_a_gap() -> void:
	var mud: Image = _image(MUD_PATH)
	var splat: Image = _image(SPLAT_PATH)
	var end: PackedFloat64Array = _numbers("uniform vec3 road_way_end = vec3(")
	var run: PackedFloat64Array = _numbers("uniform vec2 road_way_run = vec2(")
	var code: String = FileAccess.get_file_as_string(PUDDLE_PATH)
	assert_true(end.size() == 3 and run.size() == 2, "the fade's and the tracks' numbers")
	for line: String in ["road_k *= k;", "rut *= k;", "day_rut *= k;", "smoothstep(0.1, 0.6, max(plaza, road))",
			"1.0 - smoothstep(road_way_end.z - 2.0, road_way_end.z, z)"]:
		assert_true(code.contains(line), "puddle.gdshaderinc: %s" % line)
	if end.size() != 3 or run.size() != 2:
		return
	assert_true(run[1] <= end[1] - 4.0, "the tracks reach on into the square")
	for x: float in [-run[0], run[0]] as Array[float]:
		var z: float = 19.0
		var least: float = 1.0
		var least_z: float = 0.0
		while z >= end[1] - 2.0:
			var road: float = _road_share(mud, x, z)
			var on_way: float = (1.0 - smoothstep(end[2] - 2.0, end[2], z)) * smoothstep(run[1] - 1.0, run[1] + 4.0, z)
			on_way *= smoothstep(0.1, 0.6, maxf(_plaza(splat, x, z, road), road))
			var depth: float = maxf(road, on_way)    # the road's own track is as deep as its share
			if depth < least:
				least = depth
				least_z = z
			z -= STEP_M
		assert_true(least >= LEAST_TRACK, "x %.2f: the track is only %.2f deep at z %.1f" % [x, least, least_z])


# The share of road mud at (x, z) by day: mud_road's smoothstep over the map's distance, times the way's fade.
func _road_share(mud: Image, x: float, z: float) -> float:
	var share: float = 1.0 - smoothstep(-0.45, 0.55, _sample(mud, x, z).r * 8.0 - 3.0)
	var end: PackedFloat64Array = _numbers("uniform vec3 road_way_end = vec3(")
	if end.size() == 3 and absf(x) < end[0] and z > end[1] - 2.0 and z < end[2] + 1.0:
		share *= smoothstep(end[1], end[2], z)
	return share


# The square's mud: the paving's share of the splat map, less what the road has taken of it.
func _plaza(splat: Image, x: float, z: float, road: float) -> float:
	var c: Color = _sample(splat, x, z)
	var stones: float = c.a / maxf(c.r + c.g + c.b + c.a, 0.0001)
	return stones * (1.0 - road)


func _sample(image: Image, x: float, z: float) -> Color:
	var u: float = x + 512.0 - 0.5
	var v: float = z + 512.0 - 0.5
	var i: int = floori(u)
	var j: int = floori(v)
	var top: Color = image.get_pixel(i, j).lerp(image.get_pixel(i + 1, j), u - i)
	return top.lerp(image.get_pixel(i, j + 1).lerp(image.get_pixel(i + 1, j + 1), u - i), v - j)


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
