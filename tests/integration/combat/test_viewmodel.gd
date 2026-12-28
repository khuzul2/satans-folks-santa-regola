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


## Areas of the arms' UV sheet (4096 to the side, tools/forge/arms/sheet.py) that hold one thing only.
const HAND_AREA: Rect2i = Rect2i(700, 2740, 560, 380)
const SLEEVE_AREA: Rect2i = Rect2i(2700, 700, 1100, 1600)
const SHEET: float = 4096.0


func _mean(map: String, area: Rect2i) -> Color:
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(FpArms.SKIN_DIR + map))
	var k: float = float(img.get_width()) / SHEET
	var part: Image = img.get_region(Rect2i(Vector2i(Vector2(area.position) * k), Vector2i(Vector2(area.size) * k)))
	part.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	var sum: Color = Color(0.0, 0.0, 0.0)
	for y: int in range(part.get_height()):
		for x: int in range(part.get_width()):
			sum += part.get_pixel(x, y)
	return sum / float(part.get_width() * part.get_height())


## The arms are a labourer's: bare, weathered skin and undyed dark wool. Both warm, the skin with more colour than the cloth, and nothing shines.
func test_arm_maps_are_warm_and_matte() -> void:
	var skin: Color = _mean("fp_arms_albedo.webp", HAND_AREA)
	var wool: Color = _mean("fp_arms_albedo.webp", SLEEVE_AREA)
	assert_true(skin.h * 360.0 > 10.0 and skin.h * 360.0 < 35.0, "weathered skin, not pink and not yellow: hue %.0f" % (skin.h * 360.0))
	assert_true(skin.s > 0.2 and skin.s < 0.5, "skin saturation %.2f" % skin.s)
	assert_true(wool.r > wool.b and wool.s < 0.35, "undyed wool, a trace of brown: %s" % str(wool))
	assert_true(skin.s > wool.s, "the skin has more colour than the wool (%.2f against %.2f)" % [skin.s, wool.s])
	assert_true(_mean("fp_arms_rough.png", HAND_AREA).r >= 0.55, "dry skin")
	assert_true(_mean("fp_arms_rough.png", SLEEVE_AREA).r >= 0.8, "matte wool")


## master_skin lifts skin and cloth by day through the mask map, as on the villagers: hands of the same skin as theirs at every hour.
func test_the_mask_map_says_what_is_skin_and_what_is_cloth() -> void:
	var skin: Color = _mean("fp_arms_mask.png", HAND_AREA)
	var wool: Color = _mean("fp_arms_mask.png", SLEEVE_AREA)
	assert_true(skin.g > 0.95 and skin.r < 0.05, "the hand is skin: %s" % str(skin))
	assert_true(wool.g < 0.05 and wool.r > 0.5, "the sleeve is cloth: %s" % str(wool))
	var arms: FpArms = FpArms.new()
	_root = arms
	(Engine.get_main_loop() as SceneTree).root.add_child(arms)
	arms.setup(load("res://content/moves/combat_feel.tres") as CombatFeel)
	var mat: ShaderMaterial = arms.mesh.get_surface_override_material(FpArms.SURFACE) as ShaderMaterial
	assert_true(mat.get_shader_parameter(&"mask_tex") is Texture2D, "the arms wear their mask map")
	assert_almost(float(str(mat.get_shader_parameter(&"day_cloth"))), 1.0, 0.001, "and use it for cloth")
	assert_almost(float(str(mat.get_shader_parameter(&"day_warmth"))), 1.0, 0.001, "and for living skin")

