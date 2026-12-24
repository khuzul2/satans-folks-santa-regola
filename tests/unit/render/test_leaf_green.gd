extends TestCase
## VIS-27: a slight touch of green in the vegetation by day; nothing else takes it, night is as authored.

const DIR: String = "res://assets/forged/materials/"
const VEGETATION_MATERIALS: Array[String] = ["mat_pine", "mat_needles_tall", "mat_billboard_tree", "mat_billboard_tall", "mat_leaves", "mat_leaves_tree", "mat_moss"]
const VEGETATION_SHADERS: PackedStringArray = ["bush.gdshader", "far_tree.gdshader", "fern.gdshader", "grass.gdshader",
		"grass_cover.gdshader", "grass_fern.gdshader", "weed.gdshader"]
## Engine materials with a leaf texture (or none): its path, to judge the colour the albedo makes of it.
const TEXTURES: Dictionary = {
	"mat_needles_tall": "res://assets/forged/textures/tex_pine_needles/albedo.png",
	"mat_pine": "res://assets/forged/textures/foliage/Leaves_Pine.png",
	"mat_billboard_tree": "res://assets/forged/textures/billboards/tree_atlas.png",
	"mat_billboard_tall": "res://assets/forged/textures/billboards/tree_atlas.png",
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


func test_the_tuning_names_vegetation_materials_only() -> void:
	var names: Array[String] = []
	for path: String in _t().day_colors:
		assert_true(path.begins_with(DIR), path)
		names.append(path.get_file().get_basename())
	names.sort()
	var want: Array[String] = VEGETATION_MATERIALS.duplicate()
	want.sort()
	assert_eq(names, want)


## The albedo the light sees by day is a green leaf; on screen (lit, fogged, graded) that is the slight touch asked for.
func test_leaves_are_painted_green_by_day_and_lose_their_white_sheen() -> void:
	var t: LeafGreenTuning = _t()
	var mood: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	for name: String in VEGETATION_MATERIALS:
		var day: Color = t.day_colors[DIR + name + ".tres"]
		var lin: Color = day.srgb_to_linear()
		var a: Vector3 = _texel(name) * Vector3(lin.r, lin.g, lin.b)
		var leaf: Color = Color(a.x, a.y, a.z).linear_to_srgb()
		var hue: float = leaf.h * 360.0
		assert_true(hue > 105.0 and hue < 155.0, "%s hue %.0f" % [name, hue])
		assert_true(a.y > a.x * 1.5 and a.y > a.z, "%s is green-led %s" % [name, a])
	var hue_only: Vector3 = t.leaf_hue
	assert_true(hue_only.y > hue_only.x * 4.0 and hue_only.y > hue_only.z * 2.0, "the shaders' leaf hue is a green")
	assert_true(mood.strength >= 0.8, "the grade still removes the rest")
	assert_true(t.day_specular < 0.5, "less sheen by day")
	for path: String in t.matte_materials:
		assert_true(t.day_colors.has(path), path)
	LeafGreen.apply(1.0, t)
	for path: String in t.matte_materials:
		assert_almost((load(path) as BaseMaterial3D).metallic_specular, t.day_specular, 0.001, path)
	LeafGreen.apply(0.0, t)
	for path: String in t.matte_materials:
		assert_almost((load(path) as BaseMaterial3D).metallic_specular, 0.5, 0.0001, path + " as authored by night")


func test_no_green_by_night_and_a_little_less_at_dusk() -> void:
	var t: LeafGreenTuning = _t()
	for h: float in [19.25, 19.5, 20.0, 21.0, 23.0, 0.0, 3.0, 5.0, 5.5]:
		assert_eq(LeafGreen.weight(h, 0.0, t), 0.0, "no green at %.1f" % h)
	assert_eq(LeafGreen.weight(12.0, 0.0, t), 1.0, "full by day")
	var rain: float = LeafGreen.weight(12.0, 1.0, t)
	assert_eq(rain, 1.0, "rain as by day: its light and wet leaves already mute the green")
	var dusk: float = LeafGreen.weight(18.75, 0.0, t)
	assert_true(dusk < 0.6 and dusk > 0.2, "dusk %.2f" % dusk)
	var prev: float = 0.0
	for i: int in range(241):
		var w: float = LeafGreen.weight(float(i) * 0.1, 0.0, t)
		assert_true(absf(w - prev) < 0.13, "no jump at %.1f" % (float(i) * 0.1))
		prev = w


func test_materials_are_as_authored_by_night() -> void:
	var t: LeafGreenTuning = _t()
	var authored: Dictionary = {}
	for path: String in t.day_colors:
		authored[path] = LeafGreen.authored(load(path) as Material)
	LeafGreen.apply(1.0, t)
	for path: String in t.day_colors:
		var day: Color = t.day_colors[path]
		assert_eq(_shown(path), day, path + " takes the day colour")
	LeafGreen.apply(0.0, t)
	for path: String in t.day_colors:
		assert_eq(_shown(path), authored[path], path + " is bit for bit as authored")


## GrassField copies the rosettes' colour into its own material: built by day, that material must still be grey at night.
func test_a_plant_restyled_by_day_keeps_the_authored_colour() -> void:
	var t: LeafGreenTuning = _t()
	var leaves: Material = load(DIR + "mat_leaves.tres") as Material
	var authored: Color = LeafGreen.authored(leaves)
	var mesh: BoxMesh = BoxMesh.new()
	mesh.material = leaves
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.multimesh = MultiMesh.new()
	mmi.multimesh.mesh = mesh
	var field: GrassField = GrassField.new()
	LeafGreen.apply(1.0, t)
	field._restyle_plant(mmi)
	LeafGreen.apply(0.0, t)
	var tint: Color = (mmi.material_override as ShaderMaterial).get_shader_parameter(&"tint")
	assert_eq(tint, authored)
	mmi.free()
	field.free()


func test_the_sheen_returns_exactly_in_small_steps() -> void:
	var t: LeafGreenTuning = _t()
	LeafGreen.apply(0.0, t)
	var before: Array[float] = []
	for path: String in t.matte_materials:
		before.append((load(path) as BaseMaterial3D).metallic_specular)
	for w: float in [1.0, 0.1, 0.01, 0.001, 0.0001, 0.00001, 0.000001, 0.0]:
		LeafGreen.apply(w, t)
	for i: int in range(t.matte_materials.size()):
		assert_eq((load(t.matte_materials[i]) as BaseMaterial3D).metallic_specular, before[i], t.matte_materials[i])


func test_the_shaders_keep_the_grade_grey() -> void:
	var code: String = FileAccess.get_file_as_string("res://shaders/inc/leaf_green.gdshaderinc")
	var w: Vector3 = (load(MoodTuning.PATH) as MoodTuning).grey_weights
	var want: String = "const vec3 LEAF_GREY_WEIGHTS = vec3(%.2f, %.2f, %.2f);" % [w.x, w.y, w.z]
	assert_true(code.contains(want), want)


## A rebuild of the tree scenes keeps the dead trees' own grey cards, which are the live cards but for the material.
func test_a_tree_rebuild_keeps_the_dead_cards_grey() -> void:
	for i: int in range(1, 6):
		for tree: String in ["pine-%d" % i, "dead-tree-%d" % i]:
			var want: String = BuildTreeScenes.billboard_material(tree)
			assert_eq(want == BuildTreeScenes.BILLBOARD_DEAD, tree.begins_with("dead"), tree)
			assert_true(FileAccess.get_file_as_string("res://scenes/props/nature/%s.tscn" % tree).contains(want), tree)
	var live: BaseMaterial3D = load(BuildTreeScenes.BILLBOARD_LIVE) as BaseMaterial3D
	var dead: BaseMaterial3D = load(BuildTreeScenes.BILLBOARD_DEAD) as BaseMaterial3D
	LeafGreen.apply(0.0, _t())
	assert_eq(dead.albedo_texture, live.albedo_texture)
	assert_eq(dead.albedo_color, live.albedo_color)
	assert_eq(dead.transparency, live.transparency)
	assert_eq(dead.texture_filter, live.texture_filter)


func _shown(path: String) -> Color:
	var mat: Material = load(path) as Material
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).albedo_color
	return (mat as ShaderMaterial).get_shader_parameter(&"tint")


## A tall pine is mostly trunk: from afar the trunk stays grey, and only the leaves of its card take the green.
func test_the_trunks_of_the_tall_pines_take_no_green() -> void:
	for i: int in range(1, 4):
		var tree: String = "pine-tall-%d" % i
		assert_eq(BuildTreeScenes.billboard_material(tree), BuildTreeScenes.BILLBOARD_TALL, tree)
		assert_true(FileAccess.get_file_as_string("res://scenes/props/nature/%s.tscn" % tree).contains(BuildTreeScenes.BILLBOARD_TALL), tree)
	assert_eq(FarHaze.billboard_material(BuildTreeScenes.BILLBOARD_TALL).get_shader_parameter(&"bark_stays"), 1.0)
	assert_eq(FarHaze.billboard_material(BuildTreeScenes.BILLBOARD_LIVE).get_shader_parameter(&"bark_stays"), 0.0, "the firs' cards are as they were")
	# the shader tells bark from leaf by red over green in the atlas: the lower half of a card is trunk alone, the top is mostly leaf
	var img: Image = (load(TEXTURES["mat_billboard_tall"]) as Texture2D).get_image()
	img.decompress()
	for cell: int in range(20, 26):
		var at: Vector2i = Vector2i(cell % 8 * 256, cell / 8 * 512)
		var bark: Vector2i = Vector2i.ZERO
		var leaf: Vector2i = Vector2i.ZERO
		for y: int in range(0, 512, 2):
			for x: int in range(0, 256, 2):
				var c: Color = img.get_pixel(at.x + x, at.y + y)
				if c.a < 0.5:
					continue
				var brown: int = 1 if c.r > c.g else 0
				if y > 300:
					bark += Vector2i(brown, 1)
				elif y < 170:
					leaf += Vector2i(1 - brown, 1)
		assert_true(bark.y > 100 and bark.x >= bark.y * 0.97, "cell %d: trunk %s" % [cell, bark])
		assert_true(leaf.y > 100 and leaf.x >= leaf.y * 0.6, "cell %d: leaves %s" % [cell, leaf])


## The needles are finer than a texel in the small mip levels. The shader gives alpha back per level, so a bough keeps its cover
## from 5 m to where the far card takes over; without that the crowns would thin out as one walks away.
func test_the_needles_keep_their_cover_in_the_mip_levels() -> void:
	var mat: ShaderMaterial = load(DIR + "mat_needles_tall.tres") as ShaderMaterial
	var cut: float = _default_of(mat, "alpha_cut")
	var gain: float = _default_of(mat, "mip_gain")
	var img: Image = (load(TEXTURES["mat_needles_tall"]) as Texture2D).get_image()
	assert_true(cut > 0.0 and gain > 0.0, "the shader's own numbers (%f, %f)" % [cut, gain])
	assert_true(img.has_mipmaps(), "imported with mipmaps")
	img.clear_mipmaps()
	img.decompress()
	var cover: Array[float] = []
	for level: int in range(5):
		var n: int = 0
		for y: int in img.get_height():
			for x: int in img.get_width():
				n += 1 if img.get_pixel(x, y).a * (1.0 + level * gain) >= cut else 0
		cover.append(float(n) / float(img.get_width() * img.get_height()))
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
	for level: int in range(1, 5):
		assert_true(cover[level] > cover[0] * 0.75 and cover[level] < cover[0] * 1.6, "level %d covers %.3f, the picture %.3f" % [level, cover[level], cover[0]])


## A uniform's value: the material's own, else the default in the shader's text (without a renderer the server knows none).
func _default_of(mat: ShaderMaterial, uniform_name: String) -> float:
	var own: Variant = mat.get_shader_parameter(uniform_name)
	if own is float:
		return own
	var found: RegExMatch = RegEx.create_from_string("uniform float %s\\b[^=;]*=\\s*([0-9.]+)" % uniform_name).search(mat.shader.code)
	return found.get_string(1).to_float() if found != null else 0.0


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
