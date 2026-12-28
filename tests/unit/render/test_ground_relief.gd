extends TestCase
## The ground's own mud and the depth of mud and paving close up: the terrain's material holds the new pictures at one tile, and each
## graphics level's reach of the relief comes to every material that draws the ground.

const MUD_DIR: String = "res://assets/forged/textures/tex_ground_mud/"
const COBBLE_HEIGHT: String = "res://assets/forged/textures/tex_cobble/height.webp"
const MUD_TILE_M: float = 8.0        # tools/forge/ground/mud.py's TILE_M

var _was: int = 1
var _reach: Array = []


func before_each() -> void:
	_was = Settings.graphics_level
	_reach.clear()
	for ground: ShaderMaterial in GroundMaterials.all():
		_reach.append(ground.get_shader_parameter(&"relief_reach"))


func after_each() -> void:
	Settings.graphics_level = _was
	var root: Window = (Engine.get_main_loop() as SceneTree).root
	GraphicsQuality.apply_viewport(root, GraphicsQuality.tuning(), _was)
	GraphicsQuality.apply_server(GraphicsQuality.tuning(), _was)
	var grounds: Array[ShaderMaterial] = GroundMaterials.all()
	for i: int in range(grounds.size()):
		grounds[i].set_shader_parameter(&"relief_reach", _reach[i])


func test_the_terrain_has_its_own_mud_and_the_paving_its_height() -> void:
	var terrain: ShaderMaterial = load(GroundMaterials.TERRAIN) as ShaderMaterial
	var mud: Dictionary[String, Texture2D] = {}
	for part: String in ["albedo", "normal", "relief"]:
		var texture: Texture2D = terrain.get_shader_parameter(StringName("tex_mud_" + part))
		assert_true(texture != null and texture.resource_path == MUD_DIR + part + ".webp", "tex_mud_%s is the ground's own" % part)
		if texture == null:
			return
		mud[part] = texture
		assert_eq(texture.get_width(), texture.get_height(), "%s is square" % part)
	assert_eq(mud["normal"].get_width(), mud["albedo"].get_width(), "colour and normal at one size")
	assert_eq(mud["relief"].get_width() * 2, mud["albedo"].get_width(), "the relief at half of it")
	var height: Texture2D = terrain.get_shader_parameter(&"tex_cobble_height")
	assert_true(height != null and height.resource_path == COBBLE_HEIGHT, "the paving's height")
	var include: String = FileAccess.get_file_as_string("res://shaders/inc/puddle.gdshaderinc")
	var tile: RegExMatch = RegEx.create_from_string("uniform vec4 splat_tile = vec4\\( *([0-9.]+)").search(include)
	assert_almost(tile.get_string(1).to_float(), MUD_TILE_M, 0.001, "the mud is laid as wide as it was composed")


func test_each_level_reaches_both_ground_materials() -> void:
	var t: GraphicsTuning = GraphicsQuality.tuning()
	assert_eq(t.ground_relief_m.size(), 3, "a reach for each level")
	assert_almost(t.ground_relief_m[0], 0.0, 0.001, "Low draws the ground flat")
	assert_true(t.ground_relief_m[1] > 0.0 and t.ground_relief_m[2] >= t.ground_relief_m[1], "High and Cinematic have depth")
	assert_eq(GroundMaterials.all().size(), 2, "the terrain and the crypt's earth")
	var quality: GraphicsQuality = GraphicsQuality.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(quality)
	for level: int in [0, 1, 2]:
		Settings.graphics_level = level
		quality.apply()
		for ground: ShaderMaterial in GroundMaterials.all():
			var reach: float = ground.get_shader_parameter(&"relief_reach")
			assert_almost(reach, t.ground_relief_m[level], 0.001, "%s at level %d" % [ground.resource_path.get_file(), level])
	quality.free()
