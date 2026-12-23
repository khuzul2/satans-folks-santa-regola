extends TestCase
## P3-Z: a ranged state broken off half way (a crank by a stagger or a dodge, a throw by a stagger) takes the weapon back as an arm: it never jumps.
## The player stands turned and away from the origin, as anywhere in the world.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const CROSSBOW_SLOT: int = 6
const KNIFE_SLOT: int = 7
const ATTACK: Array[StringName] = [InputActions.ATTACK]
const DODGE: Array[StringName] = [InputActions.DODGE]
const NONE: Array[StringName] = []

var _tree: SceneTree
var _root: Node3D
var _p: Player


func after_each() -> void:
	ProjectilePool.reset()
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int) -> void:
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
	_p.global_position = (arena.get_node("PlayerSpawn") as Marker3D).global_position + Vector3(4.0, 0.05, -3.0)
	_p.set_look(2.2, -0.1)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(3):
		await _tree.physics_frame
	_step(60, NONE, NONE)


func _step(n: int, held: Array[StringName], pressed: Array[StringName]) -> void:
	for i: int in range(n):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, pressed if i == 0 else NONE))
		_p._physics_process(DT)


## The furthest the drawn weapon moves against the view in one tick of `n`, millimetres; on every tick it is in the weapon hand.
## (main, measured the same way: a crank broken by a stagger 49 mm, by a dodge 41 mm; a throw broken by a stagger 7 to 40 mm.)
func _largest_step(n: int) -> float:
	var worst: float = 0.0
	var was: Vector3 = _p.camera.global_transform.affine_inverse() * _p.combat.rig.anchor.global_position
	for i: int in range(n):
		_step(1, NONE, NONE)
		var now: Vector3 = _p.camera.global_transform.affine_inverse() * _p.combat.rig.anchor.global_position
		var r: FpRig = _p.combat.rig
		var side: FpArms.ArmSide = r.arms.sides[r.main_hand()]
		var hand: Vector3 = r.arms.skeleton.global_transform * side.hand_tf.origin
		var want: Vector3 = r.anchor.global_transform * (side.socket.affine_inverse().origin * r.feel.arms_scale)
		assert_true(hand.distance_to(want) < 0.005, "tick %d: the weapon stays in the hand (%.1f mm off)" % [i, hand.distance_to(want) * 1000.0])
		worst = maxf(worst, now.distance_to(was) * 1000.0)
		was = now
	return worst


## The crank wound `ticks` far (from an unloaded crossbow), then broken off.
func _broken_crank(dodge: bool) -> float:
	var worst: float = 0.0
	for ticks: int in [20, 60, 100]:
		await _setup(CROSSBOW_SLOT)
		if _p.ranged.loaded:
			_step(1, ATTACK, ATTACK)
			_step(120, NONE, NONE)
		_step(1, ATTACK, ATTACK)
		_step(ticks, NONE, NONE)
		assert_eq(_p.ranged.phase, PlayerRanged.Phase.CRANK, "cranking after %d ticks" % ticks)
		if dodge:
			_step(1, DODGE, DODGE)
		else:
			_p.wounds.stagger_for(0.8)
		var step: float = _largest_step(60)
		print("[BREAK] crank %s after %d: %.1f mm" % ["dodge" if dodge else "stagger", ticks, step])
		worst = maxf(worst, step)
	return worst


func test_a_crank_broken_by_a_stagger_does_not_jump() -> void:
	var worst: float = await _broken_crank(false)
	assert_true(worst < 60.0, "%.1f mm in a tick" % worst)


func test_a_crank_broken_by_a_dodge_does_not_jump() -> void:
	var worst: float = await _broken_crank(true)
	assert_true(worst < 60.0, "%.1f mm in a tick" % worst)


func test_a_throw_broken_by_a_stagger_does_not_jump() -> void:
	var worst: float = 0.0
	for ticks: int in [4, 8]:
		await _setup(KNIFE_SLOT)
		_step(1, ATTACK, ATTACK)
		_step(ticks, ATTACK, NONE)
		var was_winding: bool = _p.ranged.phase == PlayerRanged.Phase.WINDUP
		_p.wounds.stagger_for(0.8)
		var step: float = _largest_step(60)
		print("[BREAK] throw stagger after %d (winding %s): %.1f mm" % [ticks, was_winding, step])
		worst = maxf(worst, step)
	assert_true(worst < 45.0, "%.1f mm in a tick" % worst)


## An execution takes the weapon just as the crossbow comes up: the authored moment of the raise does not stay on the arms.
func test_an_execution_drops_the_ranged_moment() -> void:
	await _setup(CROSSBOW_SLOT)
	var block: Array[StringName] = [InputActions.BLOCK]
	_step(4, block, block)
	assert_not_null(_p.combat.rig.ranged_sample, "the raise is drawn")
	_p.combat.begin_scripted_pose()
	assert_null(_p.combat.rig.ranged_sample, "and dropped")
