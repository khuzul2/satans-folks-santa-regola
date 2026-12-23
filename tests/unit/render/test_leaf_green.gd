extends TestCase
## VIS-27: a slight touch of green in the vegetation by day; nothing else takes it, night is as authored.

const DIR: String = "res://assets/forged/materials/"
const VEGETATION_MATERIALS: Array[String] = ["mat_pine", "mat_billboard_tree", "mat_leaves", "mat_leaves_tree", "mat_moss"]
const VEGETATION_SHADERS: PackedStringArray = ["bush.gdshader", "far_tree.gdshader", "fern.gdshader", "grass.gdshader",
		"grass_cover.gdshader", "grass_fern.gdshader", "weed.gdshader"]
## Engine materials with a leaf texture (or none): its path, to judge the colour the albedo makes of it.
const TEXTURES: Dictionary = {
	"mat_pine": "res://assets/forged/textures/foliage/Leaves_Pine.png",
	"mat_billboard_tree": "res://assets/forged/textures/billboards/tree_atlas.png",
	"mat_leaves": "res://assets/forged/textures/foliage/Leaves.png",
	"mat_leaves_tree": "res://assets/forged/textures/foliage/Leaves_NormalTree.png",
}


func _t() -> LeafGreenTuning:
	return load(LeafGreenTuning.PATH) as LeafGreenTuning


## Mean linear colour of the leaf texels (white for a material without texture).
func _texel(name: String) -> Vector3:
	if not TEXTURES.has(name):
		return Vector3.ONE
	var path: String = TEXTURES[name]
	var img: Image = (load(path) as Texture2D).get_image()
	img.decompress()
	var sum: Vector3 = Vector3.ZERO
	var n: int = 0
	for y: int in range(0, img.get_height(), 4):
		for x: int in range(0, img.get_width(), 4):
			var c: Color = img.get_pixel(x, y)
			if c.a > 0.5:
				var lin: Color = c.srgb_to_linear()
				sum += Vector3(lin.r, lin.g, lin.b)
				n += 1
	return sum / float(maxi(n, 1))


## The leaf under a neutral light bright enough to sit where the spruces sit (grey 0.2 on screen), through the day grade.
func _on_screen(name: String, color: Color) -> Color:
	var mood: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	var lin: Color = color.srgb_to_linear()
	var a: Vector3 = _texel(name) * Vector3(lin.r, lin.g, lin.b)
	var k: float = Color(0.2, 0.2, 0.2).srgb_to_linear().r / a.dot(mood.grey_weights)
	a *= k
	return MoodGrade.grade(Color(a.x, a.y, a.z).linear_to_srgb(), 0.0, mood)


func test_the_tuning_names_vegetation_materials_only() -> void:
	var names: Array[String] = []
	for path: String in _t().day_colors:
		assert_true(path.begins_with(DIR), path)
		names.append(path.get_file().get_basename())
	names.sort()
	var want: Array[String] = VEGETATION_MATERIALS.duplicate()
	want.sort()
	assert_eq(names, want)


func test_leaves_turn_slightly_green_by_day_and_keep_their_brightness() -> void:
	var t: LeafGreenTuning = _t()
	for name: String in VEGETATION_MATERIALS:
		var path: String = DIR + name + ".tres"
		var day: Color = t.day_colors[path]
		var before: Color = _on_screen(name, LeafGreen.authored(path))
		var after: Color = _on_screen(name, day)
		var hue: float = after.h * 360.0
		assert_true(hue > 130.0 and hue < 160.0, "%s hue %.0f" % [name, hue])
		assert_true(after.s > 0.12 and after.s < 0.22, "%s saturation %.3f (was %.3f)" % [name, after.s, before.s])
		assert_true(after.s > before.s + 0.03, "%s is greener: %.3f from %.3f" % [name, after.s, before.s])
		assert_true(absf(after.get_luminance() / before.get_luminance() - 1.0) < 0.05,
				"%s brightness %.3f from %.3f" % [name, after.get_luminance(), before.get_luminance()])


func test_no_green_by_night_and_a_little_less_in_rain_and_at_dusk() -> void:
	var t: LeafGreenTuning = _t()
	for h: float in [19.5, 20.0, 21.0, 23.0, 0.0, 3.0, 5.0, 5.5]:
		assert_eq(LeafGreen.weight(h, 0.0, t), 0.0, "no green at %.1f" % h)
	assert_eq(LeafGreen.weight(12.0, 0.0, t), 1.0, "full by day")
	var rain: float = LeafGreen.weight(12.0, 1.0, t)
	assert_true(rain < 1.0 and rain > 0.7, "rain %.2f" % rain)
	var dusk: float = LeafGreen.weight(18.75, 0.0, t)
	assert_true(dusk < 1.0 and dusk > 0.4, "dusk %.2f" % dusk)
	var prev: float = 0.0
	for i: int in range(241):
		var w: float = LeafGreen.weight(float(i) * 0.1, 0.0, t)
		assert_true(absf(w - prev) < 0.13, "no jump at %.1f" % (float(i) * 0.1))
		prev = w


func test_materials_are_as_authored_by_night() -> void:
	var t: LeafGreenTuning = _t()
	var authored: Dictionary = {}
	for path: String in t.day_colors:
		authored[path] = LeafGreen.authored(path)
	LeafGreen.apply(1.0, t)
	for path: String in t.day_colors:
		var day: Color = t.day_colors[path]
		assert_eq(_shown(path), day, path + " takes the day colour")
	LeafGreen.apply(0.0, t)
	for path: String in t.day_colors:
		assert_eq(_shown(path), authored[path], path + " is bit for bit as authored")


func _shown(path: String) -> Color:
	var mat: Material = load(path) as Material
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).albedo_color
	return (mat as ShaderMaterial).get_shader_parameter(&"tint")


## Cloth, skin, ground, stone, timber, weapons: no other shader can take the green, and no actor uses a leaf material.
func test_nothing_else_takes_the_green() -> void:
	for file: String in DirAccess.get_files_at("res://shaders"):
		if not file.ends_with(".gdshader"):
			continue
		var code: String = FileAccess.get_file_as_string("res://shaders/" + file)
		var takes: bool = code.contains("leaf_green")
		assert_eq(takes, VEGETATION_SHADERS.has(file), file)
	var leaf: Array[String] = []
	for name: String in VEGETATION_MATERIALS:
		leaf.append(DIR + name + ".tres")
	for path: String in _scenes("res://scenes"):
		if path.begins_with("res://scenes/props/nature/") or path.begins_with("res://scenes/world/props/dressing/"):
			continue
		var text: String = FileAccess.get_file_as_string(path)
		for mat: String in leaf:
			assert_false(text.contains(mat), "%s takes %s" % [path, mat])
	for i: int in range(1, 6):
		var dead: String = FileAccess.get_file_as_string("res://scenes/props/nature/dead-tree-%d.tscn" % i)
		assert_false(dead.contains("mat_billboard_tree.tres"), "a dead tree stays grey at a distance")


func _scenes(dir: String) -> Array[String]:
	var out: Array[String] = []
	for file: String in DirAccess.get_files_at(dir):
		if file.ends_with(".tscn"):
			out.append(dir + "/" + file)
	for sub: String in DirAccess.get_directories_at(dir):
		out.append_array(_scenes(dir + "/" + sub))
	return out
