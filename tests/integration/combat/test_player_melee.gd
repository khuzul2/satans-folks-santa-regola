extends TestCase
## M2-03 and M2-04: the player's melee in the combat arena, driven by scripted commands: a blow connects within 250 ms
## of the press, a chain of three, a heavy on hold and release, the swing follows the movement keys, stamina and Soul are paid.

const DT: float = 1.0 / 60.0
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const FWD: Vector2 = Vector2(0.0, 1.0)

var _root: Node
var _arena: CombatArena
var _p: Player
var _post: TrainingPost
var _tree: SceneTree


func _setup(weapon_slot: int = 5, gap: float = 0.55) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	var packed: PackedScene = load(ARENA) as PackedScene
	_arena = packed.instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	_post = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = _post.global_position + Vector3(0.0, 0.05, 0.3 + gap)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(weapon_slot - 1)
	await _frames(40)


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _tap(move: Vector2 = Vector2.ZERO) -> void:
	_p.feed(PlayerCommand.make(move, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await _frames(1)
	_p.feed(PlayerCommand.make(move))


func _wait_for_hit(max_frames: int) -> int:
	var start: int = _post.hit_count
	for i: int in range(max_frames):
		if _post.hit_count > start:
			return i
		await _frames(1)
	return -1


func test_light_connects_within_250ms() -> void:
	for slot: int in range(1, 6):
		await _setup(slot)
		var before: int = _post.hit_count
		await _tap()
		var frames: int = await _wait_for_hit(30)
		var weapon_id: StringName = _p.combat.weapon.id
		assert_true(frames >= 0, "%s: no hit" % weapon_id)
		assert_true(_post.hit_count > before, "%s: no hit counted" % weapon_id)
		var secs: float = float(frames + 1) * DT
		print("[MELEE] %s first blow %.3f s" % [weapon_id, secs])
		assert_true(secs <= 0.25, "%s: first blow after %.3f s" % [weapon_id, secs])
		_root.queue_free()
		await _frames(2)


func test_chain_of_three_and_reset() -> void:
	await _setup(5)
	var ids: Array[StringName] = []
	_p.combat.move_started.connect(func(id: StringName) -> void: ids.append(id))
	await _tap()
	for k: int in range(2):
		# wait until the move of this step is the one running and in its recover, then press again
		for i: int in range(90):
			if ids.size() == k + 1 and _p.combat.phase == PlayerCombat.Phase.RECOVER:
				break
			await _frames(1)
		await _frames(6)
		await _tap()
	await _frames(90)
	assert_eq(ids, [&"mv_sword_light_1", &"mv_sword_light_2", &"mv_sword_light_3"] as Array[StringName], "chain order")
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "back to FREE after the chain")
	ids.clear()
	await _tap()
	await _frames(60)
	assert_eq(ids, [&"mv_sword_light_1"] as Array[StringName], "the chain starts over after a pause")


func test_heavy_on_hold_and_stamina() -> void:
	await _setup(3)   # club
	var s0: float = _p.stamina.value
	var light_cost: float = (Content.get_def(&"mv_club_light_1") as MoveDef).stamina     # P3-D: from the data, not a literal
	var heavy_cost: float = (Content.get_def(&"mv_club_heavy") as MoveDef).stamina
	var held: Array[StringName] = [InputActions.ATTACK]
	_p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
	await _frames(6)
	assert_almost(_p.stamina.value, s0 - light_cost, 0.5, "light cost is paid at the press")
	await _frames(40)   # past 0.5 s from the press: full charge
	assert_eq(_p.combat.move.id, &"mv_club_heavy", "held makes the heavy")
	assert_true(_p.stamina.value < s0 - heavy_cost + 1.0, "heavy cost on top: %.1f" % _p.stamina.value)
	await _frames(60)
	_p.feed(PlayerCommand.make(Vector2.ZERO))
	await _wait_for_hit(60)
	assert_true(_post.hit_count > 0, "the released heavy lands")
	assert_eq(_post.last_info.move_id, &"mv_club_heavy")
	assert_almost(_post.last_info.damage, 36.0, 0.001, "heavy damage of the club")
	assert_almost(_post.last_info.stagger, 90.0 * MeleeProfile.for_weapon(&"wpn_club").stagger_mult, 0.001, "club heavy stagger (90, the club profile's poise multiplier on it)")


func test_swing_follows_movement_keys() -> void:
	await _setup(5, 0.45)
	await _tap(Vector2(1.0, 0.0))
	assert_eq(_p.combat.dir, PlayerCombat.Dir.RIGHT)
	await _frames(70)
	await _tap(Vector2(-1.0, 0.0))
	assert_eq(_p.combat.dir, PlayerCombat.Dir.LEFT)
	await _frames(70)
	await _tap(Vector2(0.0, -1.0))
	assert_eq(_p.combat.dir, PlayerCombat.Dir.BACK)
	await _frames(70)
	await _tap(Vector2(0.0, 1.0))
	assert_eq(_p.combat.dir, PlayerCombat.Dir.FORWARD)


func test_winded_cannot_attack_and_number_keys_switch() -> void:
	await _setup(1)
	assert_eq(_p.combat.weapon.id, &"wpn_knife")
	var cmd: PlayerCommand = PlayerCommand.new()
	cmd.slot = 4
	_p.feed(cmd)
	await _frames(2)
	assert_eq(_p.combat.weapon.id, &"wpn_handaxe", "key 4 draws the handaxe")
	_p.spend_stamina(200.0)
	await _tap()
	await _frames(10)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE, "winded: no attack")
	assert_eq(_post.hit_count, 0)


func test_hit_feel_hooks() -> void:
	await _setup(5)
	var got: Array = []
	_p.hit_landed.connect(func(i: HitInfo, r: HitResult, pt: Vector3) -> void: got.append([i, r, pt]))
	await _tap()
	var f: int = await _wait_for_hit(30)
	assert_true(f >= 0)
	assert_eq(got.size(), 1, "hit_landed once per blow")
	assert_true(_p.combat.hit_stop_left > 0.0 or _p.combat.phase != PlayerCombat.Phase.NONE, "hit-stop runs")
	assert_true(not _p.combat.kick.is_still(), "camera kick")
	var joined: String = ",".join(_p.combat.cue_log)
	assert_true(joined.contains("swing_sword_light"), "swing cue " + joined)
	assert_true(joined.contains("hit_wood"), "hit cue " + joined)
	await _frames(1)
	var again: int = await _wait_for_hit(40)
	assert_true(again < 0 or _post.hit_count == 1, "one blow hits a target once")


func test_arms_never_stretch_and_hold_the_grip() -> void:
	for slot: int in [2, 5]:   # the two-handed pitchfork (left hand forward on the shaft) and the sword
		await _setup(slot)
		var arms: FpArms = _p.combat.rig.arms
		var worst_gap: float = 0.0
		var worst_len: float = 0.0
		var held: Array[StringName] = [InputActions.ATTACK]
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
		for i: int in range(150):
			if i == 1:
				_p.feed(PlayerCommand.make(Vector2.ZERO))
			await _frames(1)
			for s: StringName in FpArms.SIDES:
				var a: FpArms.ArmSide = arms.sides[s]
				var sk: Skeleton3D = arms.skeleton
				var up: float = (sk.get_bone_global_pose(a.lower).origin - sk.get_bone_global_pose(a.upper).origin).length()
				var lo: float = (sk.get_bone_global_pose(a.hand).origin - sk.get_bone_global_pose(a.lower).origin).length()
				worst_len = maxf(worst_len, maxf(absf(up - a.upper_len), absf(lo - a.lower_len)))
			worst_gap = maxf(worst_gap, arms.sides[FpRig.DEFAULT_HAND].grip_gap * arms.feel.arms_scale)   # the weapon hand (game-design.md 8.4: the right)
			if _p.combat.weapon.hands == 2:
				worst_gap = maxf(worst_gap, arms.sides[FpRig.OFF_HAND].grip_gap * arms.feel.arms_scale)
		assert_true(worst_len < 0.001, "%s: bone length changed by %.4f" % [_p.combat.weapon.id, worst_len])
		assert_true(worst_gap < 0.01, "%s: hand %.3f m off the grip" % [_p.combat.weapon.id, worst_gap])
		_root.queue_free()
		await _frames(2)
