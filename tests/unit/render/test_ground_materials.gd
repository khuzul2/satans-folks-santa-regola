extends TestCase
## P3-97: the terrain's material is the terrain's alone; the earth over the crypt stair wears a copy that follows it.

const CHUNKS: String = "res://scenes/world/chunks"


func _both() -> Array[ShaderMaterial]:
	return [load(GroundMaterials.TERRAIN) as ShaderMaterial, load(GroundMaterials.EARTH_COVER) as ShaderMaterial]


func _assert_alike(when: String) -> void:
	var terrain: ShaderMaterial = _both()[0]
	var cover: ShaderMaterial = _both()[1]
	var names: Array[StringName] = GroundMaterials.uniforms(terrain)
	assert_true(names.size() > 100, "the shader's values are listed: %d" % names.size())
	for name: StringName in names:
		assert_eq(cover.get_shader_parameter(name), terrain.get_shader_parameter(name), "%s: %s" % [when, name])


## The file as generated. After a change to terrain_master.tres run tools/world/author_village.tscn -- --only=poi_church.
func test_the_cover_wears_a_copy_of_the_terrain_material() -> void:
	var terrain: ShaderMaterial = _both()[0]
	var cover: ShaderMaterial = _both()[1]
	assert_false(cover == terrain, "its own material")
	assert_true(cover.shader == terrain.shader, "the ground's shader")
	assert_eq(cover.render_priority, terrain.render_priority, "drawn in the terrain's turn")
	assert_eq(GroundMaterials.all(), _both(), "both are fed at run time")
	_assert_alike("as saved")
	var mesh: ArrayMesh = load("res://scenes/world/buildings/poi_church__yard_mesh.res") as ArrayMesh
	var worn: bool = false
	for i: int in range(mesh.get_surface_count()):
		worn = worn or mesh.surface_get_material(i) == cover
	assert_true(worn, "the churchyard's cover wears it")


## What the game writes at run time: the sward tint (GrassField) and the mist (FarHaze). Wetness is a global shader value,
## so it reaches every material of the ground's shader; the cover must have that shader and read the global.
func test_rain_and_night_reach_the_cover_as_they_reach_the_ground() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	var env: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	env.follow_clock = false
	tree.root.add_child(env)
	var field: GrassField = GrassField.new()
	field.build()
	var haze: FarHaze = env.get_node("FarHaze") as FarHaze
	var cover: ShaderMaterial = _both()[1]
	assert_eq(cover.get_shader_parameter(&"sward_gain"), field.tuning.sward_gain, "the sward tint")
	var mists: Array[float] = []
	for case: Array in [[Enums.Weather.FOG, 12.0, 0.0], [Enums.Weather.RAIN, 12.0, 1.0], [Enums.Weather.CLEAR, 23.0, 0.0],
			[Enums.Weather.RAIN, 23.0, 1.0]]:
		var weather: int = case[0]
		var hour: float = case[1]
		var wet: float = case[2]
		env.force_state(weather, 1)
		env.set_wetness(wet)
		env.apply_hour(hour, 0.0)
		haze.sync()
		assert_eq(env.wetness(), wet)
		var mist: float = cover.get_shader_parameter(&"far_mist")
		mists.append(mist)
		_assert_alike("weather %d at %.0f h" % [weather, hour])
	assert_true(mists[0] > 0.0, "a foggy noon lays mist on the cover: %s" % str(mists))
	assert_true(FileAccess.get_file_as_string("res://shaders/inc/master_world.gdshaderinc").contains("global uniform float g_wetness;"), "wetness is the world's, not a material's")
	field._exit_tree()     # never in the tree: put the terrain material back
	field.free()
	for name: StringName in GrassField.GROUND_PARAMS:
		assert_eq(cover.get_shader_parameter(name), null, "%s goes with the field" % name)
	env.get_parent().remove_child(env)
	env.free()


## P3-97: what was set on the terrain material beside the four ground sets (make_world_material.gd keeps them).
func test_the_terrain_material_keeps_its_maps() -> void:
	var terrain: ShaderMaterial = _both()[0]
	for name: StringName in [&"use_ctl", &"ground_ctl", &"road_mud", &"cobble_stones", &"inn_bake"] as Array[StringName]:
		assert_true(terrain.get_shader_parameter(name) != null, "%s is set" % name)
	assert_eq(terrain.render_priority, 1, "the ground is drawn after the other opaque things")


## A prop or building that shares the terrain's material made views slower even where it was not in sight (P3-97).
func test_nothing_but_the_terrain_uses_its_material() -> void:
	# the walk can see such a use: the terrain's own meshes have it
	var meshes: PackedStringArray = DirAccess.get_files_at(CHUNKS)
	var seen: int = 0
	for file: String in meshes:
		if file.begins_with("c_") and file.ends_with("_lod0.res"):
			for dependency: String in ResourceLoader.get_dependencies(CHUNKS + "/" + file):
				seen += 1 if dependency.ends_with(GroundMaterials.TERRAIN) else 0
	assert_true(seen > 0, "a terrain mesh lists the terrain's material")
	var users: Array[String] = []
	var files: Array[String] = []
	for dir: String in ["res://scenes", "res://content_src", "res://assets", "res://content"] as Array[String]:
		_files(dir, files)
	assert_true(files.size() > 500, "the walk found the project: %d" % files.size())
	for path: String in files:
		# the terrain's own meshes, and only those
		if path.begins_with(CHUNKS + "/c_") and path.contains("_lod"):
			continue
		for dependency: String in ResourceLoader.get_dependencies(path):
			if dependency.ends_with(GroundMaterials.TERRAIN):
				users.append(path)
	assert_eq(users, [] as Array[String], "these share the terrain's material; give them GroundMaterials.EARTH_COVER")


func _files(dir: String, out: Array[String]) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_files(dir + "/" + sub, out)
	for file: String in DirAccess.get_files_at(dir):
		if file.get_extension() in ["tscn", "tres", "res"]:
			out.append(dir + "/" + file)
