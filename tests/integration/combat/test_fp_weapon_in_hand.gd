extends TestCase
## P3-V: the weapon can not be drawn anywhere but in the hand. The playtest (horde_real, `struck`) caught an empty fist with the sword floating beside it: the engine
## was drawing the weapon node at a stale pose of an earlier swing while the rig placed the hand bones itself. Now the engine interpolates neither: blend_hands
## draws both from the same two ticks. Driven here through swings, a knock out of a wall (push_out) and render fractions between ticks.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const FRACTIONS: Array[float] = [0.0, 0.35, 0.7, 1.0]
const TOL_M: float = 0.006

var _root: Node
var _tree: SceneTree
var _p: Player


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var arena: CombatArena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	arena.spawn_player = false
	_root.add_child(arena)
	_p = arena.spawn()
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	for i: int in range(40):
		await _tree.physics_frame


## How far (m) the drawn weapon's grip is from the grip the drawn hand holds; negative when the arm can not reach (the weapon is then pulled to the hand next tick).
func _apart() -> float:
	var rig: FpRig = _p.combat.rig
	var a: FpArms.ArmSide = rig.arms.sides[FpRig.DEFAULT_HAND]
	if a.clamped:
		return -1.0
	var hand: Transform3D = rig.arms.skeleton.global_transform * a.hand_tf
	var held: Vector3 = hand * (a.socket.origin)
	var view: Transform3D = rig.global_transform * rig.anchor.transform * rig.view.transform
	var drawn: Vector3 = rig._grip_main.frame(view).origin
	return held.distance_to(drawn)


func test_the_engine_interpolates_neither_the_weapon_nor_the_view() -> void:
	await _setup(4)
	var rig: FpRig = _p.combat.rig
	assert_false(rig.anchor.is_physics_interpolated(), "the weapon must be drawn where the rig puts it")
	assert_false(rig.view.is_physics_interpolated())
	assert_true(rig.model.get_parent() == rig.view, "the drawn weapon hangs under the view")


func test_the_drawn_weapon_is_in_the_drawn_hand_between_any_two_ticks() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	for slot: int in [4, 2, 0, 3]:
		await _setup(slot)
		var worst: float = 0.0
		var worst_at: String = ""
		for f: int in range(120):
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk if f < 70 else none, atk if f % 20 == 1 else none))
			await _tree.physics_frame
			if f == 25 or f == 90:
				_p.combat.rig.push_out(Vector3(0.05, 0.0, 0.08))
			for fraction: float in FRACTIONS:
				_p.combat.rig.blend_hands(fraction)
				var d: float = _apart()
				if d > worst:
					worst = d
					worst_at = "frame %d fraction %.2f" % [f, fraction]
		print("[P3V] weapon in hand %s: worst %.4f m %s" % [_p.combat.weapon.id, worst, worst_at])
		assert_true(worst <= TOL_M, "%s: the drawn weapon is %.3f m from the drawn hand (%s)" % [_p.combat.weapon.id, worst, worst_at])
		after_each()
		await _tree.physics_frame


## The rig not being ticked (a state that draws no weapon pose) must not leave the two sawing between the last two poses.
func test_a_rig_that_is_not_ticked_holds_still() -> void:
	await _setup(4)
	var rig: FpRig = _p.combat.rig
	var at: Vector3 = Vector3.ZERO
	_p.set_physics_process(false)
	for i: int in range(4):
		await _tree.physics_frame
	for fraction: float in FRACTIONS:
		rig.blend_hands(fraction)
		var now: Vector3 = (rig.anchor.transform * rig.view.transform).origin
		if fraction > 0.0:
			assert_true(now.distance_to(at) < 0.0001, "the weapon moves with the render fraction while nothing ticks it")
		at = now
