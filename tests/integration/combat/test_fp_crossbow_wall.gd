extends TestCase
## P3-Z3: the crossbow nose to a wall, aimed and shot: no part of an arm or a hand comes near the eye inside the view (one huge thumb filled the corner).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const CROSSBOW_SLOT: int = 6
const NEAR_M: float = 0.25
const NONE: Array[StringName] = []
const BLOCK: Array[StringName] = [InputActions.BLOCK]
const BOTH: Array[StringName] = [InputActions.ATTACK, InputActions.BLOCK]

var _tree: SceneTree
var _root: Node3D
var _p: Player


func after_each() -> void:
	ProjectilePool.reset()
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(wall_at: float) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	after_each()
	Game.new_game(1)
	_root = Node3D.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_physics_process(false)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(CROSSBOW_SLOT)
	for i: int in range(3):
		await _tree.physics_frame
	_step(60, NONE, NONE)
	if not _p.ranged.loaded:
		_step(1, [InputActions.ATTACK], [InputActions.ATTACK])
		_step(int(Projectile.tuning().crank_s * 60.0) + 40, NONE, NONE)
	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = Layers.WORLD
	var col: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(6.0, 6.0, 0.2)
	col.shape = box
	body.add_child(col)
	_root.add_child(body)
	body.global_position = _p.camera.global_position + Vector3(0.0, 0.0, -(wall_at + 0.1))
	for i: int in range(3):
		await _tree.physics_frame


func _step(n: int, held: Array[StringName], pressed: Array[StringName]) -> void:
	for i: int in range(n):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else NONE))
		_p._physics_process(DT)


## The bones of arms and hands that are inside a 16:9 view and nearer the eye than NEAR_M, on this tick.
func _near_bones() -> Array[String]:
	var out: Array[String] = []
	var arms: FpArms = _p.combat.rig.arms
	var cam: Camera3D = _p.camera
	var tall: float = tan(deg_to_rad(cam.fov) * 0.5)
	var to_cam: Transform3D = cam.global_transform.affine_inverse() * arms.skeleton.global_transform
	for b: int in range(arms.skeleton.get_bone_count()):
		var at: Vector3 = to_cam * arms.skeleton.get_bone_global_pose(b).origin
		if at.z < -0.01 and absf(at.y / at.z) < tall and absf(at.x / at.z) < tall * 16.0 / 9.0 and at.length() < NEAR_M:
			out.append(arms.skeleton.get_bone_name(b))
	return out


func test_nothing_of_the_arms_comes_up_to_the_eye_when_shooting_nose_to_a_wall() -> void:
	for wall_at: float in [0.36, 0.45, 0.6]:
		await _setup(wall_at)
		var bad: Array[String] = []
		for i: int in range(220):
			var held: Array[StringName] = BOTH if i >= 40 and i < 44 else BLOCK
			_step(1, held, held if i == 0 or i == 40 else NONE)
			var near: Array[String] = _near_bones()
			if not near.is_empty() and bad.size() < 6:
				bad.append("tick %d: %s" % [i, str(near.slice(0, 3))])
		assert_eq(_p.ranged.shots_fired, 1, "%.2f: shot" % wall_at)
		assert_true(bad.is_empty(), "wall at %.2f m: %s" % [wall_at, str(bad)])
