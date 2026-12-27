extends TestCase
## VIS-27: a slight touch of green in the vegetation by day; nothing else takes it, night is as authored.

const DIR: String = "res://assets/forged/materials/"
const VEGETATION_MATERIALS: Array[String] = ["mat_pine", "mat_needles_tall", "mat_needles_fir", "mat_billboard_tree", "mat_billboard_tall", "mat_leaves", "mat_leaves_tree", "mat_moss"]
const VEGETATION_SHADERS: PackedStringArray = ["bush.gdshader", "far_tree.gdshader", "fern.gdshader", "grass.gdshader",
		"grass_cover.gdshader", "grass_fern.gdshader", "weed.gdshader"]
## Engine materials with a leaf texture (or none): its path, to judge the colour the albedo makes of it.
const TEXTURES: Dictionary = {
	"mat_needles_tall": "res://assets/forged/textures/tex_pine_needles/albedo.png",
	"mat_needles_fir": "res://assets/forged/textures/tex_fir_boughs/albedo.png",
	"mat_pine": "res://assets/forged/textures/foliage/Leaves_Pine.png",
	"mat_billboard_tree": "res://assets/forged/textures/billboards/tree_atlas.png",
	"mat_billboard_tall": "res://assets/forged/textures/billboards/tree_atlas.png",
	"mat_leaves": "res://assets/forged/textures/foliage/Leaves.png",
	"mat_leaves_tree": "res://assets/forged/textures/foliage/Leaves_NormalTree.png",
}


func _t() -> LeafGreenTuning:
	return load(LeafGreenTuning.PATH) as LeafGreenTuning


## The atlas cells of the tall pines' cards. The others there belong to other materials, and their bark keeps its own colour.
const TALL_CELLS: Vector2i = Vector2i(20, 26)
const CELL_PX: Vector2i = Vector2i(256, 512)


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
			if name == "mat_billboard_tall":
				var cell: int = y / CELL_PX.y * 8 + x / CELL_PX.x
				if cell < TALL_CELLS.x or cell >= TALL_CELLS.y or c.r > c.g:
					continue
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
	LeafGreen.weight(12.0, 0.0, t)
	LeafGreen.apply(1.0, t)
	for path: String in t.day_colors:
		var day: Color = t.glow_albedo[path] if t.glow_albedo.has(path) else t.day_colors[path]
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


## VIS-31: the shade of the near spruces gives out a little green by day, and the albedo beneath is lowered to match.
func test_the_shade_of_the_near_spruces_is_green_by_day_and_dark_by_night() -> void:
	const SUNLIT: float = 0.39      # green light on a crown at noon, linear: sun and ambient; the shade has the ambient alone
	const SHADED: float = 0.13
	var t: LeafGreenTuning = _t()
	assert_eq(t.shade_glow.keys(), t.glow_albedo.keys())
	for path: String in t.shade_glow:
		var mat: BaseMaterial3D = load(path) as BaseMaterial3D
		assert_true(mat.emission_enabled, path)
		assert_eq(mat.emission_operator, BaseMaterial3D.EMISSION_OP_MULTIPLY, path + ": added, the texture would glow by night")
		assert_eq(mat.emission_texture, mat.albedo_texture, path)
		var glow: Color = t.shade_glow[path]
		var under: Color = t.glow_albedo[path]
		var day: Color = t.day_colors[path]
		assert_true(glow.r == 0.0 and glow.b == 0.0, path + " gives out green alone")
		var was: float = day.srgb_to_linear().g
		var now_g: float = under.srgb_to_linear().g
		var e: float = glow.srgb_to_linear().g
		assert_almost((now_g * SUNLIT + e) / (was * SUNLIT), 1.0, 0.05, path + ": a sunlit crown as before")
		assert_true((now_g * SHADED + e) / (was * SHADED) > 1.4, path + ": the shade gains")
		LeafGreen.apply(LeafGreen.weight(12.0, 0.0, t), t)
		assert_eq(mat.emission, glow, path + " by day")
		assert_eq(mat.albedo_color, under, path + " by day")
		LeafGreen.apply(LeafGreen.weight(18.0, 0.0, t), t)
		assert_eq(mat.emission, Color.BLACK, path + " in the evening")
		assert_eq(mat.albedo_color, day, path + " in the evening takes the plain day colour")
		for h: float in [19.25, 23.0, 3.0, 5.5]:
			LeafGreen.apply(LeafGreen.weight(h, 0.0, t), t)
			assert_eq(mat.emission, Color.BLACK, "%s gives nothing at %.1f" % [path, h])
	LeafGreen.apply(LeafGreen.weight(12.0, 0.0, t), t)
	LeafGreen.apply(0.0, t)


## VIS-31: the glow does not dim by itself, so it takes the weather's light: a crown keeps its brightness beside the
## scene, in the sun and in the shade, as under a clear sky.
func test_the_glow_follows_the_weathers_light() -> void:
	const SHEEN: float = 0.0095     # linear light of the needles that the albedo does not make: the sheen, and the red
	const SHOWN: float = 0.55       # about how the shown brightness goes with the linear light this low
	var t: LeafGreenTuning = _t()
	var path: String = DIR + "mat_pine.tres"
	var pine: BaseMaterial3D = load(path) as BaseMaterial3D
	var mean: float = _texel("mat_pine").y
	var day_c: Color = t.day_colors[path]
	var under_c: Color = t.glow_albedo[path]
	var glow_c: Color = t.shade_glow[path]
	var was: float = day_c.srgb_to_linear().g * mean
	var under: float = under_c.srgb_to_linear().g * mean
	var glow: float = glow_c.srgb_to_linear().g * mean
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	(Engine.get_main_loop() as SceneTree).root.add_child(ctrl)
	var clear: Vector2 = Vector2.ZERO               # sun and ambient energy
	var clear_ratio: Dictionary[float, float] = {}
	for weather: int in [Enums.Weather.CLEAR, Enums.Weather.RAIN, Enums.Weather.FOG, Enums.Weather.STORM, Enums.Weather.DRIZZLE]:
		ctrl.force_state(weather, 1)
		ctrl.apply_hour(12.0)
		if weather == Enums.Weather.CLEAR:
			clear = Vector2(ctrl.last.sun_energy, ctrl.last.ambient_energy)
		var sun: float = ctrl.last.sun_energy / clear.x
		var ambient: float = ctrl.last.ambient_energy / clear.y
		var energy: float = pine.emission_energy_multiplier
		assert_almost(energy, lerpf(ambient, sun, t.glow_sun_share), 0.001, "weather %d" % weather)
		# green light on a crown under a clear noon: the shade has the ambient alone (0.13), a sunlit side sun too (0.39)
		for level: float in [0.13, 0.39]:
			var sunny: float = (level - 0.13) / level
			var k: float = lerpf(ambient, sun, sunny)
			var now: float = under * level * k + glow * energy + SHEEN * ambient
			var ratio: float = pow(now / (was * level * k + SHEEN * ambient), SHOWN)
			if weather == Enums.Weather.CLEAR:
				clear_ratio[level] = ratio
			assert_almost(ratio / clear_ratio[level], 1.0, 0.05, "weather %d, light %.2f" % [weather, level])
	ctrl.free()
	assert_eq(pine.emission, Color.BLACK, "given back with the controller")
	assert_almost(pine.emission_energy_multiplier, 1.0, 0.0001, "given back with the controller")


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
	for cell: int in range(TALL_CELLS.x, TALL_CELLS.y):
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


## A bough keeps its cover from 5 m to where the far card takes over (77 m, the sixth mip level at 1080 lines): in the picture's own mip
## levels no level in use is thinner than the first, none more than a quarter thicker. Without the shader's gain the last is a little thin.
func test_the_needles_keep_their_cover_in_the_mip_levels() -> void:
	const LAST_LEVEL: int = 6
	var mat: ShaderMaterial = load(DIR + "mat_needles_tall.tres") as ShaderMaterial
	var cut: float = _default_of(mat, "alpha_cut")
	var gain: float = _default_of(mat, "mip_gain")
	assert_true(cut > 0.0 and gain > 0.0, "the shader's own numbers (%f, %f)" % [cut, gain])
	var img: Image = (load(TEXTURES["mat_needles_tall"]) as Texture2D).get_image()
	assert_true(img.get_mipmap_count() >= LAST_LEVEL, "imported with mipmaps")
	img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	var with_gain: PackedFloat32Array = _cover(img, LAST_LEVEL, cut, gain)
	var plain: PackedFloat32Array = _cover(img, LAST_LEVEL, cut, 0.0)
	for level: int in range(1, LAST_LEVEL + 1):
		var share: float = with_gain[level] / with_gain[0]
		assert_true(share >= 1.0 and share <= 1.25, "level %d covers %.2f of the first" % [level, share])
		var bare: float = plain[level] / plain[0]
		assert_true(bare > 0.85 and bare <= 1.25, "level %d covers %.2f of the first without the gain" % [level, bare])
		assert_true(with_gain[level] >= plain[level], "level %d: the gain takes nothing away" % level)


## Share of the texels of each mip level that pass the alpha cut.
func _cover(img: Image, last: int, cut: float, gain: float) -> PackedFloat32Array:
	var data: PackedByteArray = img.get_data()
	var out: PackedFloat32Array = PackedFloat32Array()
	for level: int in range(last + 1):
		var from: int = img.get_mipmap_offset(level) if level > 0 else 0
		var texels: int = (img.get_width() >> level) * (img.get_height() >> level)
		var n: int = 0
		for k: int in range(texels):
			n += 1 if float(data[from + k * 4 + 3]) / 255.0 * (1.0 + float(level) * gain) >= cut else 0
		out.append(float(n) / float(texels))
	return out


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
