extends TestCase
## M2-W: the hand closes round the handle at every frame of every melee move (light, heavy, guard, parry, riposte, shove) of the
## five melee weapons: the fingertips of the weapon hand (and of the off hand on the two-handed pitchfork) stay within 3 cm of
## the handle axis.

const DT: float = 1.0 / 60.0
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MAX_TIP_M: float = 0.03
const HANDLE_HALF_M: float = 0.05
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]

const NONE: Array[StringName] = []

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _worst: float = 0.0
var _worst_where: String = ""


func _setup(slot: int) -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.85)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false         # the tick's own poses are measured here; the blend has its own test
	await _frames(45)
	_worst = 0.0


func after_each() -> void:
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## Furthest fingertip (index to pinky) of arm `s` from the handle axis through `grip` along `axis`, in world metres.
func _tip_gap(s: StringName, grip: Vector3, axis: Vector3) -> float:
	var arms: FpArms = _p.combat.rig.arms
	var a: FpArms.ArmSide = arms.sides[s]
	var sk: Skeleton3D = arms.skeleton
	var worst: float = 0.0
	for ci: int in range(a.thumb_chain):
		var chain: PackedInt32Array = a.chains[ci]
		var pose3: Transform3D = sk.get_bone_global_pose(chain[2])
		var rest3: Transform3D = sk.get_bone_global_rest(chain[2])
		var rest_dir: Vector3 = rest3.origin - sk.get_bone_global_rest(chain[1]).origin
		var along: Vector3 = (pose3.basis * rest3.basis.inverse()) * rest_dir.normalized()
		var tip: Vector3 = sk.global_transform * (pose3.origin + along * rest_dir.length() * 0.7)
		var rel: Vector3 = tip - grip
		var along_m: float = clampf(rel.dot(axis), -HANDLE_HALF_M, HANDLE_HALF_M)     # the fingers close on the handle, not on the air beside it
		var g: float = (rel - axis * along_m).length()
		worst = maxf(worst, g)
	return worst


func _sample(tag: String) -> void:
	var rig: FpRig = _p.combat.rig
	var axis: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	var main_axis: Vector3 = axis
	if _p.combat.weapon.id == &"wpn_crossbow":                              # P2-I: the right fist closes round the stock, which runs along the bolt
		main_axis = -rig.anchor.global_transform.basis.z.normalized()
	var gap: float = _tip_gap(FpRig.DEFAULT_HAND, rig.anchor.global_position, main_axis)
	if _p.combat.weapon.hands >= 2 and rig.grip_off != null and not _p.combat.weapon.move_ids.is_empty():   # a melee pole: both hands on one axis
		gap = maxf(gap, _tip_gap(FpRig.OFF_HAND, rig.anchor.global_transform * rig.off_grip_local(), axis))
	if _p.combat.weapon.id == &"wpn_crossbow" and rig.crank_w > 0.97:      # the left hand on the winding handle (its axle runs across the stock)
		gap = maxf(gap, _tip_gap(FpRig.OFF_HAND, rig.anchor.global_transform * rig.crank_hand_local, rig.anchor.global_transform.basis.x.normalized()))
	if gap > _worst:
		_worst = gap
		var al: FpArms.ArmSide = rig.arms.sides[FpRig.OFF_HAND]
		_worst_where = "%s (off hand gap %.3f clamped %s crank_w %.2f)" % [tag, al.grip_gap, str(al.clamped), rig.crank_w]


func _run(frames: int, tag: String, held: Array[StringName]) -> void:
	for i: int in range(frames):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held if i < 2 else NONE))
		await _frames(1)
		_sample("%s@%d" % [tag, i])


func _strike_player() -> void:
	var info: HitInfo = HitInfo.new()
	info.attacker_id = &"grip_test"
	info.severity = 1
	info.point = _p.camera.global_position + _p.camera.global_transform.basis * Vector3(0.1, -0.15, -0.7)
	var result: HitResult = CombatRules.resolve(info, _p.defender_state(), _p.combat.rules)
	_p.apply_hit(info, result)


func _check(id: StringName) -> void:
	assert_true(_worst < MAX_TIP_M, "%s: fingertips %.3f m from the handle at %s" % [id, _worst, _worst_where])


func test_every_move_holds_the_handle() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var blk: Array[StringName] = [InputActions.BLOCK]
	var shv: Array[StringName] = [InputActions.SHOVE]
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		_sample("idle")
		await _run(40, "light", atk)
		await _frames(30)
		await _run(70, "heavy", atk)
		await _run(1, "release", NONE)
		await _frames(60)
		await _run(40, "guard", blk)
		await _frames(40)
		_p.feed(PlayerCommand.make(Vector2.ZERO, blk, blk))
		await _frames(2)
		_strike_player()
		await _run(30, "parry", blk)
		await _run(40, "riposte", atk)
		await _frames(50)
		await _run(30, "shove", shv)
		_check(id)
		after_each()
		await _frames(2)
	await _ranged_grips()


func _ranged_grips() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	for id: StringName in [&"wpn_crossbow", &"wpn_bow"]:
		await _setup(CombatArena.WEAPON_IDS.find(id))
		_sample("idle")
		await _run(90, "crank_or_draw", atk)
		await _run(30, "hold", NONE)
		_check(id)
		after_each()
		await _frames(2)


## P2-G: the pitched, chained attack of a real fight (a target 1.3 m away, the view tipped down at its chest, light presses chained
## four times, then a heavy): the palm stays on the haft within 1.5 cm, the arm never runs out of reach (the hand opened off the haft
## of the axe and the sword in the playtest), and the fingers still close round it.
func test_the_grip_holds_in_a_chained_attack_at_a_target_below_the_eyes() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		var rig: FpRig = _p.combat.rig
		var arm: FpArms.ArmSide = rig.arms.sides[FpRig.DEFAULT_HAND]
		var worst_gap: float = 0.0
		var worst_at: String = ""
		for press: int in range(4):
			_p.set_look(0.7 if press % 2 == 0 else -0.7, -0.3)         # the view snaps to the next target between presses
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
			for f: int in range(26):
				await _frames(1)
				_p.feed(PlayerCommand.new())
				_sample("chain%d@%d" % [press, f])
				if arm.grip_gap > worst_gap:
					worst_gap = arm.grip_gap
					worst_at = "chain%d@%d clamped %s" % [press, f, str(arm.clamped)]
		_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
		await _run(70, "heavy", atk)
		await _run(1, "release", NONE)
		for f: int in range(60):
			await _frames(1)
			_sample("heavy_recover@%d" % f)
			if arm.grip_gap > worst_gap:
				worst_gap = arm.grip_gap
				worst_at = "heavy_recover@%d" % f
		assert_true(worst_gap < 0.015, "%s: the palm is %.3f m off the haft at %s" % [id, worst_gap, worst_at])
		_check(id)
		after_each()
		await _frames(2)


## P2-G: between two physics ticks the engine draws the weapon part-way along its tick-to-tick path; the hand's bones are blended by the same
## fraction, so the palm stays on the haft at any point of a fast swing (without it the axe floated a hand's width off the hand).
## Where the hand's bones, as they stand now, hold the handle: the point FpArms.aim was asked for (a wrist, then the hand's own axes).
func _palm_from_bones(rig: FpRig) -> Vector3:
	var a: FpArms.ArmSide = rig.arms.sides[FpRig.DEFAULT_HAND]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	var turn: Basis = hand.basis.orthonormalized() * a.rest_hand.basis.orthonormalized().inverse()
	var x_d: Vector3 = turn * a.hand_frame_rest.x
	var p_d: Vector3 = turn * a.hand_frame_rest.y
	var hs: float = rig.feel.hand_scale
	return sk.global_transform * (hand.origin + x_d * rig.feel.palm_offset * hs - p_d * a.palm_sign * rig.feel.palm_depth * hs)


func test_the_hand_follows_the_interpolated_weapon_between_ticks() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var unblended_worst: float = 0.0
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		var rig: FpRig = _p.combat.rig
		var worst: float = 0.0
		var worst_at: String = ""
		for press: int in range(3):
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk))
			for f: int in range(24):
				await _frames(1)
				_p.feed(PlayerCommand.new())
				for frac: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
					rig.blend_hands(frac)
					var at: Vector3 = rig.grip_at(frac)
					var palm: Vector3 = _palm_from_bones(rig)
					var gap: float = palm.distance_to(at)
					if gap > worst:
						worst = gap
						worst_at = "press %d tick %d fraction %.2f" % [press, f, frac]
					rig.restore_tick_hands()                    # the hand as it was before the blend: where the tick left it
					unblended_worst = maxf(unblended_worst, _palm_from_bones(rig).distance_to(at))
				rig.restore_tick_hands()
		assert_true(worst < 0.035, "%s: the palm strays %.3f m from the interpolated haft at %s (unblended it would stray %.3f m)" % [id, worst, worst_at, unblended_worst])
		print("[P2G] grip %s blended worst %.3f unblended worst %.3f" % [id, worst, unblended_worst])
		after_each()
		await _frames(2)
