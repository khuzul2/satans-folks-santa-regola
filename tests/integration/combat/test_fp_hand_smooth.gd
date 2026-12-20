extends TestCase
## P3-A: the hands do not saw back and forth against the render rate while the player walks. Between two physics ticks the engine draws
## the camera and the skeleton interpolated, but the hands are re-aimed from kept requests: those must be in the rig's own space, so that
## the wrist's place in the view depends on the interpolation fraction only (a stride of 5 cm of the body must not show in it).
## The failing form: world-space requests put the wrist a whole stride off the weapon at the start of every tick (hands jumped 3 cm each frame).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MAX_STEP_M: float = 0.004
const FRACTIONS: Array[float] = [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]

var _root: Node
var _tree: SceneTree


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _wrist_in_view(rig: FpRig, s: StringName) -> Vector3:
	return rig.global_transform.affine_inverse() * rig.arms.wrist_world(s)


func test_wrist_is_independent_of_where_the_body_is_in_the_world() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	var p: Player = arena.spawn()
	p.set_look(0.0, 0.0)
	p.feed(PlayerCommand.new())
	p.combat.equip_slot(4)
	for i: int in range(40):
		await _tree.physics_frame
	var walk: Array[StringName] = []
	p.feed(PlayerCommand.make(Vector2(0.0, 1.0), walk))
	for i: int in range(20):
		await _tree.physics_frame
	var rig: FpRig = p.combat.rig
	for s: StringName in FpArms.SIDES:
		var worst_step: float = 0.0
		var last: Vector3 = Vector3.ZERO
		for k: int in range(FRACTIONS.size()):
			rig.blend_hands(FRACTIONS[k])
			var here: Vector3 = _wrist_in_view(rig, s)
			# the same blend with the body a stride further on in the world: the view must not change
			p.global_position += Vector3(0.0, 0.0, -0.05)
			rig.blend_hands(FRACTIONS[k])
			var moved: Vector3 = _wrist_in_view(rig, s)
			p.global_position -= Vector3(0.0, 0.0, -0.05)
			worst_step = maxf(worst_step, here.distance_to(moved))
			if k > 0:
				assert_true(here.distance_to(last) < MAX_STEP_M * 6.0, "%s wrist jumps %.4f m between two fractions" % [s, here.distance_to(last)])
			last = here
		assert_true(worst_step < 0.001, "%s wrist depends on the body's world position by %.4f m" % [s, worst_step])
