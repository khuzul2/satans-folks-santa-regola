extends TestCase
## P3-V: how the melee weapons are held in the carried pose, read from the HAND BONES only (the grip frame turns about the handle with the weapon's head, it says
## nothing about the hand). The user approved the sword and club renders on 2026-12-22: a right hand in a natural hammer grip, the thumb towards the head, the back
## of the hand to the camera's right (the palm side is what the eye sees). All one-handed weapons hold with that same hand. The two hands of the pitchfork are
## bound by their own approved pose.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]
const MIN_FACING: float = 0.5                    # one-handed: back of the hand towards camera-right (measured 0.86)
## The rotation of the right hand bone in camera space in the carried sword pose the user approved on 2026-12-22. A constant on purpose: a test that read the data
## file would follow any change to it.
const APPROVED_HAND: Quaternion = Quaternion(0.643668, 0.590028, 0.017363, -0.487090)
const APPROVED_WITHIN_DEG: float = 15.0
## The pitchfork, from its approved carried pose: the right hand's back is up (measured 0.83, margin 0.33), the left hand's back is down (measured 0.80, margin 0.30).
const PITCHFORK_MIN: float = 0.5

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
	_p.combat.rig.interpolate_bones = false
	for i: int in range(60):
		await _tree.physics_frame


## Out of the back of the hand: the wrist and the knuckles of the index and little fingers (the fingers curl away from it).
func _back_of_hand(side: StringName) -> Vector3:
	var wrist: Vector3 = _bone_at("hand_" + String(side))
	var index: Vector3 = _bone_at("index_01_" + String(side))
	var little: Vector3 = _bone_at("pinky_01_" + String(side))
	var out: Vector3 = (little - wrist).cross(index - wrist)
	return (out if side == &"r" else -out).normalized()


func _bone_at(bone: String) -> Vector3:
	var sk: Skeleton3D = _p.combat.rig.arms.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone)).origin


func _hand_rotation(side: StringName) -> Quaternion:
	var sk: Skeleton3D = _p.combat.rig.arms.skeleton
	var world: Basis = (sk.global_transform * sk.get_bone_global_pose(_p.combat.rig.arms.sides[side].hand)).basis
	return (_p.camera.global_basis.inverse() * world).orthonormalized().get_rotation_quaternion()


## What is wrong with the way hand `side` holds the weapon in the hands now; "" when nothing is.
func _wrong(side: StringName) -> String:
	var id: StringName = _p.combat.weapon.id
	var arms: FpArms = _p.combat.rig.arms
	var head: Vector3 = _p.combat.rig.anchor.global_transform.basis.y.normalized()   # pommel to head
	var thumb: float = (arms.pad_world(side, "thumb") - arms.pad_world(side, "pinky")).dot(head)
	var back: Vector3 = _p.camera.global_basis.inverse() * _back_of_hand(side)
	var out: PackedStringArray = PackedStringArray()
	if thumb <= 0.0:
		out.append("the thumb is not towards the head (%.3f m)" % thumb)
	if id == &"wpn_pitchfork":
		var way: float = back.y if side == &"r" else -back.y
		if way <= PITCHFORK_MIN:
			out.append("the back of the hand faces %s by %.2f (needs > %.2f)" % ["up" if side == &"r" else "down", way, PITCHFORK_MIN])
	else:
		if back.x <= MIN_FACING:
			out.append("the back of the hand faces camera-right by %.2f (needs > %.2f)" % [back.x, MIN_FACING])
		var off: float = rad_to_deg(_hand_rotation(side).angle_to(APPROVED_HAND))
		if off > APPROVED_WITHIN_DEG:
			out.append("the hand is %.0f degrees from the approved one (at most %.0f)" % [off, APPROVED_WITHIN_DEG])
	print("[P3V] grip %s %s: thumb over little %.3f back(cam) %s hand %s" % [id, side, thumb, back, _hand_rotation(side)])
	return "; ".join(out)


func _hands() -> Array[StringName]:
	var out: Array[StringName] = [FpRig.DEFAULT_HAND]
	if _p.combat.weapon.hands >= 2:
		out.append(FpRig.OFF_HAND)
	return out


func test_the_carried_grip_is_the_approved_one() -> void:
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		for s: StringName in _hands():
			var wrong: String = _wrong(s)
			assert_eq(wrong, "", "%s %s" % [_p.combat.weapon.id, s])
		after_each()
		await _tree.physics_frame


## The measures see a wrong grip: the hand end for end on the handle (the icepick grip), turned half way round it, and turned 60 degrees round it.
func test_a_wrong_grip_is_caught() -> void:
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		var arms: FpArms = _p.combat.rig.arms
		for s: StringName in _hands():
			var grip: Transform3D = arms.skeleton.global_transform * arms.sides[s].grip_skel
			var elbow: Vector3 = _p.combat.rig.global_transform.basis * _p.combat.rig.rest_pole(s != FpRig.DEFAULT_HAND)
			var haft: Vector3 = grip.basis.y.normalized()
			var cases: Dictionary[String, Basis] = {"end for end": Basis(_back_of_hand(s), PI), "half way round the haft": Basis(haft, PI),
				"60 degrees round the haft": Basis(haft, deg_to_rad(60.0))}
			for name: String in cases:
				arms.aim_frame(s, Transform3D(cases[name] * grip.basis, grip.origin), elbow)
				assert_true(_wrong(s) != "", "%s %s: a hand turned %s is caught" % [id, s, name])
				arms.aim_frame(s, grip, elbow)
		after_each()
		await _tree.physics_frame
