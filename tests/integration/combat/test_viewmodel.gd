extends TestCase
## P3-G: everything under the player's camera that is drawn (arms, the held weapon, the lantern) goes through the viewmodel projection
## (shaders/inc/viewmodel.gdshaderinc): its meshes carry the instance uniform `vm_params` with the narrower field of view of CombatFeel, and
## the world's own meshes do not. The wool of the sleeve is brown, not slate: its saturation is lifted from the project wool's.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"

var _root: Node


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _meshes(n: Node, out: Array[GeometryInstance3D]) -> void:
	var gi: GeometryInstance3D = n as GeometryInstance3D
	if gi != null:
		out.append(gi)
	for c: Node in n.get_children():
		_meshes(c, out)


func test_held_things_are_in_the_viewmodel_and_the_world_is_not() -> void:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	var p: Player = arena.spawn()
	p.feed(PlayerCommand.new())
	p.combat.equip_slot(4)
	for i: int in range(10):
		await tree.physics_frame
	var feel: CombatFeel = p.combat.feel
	assert_true(feel.vm_fov_deg > 30.0 and feel.vm_fov_deg < p.camera.fov, "the viewmodel camera is narrower than the world's (%.0f against %.0f)" % [feel.vm_fov_deg, p.camera.fov])
	var held: Array[GeometryInstance3D] = []
	_meshes(p.camera, held)
	assert_true(held.size() >= 3, "arms, weapon and lantern are drawn")
	var marked: int = 0
	for gi: GeometryInstance3D in held:
		var v: Variant = gi.get_instance_shader_parameter(&"vm_params")
		if v is Vector4:
			var vm: Vector4 = v
			if is_equal_approx(vm.x, feel.vm_fov_deg):
				marked += 1
	assert_true(marked >= held.size() - 1, "every mesh under the camera is marked (%d of %d)" % [marked, held.size()])
	# VIS-10: the held meshes are drawn where the eye sees them, not where they are, and they ignore the paraboloid warp of a lamp's shadow
	# pass: one that cast a shadow would throw it in the wrong place.
	for gi: GeometryInstance3D in held:
		assert_eq(gi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%s casts no shadow" % gi.name)
	var world: Array[GeometryInstance3D] = []
	_meshes(arena, world)
	for gi: GeometryInstance3D in world:
		if p.camera.is_ancestor_of(gi) or not (gi is MeshInstance3D):
			continue
		var v: Variant = gi.get_instance_shader_parameter(&"vm_params")
		if v is Vector4:
			var vm: Vector4 = v
			assert_true(vm.x == 0.0, "the world mesh %s is not in the viewmodel" % gi.name)
			break


## P3-R: the graded map set of the artist's arms: the sleeve and gloves read as worn wool and leather (not the source's black), and nothing shines.
func test_arm_maps_are_graded_warm_and_matte() -> void:
	var albedo: Image = Image.load_from_file(ProjectSettings.globalize_path(FpArms.SKIN_DIR + "fp_skin_albedo.png"))
	var rough: Image = Image.load_from_file(ProjectSettings.globalize_path(FpArms.SKIN_DIR + "fp_skin_roughness.png"))
	assert_true(albedo != null and rough != null, "the graded maps exist")
	albedo.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	rough.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var sum: Color = Color(0.0, 0.0, 0.0)
	var rsum: float = 0.0
	for y: int in range(64):
		for x: int in range(64):
			var c: Color = albedo.get_pixel(x, y)
			sum += c
			rsum += rough.get_pixel(x, y).r
	var n: float = 64.0 * 64.0
	var mean: Color = sum / n
	assert_true(mean.r > mean.b, "the arms are warm (brown wool, leather and skin), not the source's neutral black: %s" % str(mean))
	assert_true(mean.get_luminance() > 0.1, "lifted out of the source's black: %f" % mean.get_luminance())
	assert_true(rsum / n >= 0.8, "matte: mean roughness %f" % (rsum / n))


## P3-45: areas of the arms' UV sheet (1024 to the side) that hold one thing only.
const GLOVE_AREA: Rect2i = Rect2i(620, 440, 380, 380)
const BARE_AREA: Rect2i = Rect2i(10, 694, 190, 190)
const SLEEVE_AREA: Rect2i = Rect2i(70, 36, 480, 480)
const NIGHT_GLOVE_GREY: float = 0.0338
const NIGHT_BARE_GREY: float = 0.0407


func _mean(map: String, area: Rect2i) -> Color:
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(FpArms.SKIN_DIR + map))
	var k: int = img.get_width() / 1024
	var part: Image = img.get_region(Rect2i(area.position * k, area.size * k))
	part.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	var sum: Color = Color(0.0, 0.0, 0.0)
	for y: int in range(part.get_height()):
		for x: int in range(part.get_width()):
			sum += part.get_pixel(x, y)
	return sum / float(part.get_width() * part.get_height())


## The grey the picture's grade sees in a colour.
func _grade_grey(c: Color) -> float:
	var w: Vector3 = (load(MoodTuning.PATH) as MoodTuning).grey_weights
	var lin: Color = c.srgb_to_linear()
	return lin.r * w.x + lin.g * w.y + lin.b * w.z


## P3-45: the gloves are aged dark leather with a trace of brown, the fingers bare skin of a stronger colour, at every hour.
func test_gloves_are_a_trace_of_brown_and_weaker_in_colour_than_the_skin() -> void:
	for map: String in FpArms.ALBEDO_MAPS:
		var glove: Color = _mean(map, GLOVE_AREA)
		var bare: Color = _mean(map, BARE_AREA)
		assert_true(glove.h * 360.0 > 15.0 and glove.h * 360.0 < 40.0, "%s: the glove is brown, hue %.0f" % [map, glove.h * 360.0])
		assert_true(bare.h * 360.0 > 12.0 and bare.h * 360.0 < 40.0, "%s: the skin is warm, hue %.0f" % [map, bare.h * 360.0])
		assert_true(glove.s > 0.18 and glove.s < 0.42, "%s: a trace of brown, no orange: saturation %.2f" % [map, glove.s])
		assert_true(bare.s > glove.s, "%s: the skin has more colour than the glove (%.2f against %.2f)" % [map, bare.s, glove.s])
		assert_true(glove.v < 0.5, "%s: dark leather, no light tan: %.2f" % [map, glove.v])


## P3-45: the approved night keeps its tones (numbers of the map approved before, taken with _grade_grey), by day the hands are lifted.
func test_night_tones_of_the_hands_are_kept_and_the_day_lifts_them() -> void:
	var night: String = FpArms.ALBEDO_MAPS[0]
	var day: String = FpArms.ALBEDO_MAPS[FpArms.ALBEDO_MAPS.size() - 1]
	assert_almost(_grade_grey(_mean(night, GLOVE_AREA)) / NIGHT_GLOVE_GREY, 1.0, 0.08, "the glove's grey at night")
	assert_almost(_grade_grey(_mean(night, BARE_AREA)) / NIGHT_BARE_GREY, 1.0, 0.08, "the skin's grey at night")
	assert_true(_grade_grey(_mean(day, GLOVE_AREA)) > 1.8 * NIGHT_GLOVE_GREY, "the glove is lifted by day")
	assert_true(_grade_grey(_mean(day, BARE_AREA)) > _grade_grey(_mean(day, GLOVE_AREA)), "bare skin is lighter than leather by day")
	var sleeve: Color = _mean(night, SLEEVE_AREA)
	for map: String in FpArms.ALBEDO_MAPS:
		assert_true(_mean(map, SLEEVE_AREA).is_equal_approx(sleeve), "%s: the sleeve is the same at every hour" % map)


func test_the_hands_follow_the_hour() -> void:
	var last: int = FpArms.ALBEDO_MAPS.size() - 1
	for hour: float in [18.2, 19.0, 21.0, 0.0, 3.0, 6.5]:
		assert_eq(FpArms.day_step(hour), 0, "the night's map at %.1f" % hour)
	for hour: float in [8.5, 12.0, 16.5]:
		assert_eq(FpArms.day_step(hour), last, "the day's map at %.1f" % hour)
	var before: int = last
	for i: int in range(31):
		var step: int = FpArms.day_step(16.0 + 0.08 * float(i))
		assert_true(step <= before and before - step <= 1, "dusk goes one step at a time")
		before = step
	var arms: FpArms = FpArms.new()
	_root = arms
	(Engine.get_main_loop() as SceneTree).root.add_child(arms)
	arms.setup(load("res://content/moves/combat_feel.tres") as CombatFeel)
	var mat: ShaderMaterial = arms.mesh.get_surface_override_material(FpArms.SURFACE) as ShaderMaterial
	for row: Array in [[12.0, last], [23.0, 0]]:
		var hour: float = row[0]
		var index: int = row[1]
		arms.show_hour(hour)
		var shown: Variant = mat.get_shader_parameter(&"albedo_tex")
		assert_true(shown is Texture2D, "a map on the arms")
		var tex: Texture2D = shown
		assert_eq(tex.resource_path, FpArms.SKIN_DIR + FpArms.ALBEDO_MAPS[index], "the map on the arms at %.0f" % hour)
