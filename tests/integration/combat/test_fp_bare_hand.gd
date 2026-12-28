extends TestCase
## With no weapon drawn the lantern is still in a hand: the left arm holds it as it does beside the sword, lit, lowered, dark and raised, walking and sprinting;
## the right arm is not shown. With nothing to hold either, no arms are shown.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const SWORD_SLOT: int = 4
const SAME_M: float = 0.005          # the fist against the lantern, bare and beside the sword

var _root: Node
var _tree: SceneTree
var _arena: CombatArena
var _p: Player


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _setup(armed: bool) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	if armed:
		_p = _arena.spawn()
		_p.combat.equip_slot(SWORD_SLOT)
	else:                        # a player that never had a weapon
		_p = (load(CombatArena.PLAYER_SCENE) as PackedScene).instantiate() as Player
		_arena.add_child(_p)
		_p.global_position = (_arena.get_node("PlayerSpawn") as Marker3D).global_position
	_p.set_look(0.0, 0.0)
	await _run(60)
	_p.combat.rig.interpolate_bones = false


func _run(frames: int, cmd: PlayerCommand = null) -> void:
	for i: int in range(frames):
		_p.feed(cmd if cmd != null else PlayerCommand.new())
		await _tree.physics_frame


## Where the left hand bone is, seen from the lantern.
func _fist() -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	var hand: Transform3D = arms.skeleton.global_transform * arms.sides[&"l"].hand_tf
	return _p.lantern.global_transform.affine_inverse() * hand.origin


func _check_bare(tag: String, expect: Vector3) -> void:
	var rig: FpRig = _p.combat.rig
	assert_true(rig.visible, "%s: the arm is shown" % tag)
	assert_eq(FpSeen.count(_p, &"r"), 0, "%s: no right hand" % tag)
	var up: Vector3 = rig.arms.skeleton.global_transform.basis.inverse() * rig.arms.global_transform.basis.y
	if FpSeen.count(_p, &"l") > 0:
		assert_eq(FpWrist.problem(FpWrist.measure(rig.arms.sides[&"l"], up.normalized())), "", "%s: the wrist" % tag)
	if expect != Vector3.ZERO:
		assert_true(_fist().distance_to(expect) < SAME_M, "%s: the fist is on the bail as beside the sword (%.4f m off)" % [tag, _fist().distance_to(expect)])


func test_the_lantern_is_held_with_no_weapon() -> void:
	await _setup(true)
	var expect: Vector3 = _fist()
	_p.combat.set_loadout([])
	await _run(30)
	_check_bare("standing", expect)
	assert_true(FpSeen.count(_p, &"l") > 0, "the hand with the lit lantern is seen")
	var forward: Array[StringName] = []
	var sprint: Array[StringName] = [InputActions.SPRINT]
	for f: int in range(40):
		await _run(1, PlayerCommand.make(Vector2(0.0, -1.0), forward, forward))
		if f % 4 == 0:
			_check_bare("walking", expect)
	for f: int in range(40):
		await _run(1, PlayerCommand.make(Vector2(0.0, -1.0), sprint, forward))
		if f % 4 == 0:
			_check_bare("sprinting", expect)
	await _run(30)
	_p.set_lantern_lit(false)
	for f: int in range(40):
		await _run(1)
		_check_bare("lowering", Vector3.ZERO)        # the fist turns about the bar as the lantern goes down
	_p.set_lantern_lit(true)
	for f: int in range(40):
		await _run(1)
		_check_bare("raising", Vector3.ZERO)
	_check_bare("raised again", expect)
	# drawn, put away and drawn again
	_p.combat.set_loadout(CombatArena.loadout(), SWORD_SLOT)
	await _run(40)
	assert_true(FpSeen.count(_p, &"r") > 0, "the right hand is back with the sword")
	assert_true(FpSeen.count(_p, &"l") > 0, "and the left holds the lantern")
	assert_true(_fist().distance_to(expect) < SAME_M, "beside the sword again")
	_p.combat.set_loadout([])
	await _run(30)
	_check_bare("put away", expect)


func test_a_player_who_never_had_a_weapon_holds_the_lantern() -> void:
	await _setup(false)
	assert_true(_p.combat.rig != null, "the rig is there")
	_check_bare("never armed", Vector3.ZERO)
	assert_true(FpSeen.count(_p, &"l") > 0, "the hand is seen")


func test_no_arms_with_nothing_to_hold() -> void:
	await _setup(false)
	assert_true(_p.off_hand.select(OffHand.Kind.NONE), "nothing in the left hand")
	await _run(10)
	assert_true(not _p.combat.rig.visible, "no arms")
	assert_true(_p.off_hand.select(OffHand.Kind.LANTERN), "the lantern again")
	await _run(10)
	_check_bare("taken up again", Vector3.ZERO)


## Shield, ward and torch: with no weapon the arm stands as it does beside the sword (how those items are gripped is not judged here).
func test_shield_ward_and_torch_follow_the_same_rule() -> void:
	await _setup(true)
	for k: OffHand.Kind in [OffHand.Kind.SHIELD, OffHand.Kind.WARD, OffHand.Kind.TORCH]:
		_p.combat.set_loadout(CombatArena.loadout(), SWORD_SLOT)
		_p.off_hand.grant(k)
		assert_true(_p.off_hand.select(k), "%d in the left hand" % k)
		await _run(60)
		var beside: Vector3 = _wrist_beside_weapon()
		_p.combat.set_loadout([])
		await _run(60)
		assert_true(_p.combat.rig.visible, "item %d: the arm is shown" % k)
		assert_eq(FpSeen.count(_p, &"r"), 0, "item %d: no right hand" % k)
		assert_true(FpSeen.count(_p, &"l") > 0, "item %d: the hand is seen" % k)
		var bare: Vector3 = _wrist_beside_weapon()
		assert_true(bare.distance_to(beside) < 3.0 * SAME_M, "item %d: the wrist is where it is beside the sword (%.4f m off)" % [k, bare.distance_to(beside)])


## The left wrist in camera space.
func _wrist_beside_weapon() -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	return _p.camera.global_transform.affine_inverse() * (arms.skeleton.global_transform * arms.sides[&"l"].hand_tf.origin)


## Lowering and raising, tick by tick as the game runs it: the fist stays at the bail and goes down and up with the lantern, bare as beside the sword.
func test_the_bare_fist_goes_down_and_up_with_the_lantern_as_beside_the_sword() -> void:
	await _setup(true)
	_p.combat.rig.interpolate_bones = true
	var beside: Array[Vector3] = await _lower_and_raise()
	_p.combat.set_loadout([])
	await _run(60)
	var bare: Array[Vector3] = await _lower_and_raise()
	var worst_gap: float = 0.0
	var worst_hand: float = 0.0
	for i: int in range(beside.size()):
		worst_gap = maxf(worst_gap, absf(bare[i].x - beside[i].x))
		worst_hand = maxf(worst_hand, absf(bare[i].y - beside[i].y))
	print("[BARE] beside: fist-to-bail %.4f..%.4f, hand y %.3f..%.3f; bare differs by %.4f m and %.4f m" % [_low(beside, 0), _high(beside, 0),
			_low(beside, 1), _high(beside, 1), worst_gap, worst_hand])
	assert_true(worst_gap < SAME_M, "fist to bail on every tick as beside the sword (%.4f m off)" % worst_gap)
	assert_true(worst_hand < SAME_M, "the hand's height on every tick as beside the sword (%.4f m off)" % worst_hand)
	assert_true(_high(bare, 1) - _low(bare, 1) > 0.15, "the hand sinks with the lantern")
	assert_eq(FpSeen.count(_p, &"l"), 0, "with the lantern down and dark nothing of the arm is seen")


## Per tick: (fist to bail in metres, the hand's height in camera space, 0).
func _lower_and_raise() -> Array[Vector3]:
	var out: Array[Vector3] = []
	_p.set_lantern_lit(true)
	await _run(60)
	for lit: bool in [false, true]:
		_p.set_lantern_lit(lit)
		for f: int in range(45):
			await _run(1)
			var arms: FpArms = _p.combat.rig.arms
			var hand: Vector3 = arms.skeleton.global_transform * arms.sides[&"l"].hand_tf.origin
			var bail: Vector3 = _p.lantern.global_transform * Vector3(0.0, PlayerLantern.BAIL_TOP, 0.0)
			out.append(Vector3(hand.distance_to(bail), (_p.camera.global_transform.affine_inverse() * hand).y, 0.0))
	_p.set_lantern_lit(false)
	await _run(60)
	return out


func _low(rows: Array[Vector3], axis: int) -> float:
	var out: float = INF
	for r: Vector3 in rows:
		out = minf(out, r[axis])
	return out


func _high(rows: Array[Vector3], axis: int) -> float:
	var out: float = -INF
	for r: Vector3 in rows:
		out = maxf(out, r[axis])
	return out


## The weapons taken away in the middle of a one-handed blow: the blow ends, and nothing of it stays on the rig to hold the lantern dipped.
func test_weapons_taken_away_during_a_blow_leave_nothing_of_it() -> void:
	await _setup(true)
	var at_rest: Vector3 = _fist()
	_p.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.ATTACK]))
	await _tree.physics_frame
	for i: int in range(60):
		if _p.combat.rig.dip_on and _p.combat.phase == PlayerCombat.Phase.ACTIVE:
			break
		await _run(1)
	assert_true(_p.combat.rig.dip_on, "a one-handed blow is being struck")
	_p.combat.set_loadout([])
	var rig: FpRig = _p.combat.rig
	assert_false(rig.dip_on, "the dip is off")
	assert_false(rig.blow_on, "no blow runs")
	assert_eq(rig.hit_shift, Vector3.ZERO, "no shift")
	assert_eq(_p.combat.phase, PlayerCombat.Phase.NONE, "no move")
	assert_null(_p.combat.move)
	await _run(60)
	assert_true(_fist().distance_to(at_rest) < SAME_M, "the fist at the lantern (%.4f m off)" % _fist().distance_to(at_rest))
	assert_false(_p.combat.is_busy(), "the player is free again")


## In the night the arms' own faint light is as warm as it was approved; by day it is a grey just as bright (the grade kept its warmth on the
## side of a hand that is turned away from the sky: orange streaks with no flame near), in the player's rig too.
func test_the_arms_own_light_is_grey_by_day() -> void:
	var warm: Color = CombatFeel.new().arms_fill_color
	for hour: float in [19.0, 23.0, 2.0, 5.0]:
		assert_true(FpRig.fill_color(warm, hour).is_equal_approx(warm), "warm at %.0f" % hour)
	for hour: float in [7.5, 12.0, 17.5]:
		var c: Color = FpRig.fill_color(warm, hour)
		assert_true(is_equal_approx(c.r, c.g) and is_equal_approx(c.g, c.b), "grey at %.1f: %s" % [hour, c])
		assert_almost(MoodGrade._lum(c.srgb_to_linear()), MoodGrade._lum(warm.srgb_to_linear()), 0.002, "as bright at %.1f" % hour)
	await _setup(false)
	for at: Vector2 in [Vector2(12.0, 0.0), Vector2(23.0, warm.r - warm.b)]:
		Clock.set_hour(at.x)
		await _tree.physics_frame
		await _tree.physics_frame
		var now: Color = _p.combat.rig.arms_fill.light_color
		assert_almost(now.r - now.b, at.y, 0.002, "in the rig at %.0f" % at.x)
