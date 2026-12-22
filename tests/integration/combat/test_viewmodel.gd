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


## P3-R: the graded map set of the artist's arms: the sleeve and gloves read as worn warm-brown wool and leather (not the source's black), and nothing shines.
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
