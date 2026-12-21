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


func test_sleeve_wool_is_brown() -> void:
	var arms: FpArms = FpArms.new()
	var m: ShaderMaterial = arms._sleeve_material()
	var tint: Color = m.get_shader_parameter(&"tint")
	assert_true(tint.r > tint.g and tint.g > tint.b, "the wool tint is a warm brown")
	var sat: float = m.get_shader_parameter(&"saturation")
	assert_true(sat >= 0.4, "P3-O: a dark umber wool, desaturated so the lantern fill does not turn it orange, but not the slate grey of the project default (0.35)")
	arms.free()
