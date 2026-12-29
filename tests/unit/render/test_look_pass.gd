extends TestCase
## PM1-R1: kit materials are ShaderMaterials on the master shader (except the alpha-cutout foliage cards);
## the ground control map separates road from off-road; the fog is depth fog with a clear mid range.

const MASTER: String = "res://shaders/master_world.gdshader"
const HIDE: String = "mat_hide"             # the raw hides in the square keep their red at every Shadow level: a shader of their own
const HIDE_SHADER: String = "res://shaders/raw_hide.gdshader"
const IVY: String = "mat_ivy"               # the ivy on the walls takes the day's leaf green (test_leaf_green.gd): leaves, bark and shoots from one picture
const IVY_SHADER: String = "res://shaders/ivy.gdshader"
## The Nardis Waterfall stands in the far valley wall: its rock wears that wall's shader, and nardis_fall.gd lays the moving water
## over a plain stand-in.
const FAR_ROCK: String = "mat_nardis_rock"
const FAR_ROCK_SHADER: String = "res://src/world/backdrop_rock.gdshader"
const FAR_WATER: String = "mat_nardis_water"
## Fallen trunks, stumps and dead branches: scans with moss on whatever faces the sky, however the piece lies.
const FALLEN_WOOD: String = "mat_forest_wood"
const FOREST_ROCK: String = "mat_forest_rock"            # the same shader for the boulders
const FALLEN_WOOD_SHADER: String = "res://shaders/forest_wood.gdshader"
const FUR: String = "mat_fur"               # hides with their hair on: light wraps round hair and shows through its tips
const FUR_SHADER: String = "res://shaders/fur.gdshader"
## The hearth's bed of ash, its burning logs and the charred beam glow from their own cracks.
const ASH: String = "mat_hearth_ash"
const ASH_SHADER: String = "res://shaders/hearth_embers.gdshader"
const HEARTH_LOG: String = "mat_hearth_log"
const HEARTH_BEAM: String = "mat_hearth_beam"
const LOG_SHADER: String = "res://shaders/hearth_log.gdshader"
## Leaves that move in the wind like the weeds, and linen on a line (tools/forge/props/garden.py).
const GARDEN_LEAVES: String = "mat_garden_leaves"
const HERBS_HUNG: String = "mat_herbs_hung"
const WEED_SHADER: String = "res://shaders/weed.gdshader"
const LINEN: String = "mat_garden_linen"
const LINEN_SHADER: String = "res://shaders/garden_linen.gdshader"
const CUTOUT: Array[String] = ["mat_pine", "mat_leaves", "mat_leaves_tree", "mat_leaves_twist", "mat_flowers", "mat_vine",
		"mat_ivy_ruins", "mat_leaf_ruins", "mat_billboard_tree", "mat_billboard_tall", "mat_billboard_dead", "mat_needles_tall",
		"mat_needles_fir", "mat_twigs_bare"]


func test_kit_materials_use_the_master_shader() -> void:
	var dir: DirAccess = DirAccess.open("res://assets/forged/materials")
	assert_not_null(dir)
	if dir == null:
		return
	var seen: int = 0
	for file: String in dir.get_files():
		if not file.ends_with(".tres"):
			continue
		var base: String = file.get_basename()
		var mat: Material = load("res://assets/forged/materials/" + file) as Material
		assert_not_null(mat, file)
		if mat == null:
			continue
		seen += 1
		if CUTOUT.has(base) or base == FAR_WATER:
			continue
		assert_true(mat is ShaderMaterial, base + " is a ShaderMaterial")
		if mat is ShaderMaterial:
			var sm: ShaderMaterial = mat
			var own: Dictionary[String, String] = {HIDE: HIDE_SHADER, IVY: IVY_SHADER, FAR_ROCK: FAR_ROCK_SHADER, FALLEN_WOOD: FALLEN_WOOD_SHADER,
				FOREST_ROCK: FALLEN_WOOD_SHADER, FUR: FUR_SHADER, ASH: ASH_SHADER, HEARTH_LOG: LOG_SHADER, HEARTH_BEAM: LOG_SHADER,
				GARDEN_LEAVES: WEED_SHADER, HERBS_HUNG: WEED_SHADER, LINEN: LINEN_SHADER}
			var want: String = own.get(base, MASTER)
			assert_eq(sm.shader.resource_path, want, base + " uses its shader")
	assert_true(seen >= 35, "all kit materials found")


func test_roofs_do_not_glitter() -> void:
	var sm: ShaderMaterial = load("res://assets/forged/materials/mat_slate_roof.tres") as ShaderMaterial
	var floor_v: float = sm.get_shader_parameter(&"roughness_min")
	var spec: float = sm.get_shader_parameter(&"specular")
	assert_true(floor_v >= 0.7, "roof roughness floor")
	assert_true(spec <= 0.2, "roof specular low")


func test_ground_control_map_separates_the_road() -> void:
	var img: Image = (load("res://assets/forged/world/ground_ctl.png") as Texture2D).get_image()
	var splat: Image = (load("res://assets/forged/world/splat.png") as Texture2D).get_image()
	# the south road at z = 300 passes x = 0 (roads.json); a point 20 m off it is meadow or forest
	var on_x: int = 512
	var z_px: int = 512 + 300
	var on_road: Color = img.get_pixel(on_x, z_px)
	var off_road: Color = img.get_pixel(on_x + 40, z_px)
	assert_true(on_road.r * 8.0 - 3.0 < 0.5, "edge distance on the road is about zero or less")
	assert_true(off_road.r * 8.0 - 3.0 > 3.0, "20 m off the road the edge distance is large")
	var road_mud: float = splat.get_pixel(on_x, z_px).r
	var off_mud: float = splat.get_pixel(on_x + 40, z_px).r
	assert_true(road_mud > 0.8, "mud weight on the road")
	assert_true(off_mud < 0.1, "no mud weight off the road")


func test_fog_is_depth_fog_with_a_clear_mid_range() -> void:
	var root: Node3D = Node3D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	var ctrl: WorldEnvironmentController = (load("res://scenes/world/environment.tscn") as PackedScene).instantiate() as WorldEnvironmentController
	ctrl.follow_clock = false
	root.add_child(ctrl)
	ctrl.apply_hour(18.5, 0.0)
	var env: Environment = ctrl.environment
	assert_eq(env.fog_mode, Environment.FOG_MODE_DEPTH)
	# dusk visibility 120 m: the fog at 50 m (the road ahead) is well under half
	var t: float = clampf((50.0 - env.fog_depth_begin) / (env.fog_depth_end - env.fog_depth_begin), 0.0, 1.0)
	assert_true(pow(t, env.fog_depth_curve) * env.fog_density < 0.3, "road ahead at dusk stays readable")
	assert_true(env.fog_density < 1.0, "never a full wall")
	root.get_parent().remove_child(root)
	root.free()
