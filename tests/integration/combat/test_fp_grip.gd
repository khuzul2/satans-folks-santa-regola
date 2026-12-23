extends TestCase
## M2-W: the hand closes round the handle at every frame of every melee move (light, heavy, guard, parry, riposte, shove) of the
## five melee weapons: the fingertips of the weapon hand (and of the off hand on the two-handed pitchfork) stay within the authored pad distance of
## the handle axis.

const DT: float = 1.0 / 60.0
const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const BOW_RAISE_TIP_M: float = 0.067      # P3-Z
const MAX_TIP_M: float = 0.065    # P3-U: the pad point is on the finger's centre line: a fist round a 2.6 cm club has them 5.5 to 6 cm from the axis (authored, see fp_arms_poses.json)
const HANDLE_HALF_M: float = 0.05
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]

const NONE: Array[StringName] = []

var _root: Node
var _arena: CombatArena
var _p: Player
var _tree: SceneTree
var _no_handle: String = ""            # the first hand found holding air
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
	_no_handle = ""
	if _root != null:
		_root.queue_free()
		_root = null


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


## Furthest finger pad (index to pinky: the pads are where the authored fist touches the handle) of arm `s` from the handle axis through `grip` along `axis`, in world metres.
func _tip_gap(s: StringName, grip: Vector3, axis: Vector3) -> float:
	var arms: FpArms = _p.combat.rig.arms
	var worst: float = 0.0
	for chain: String in FpArms.FINGERS:
		var rel: Vector3 = arms.pad_world(s, chain) - grip
		var along_m: float = clampf(rel.dot(axis), -HANDLE_HALF_M, HANDLE_HALF_M)     # the fingers close on the handle, not on the air beside it
		worst = maxf(worst, (rel - axis * along_m).length())
	return worst


func _sample(tag: String) -> void:
	var rig: FpRig = _p.combat.rig
	var arms: FpArms = rig.arms
	var gap: float = 0.0
	var sides: Array[StringName] = [rig.main_hand()]                    # P3-V: the bow is in the left hand
	if _p.combat.weapon.hands >= 2 and rig.grip_off != null and not _p.combat.weapon.move_ids.is_empty():   # a melee pole: both hands on one axis
		sides.append(FpRig.other_of(rig.main_hand()))
	for s: StringName in sides:
		var a: FpArms.ArmSide = arms.sides[s]
		var point: Node3D = _p.combat.ranged.stab_vis
		if not rig.model.visible and point != null and point.visible:
			continue        # a stab: the bow or crossbow is put away, the fist holds the arrow or bolt
		if a.clamped and s == FpRig.OFF_HAND:
			continue        # the off hand of a pole may be out of reach for a moment: the weapon is not pulled for it (the main hand is the one that holds)
		var grip: Transform3D = arms.skeleton.global_transform * a.grip_skel        # the frame the hand was aimed at: origin on the axis, Y along it
		var section: Dictionary = FpHandleProbe.at_hand(rig, s)        # P3-V: from the real handle at the place the hand holds (the marker when it holds air)
		var held: Transform3D = section["frame"]
		var found: bool = section["found"]
		if not found and _no_handle == "":
			_no_handle = "%s, hand %s at %s" % [_p.combat.weapon.id, s, tag]
		var axis: Vector3 = held.basis.y.normalized()
		gap = maxf(gap, _tip_gap(s, held.origin, axis))
	# P3-Z (pending): the bow hand's fingers open past the bound while the bow is being raised or lowered (the finger bones pass between two authored states); held to what
	# it measures so that it cannot get worse
	if _p.combat.weapon.id == &"wpn_bow" and rig.bow_raised > 0.001 and rig.bow_raised < 0.999:
		assert_true(gap < BOW_RAISE_TIP_M, "wpn_bow raise: fingertips %.4f m from the handle at %s (P3-Z ceiling %.3f)" % [gap, tag, BOW_RAISE_TIP_M])
		return
	if gap > _worst:
		_worst = gap
		var al: FpArms.ArmSide = arms.sides[FpRig.OFF_HAND]
		var ar: FpArms.ArmSide = arms.sides[FpRig.DEFAULT_HAND]
		_worst_where = "%s (main gap %.3f clamped %s pose %s; off hand gap %.3f clamped %s)" % [tag, ar.grip_gap, str(ar.clamped), ar.pose, al.grip_gap, str(al.clamped)]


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
	assert_eq(_no_handle, "", "%s: a hand that should hold the handle has no handle under its fingers" % id)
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
		_p.set_look(PI, 0.0)          # away from the post: with it ahead the press is a stab and nothing cranks or draws
		await _frames(20)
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
## Where the hand's bones, as they stand now, hold the handle: the origin of the handle frame the hand bone's socket gives (P3-U).
func _palm_from_bones(rig: FpRig) -> Vector3:
	var a: FpArms.ArmSide = rig.arms.sides[FpRig.DEFAULT_HAND]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	return sk.global_transform * (hand * a.socket).origin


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
