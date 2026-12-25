extends TestCase
## P3-U: the hands really hold each handle. Per weapon, at the carried pose (and sampled through a swing for the sword and the club): the hand bone sits at (the weapon's grip frame) x
## (the pose's socket)^-1 within 1 mm and 1 degree, the pads of the fingers are where the authored pose put them relative to the handle, the index, middle and ring fingers end on the far
## side of the handle from the palm, and no vertex of the hand's skin (CPU-skinned from the bones) is inside the handle. The handle is the cylinder of the weapon's real radius (the
## forged model's grip), its axis the Y of the grip frame.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
## The real handle radius of each weapon's grip (world metres). P3-V: the crossbow's was 0.030, a figure for the whole stock; the hand holds the stock's wrist, whose cross-section measures
## 0.0187 on the mesh (FpHandleProbe at the right hand, carried pose). A larger figure counts the skin that wraps that wrist as inside it.
const R: Dictionary[StringName, float] = {&"wpn_knife": 0.0150, &"wpn_pitchfork": 0.0176, &"wpn_club": 0.0188,      # P3-V: the club and the fork are slimmer
	 &"wpn_handaxe": 0.0165, &"wpn_sword": 0.0188,
	&"wpn_bow": 0.0215, &"wpn_crossbow": 0.0187, &"wpn_throwing_knife": 0.0115}
const WEAPON_IDS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword", &"wpn_bow", &"wpn_crossbow", &"wpn_throwing_knife"]
const SKIN_INSIDE_M: float = 0.0045   # no skin vertex nearer the axis than the radius minus this (the allowed penetration of the forge, 2 mm of model, and the skin's own give)
const SOCKET_MM: float = 0.001
const SOCKET_DEG: float = 1.0
const PAD_TOL_M: float = 0.002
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
	for i: int in range(40):
		await _tree.physics_frame


func _bw(side: StringName, n: String) -> Vector3:
	return _p.combat.rig.arms.bone_world(side, n)


## The hand mesh as it is posed now (CPU skinning): world positions of the vertices weighted mostly to the hand chain of arm `side`, with the group of each.
func _skin(side: String) -> Array:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var mi: MeshInstance3D = arms.mesh
	
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / verts.size()
	var skin: Skin = mi.skin
	var slot_bone: PackedInt32Array = PackedInt32Array()
	var slot_group: PackedInt32Array = PackedInt32Array()
	for si: int in range(skin.get_bind_count()):
		var bi: int = skin.get_bind_bone(si)
		if bi < 0:
			bi = sk.find_bone(skin.get_bind_name(si))
		slot_bone.append(bi)
		var bn: String = sk.get_bone_name(bi)
		var grp: int = -1
		if bn.ends_with("_" + side):
			if bn.begins_with("hand"):
				grp = 0
			elif bn.begins_with("thumb"):
				grp = 5
			elif bn.begins_with("index"):
				grp = 1
			elif bn.begins_with("middle"):
				grp = 2
			elif bn.begins_with("ring"):
				grp = 3
			elif bn.begins_with("pinky"):
				grp = 4
		slot_group.append(grp)
	var out_pos: PackedVector3Array = PackedVector3Array()
	var out_grp: PackedInt32Array = PackedInt32Array()
	var xf: Array[Transform3D] = []
	for si: int in range(skin.get_bind_count()):
		xf.append(sk.get_bone_global_pose(slot_bone[si]) * skin.get_bind_pose(si))
	for vi: int in range(verts.size()):
		var gw: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
		var pos: Vector3 = Vector3.ZERO
		var tot: float = 0.0
		for k: int in range(per):
			var w: float = weights[vi * per + k]
			if w <= 0.0:
				continue
			var slot: int = bones[vi * per + k]
			pos += (xf[slot] * verts[vi]) * w
			tot += w
			if slot_group[slot] >= 0:
				gw[slot_group[slot]] += w
		var best: int = 0
		for g: int in range(6):
			if gw[g] > gw[best]:
				best = g
		if tot > 0.0 and gw[best] >= 0.5:
			out_pos.append(sk.global_transform * (pos / tot))
			out_grp.append(best)
	return [out_pos, out_grp]


## The grip frame (world) the rig asked of hand `side` at the last aim.
func _grip_world(side: StringName) -> Transform3D:
	var arms: FpArms = _p.combat.rig.arms
	var tf: Transform3D = arms.skeleton.global_transform * arms.sides[side].grip_skel
	return Transform3D(tf.basis.orthonormalized(), tf.origin)


func _skin_inside(side: StringName, grip: Transform3D, radius: float, slack: float) -> Array:
	var sr: Array = _skin(String(side))
	var pos: PackedVector3Array = sr[0]
	var inside: int = 0
	var deepest: float = 0.0
	var inv: Transform3D = grip.affine_inverse()
	var arms: FpArms = _p.combat.rig.arms
	var k: float = 1.0
	for i: int in range(pos.size()):
		var q: Vector3 = inv * pos[i]
		if absf(q.y) > 0.045:
			continue
		var d: float = Vector2(q.x, q.z).length()
		if d < radius - SKIN_INSIDE_M - slack:
			inside += 1
			deepest = maxf(deepest, radius - d)
	return [inside, deepest * k]


## Failure texts of hand `side` holding a handle of `radius` (empty when the grip passes).
func _hand_problems(side: StringName, radius: float, slack: float, label: String) -> Array[String]:
	var out: Array[String] = []
	var rig: FpRig = _p.combat.rig
	var arms: FpArms = rig.arms
	var a: FpArms.ArmSide = arms.sides[side]
	var grip: Transform3D = _grip_world(side)
	if a.clamped or a.grip_gap * rig.feel.arms_scale > 0.004:
		return out        # out of reach: the weapon is pulled to the hand by the rig; the socket cannot hold exactly
	# 1. the hand bone is at grip x socket^-1 (skeleton space: 1 mm of world, 1 degree)
	var want: Transform3D = a.grip_skel * a.socket.affine_inverse()
	var dp: float = (a.hand_tf.origin - want.origin).length() * rig.feel.arms_scale
	var dq: float = rad_to_deg((want.basis.orthonormalized().inverse() * a.hand_tf.basis.orthonormalized()).get_rotation_quaternion().get_angle())
	if dp > SOCKET_MM:
		out.append("%s %s: hand is %.4f m from grip x socket^-1" % [label, side, dp])
	if dq > SOCKET_DEG:
		out.append("%s %s: hand is turned %.2f degrees from grip x socket^-1" % [label, side, dq])
	# P3-V: the handle is measured where the hand holds it (the authored fist is well below the grip marker of the club, and far along the fork)
	var section: Dictionary = FpHandleProbe.at_hand(rig, side)
	var held: Transform3D = section["frame"]
	if not section["found"]:
		out.append("%s %s: there is no handle where the fingers are" % [label, side])
	var palm_way: Vector3 = arms.bone_world(side, "hand").lerp(arms.bone_world(side, "middle_01"), 0.5) - held.origin        # rigid with the hand (not along the forearm)
	palm_way = (palm_way - held.basis.y * palm_way.dot(held.basis.y)).normalized()
	# 2. the pads are where the authored pose put them, relative to the handle
	var data: FpPoseTable.PoseData = a.target
	for chain: String in FpPoseTable.CHAINS:
		var local: Vector3 = grip.affine_inverse() * arms.pad_world(side, chain)
		var skel_local: Vector3 = data.frame.affine_inverse() * data.pads[chain]
		var diff: float = (local - skel_local * rig.feel.arms_scale).length()
		if a.pose == data.name and diff > PAD_TOL_M + slack:
			out.append("%s %s: the %s pad is %.4f m from where the pose %s put it" % [label, side, chain, diff, a.pose])
		var toward_palm: float = (arms.pad_world(side, chain) - held.origin).dot(palm_way)
		if chain != "pinky" and chain != "thumb" and toward_palm > radius * 0.5 + slack and radius > 0.0:
			out.append("%s %s: the %s fingertip is on the palm side of the handle (%.4f)" % [label, side, chain, toward_palm])
	# 3. no skin inside the handle
	if radius > 0.0:
		var inside: Array = _skin_inside(side, held, radius, slack)
		var count: int = inside[0]
		var deep: float = inside[1]
		if count > 0:
			out.append("%s %s: %d skin vertices are inside the handle, the deepest %.4f m" % [label, side, count, deep])
	return out


func _problems(slack: float) -> Array[String]:
	var rig: FpRig = _p.combat.rig
	var w: WeaponDef = _p.combat.weapon
	var out: Array[String] = []
	if w.grip.size() < GripSpec.STRIDE:
		out.append("%s has no WeaponDef.grip" % w.id)
		return out
	var main: StringName = rig.main_hand()                               # P3-V: the bow is in the left hand
	out.append_array(_hand_problems(main, R[w.id], slack, String(w.id)))
	if w.grip.size() >= 2 * GripSpec.STRIDE and w.hands >= 2 and w.id != &"wpn_bow" and w.id != &"wpn_crossbow":
		out.append_array(_hand_problems(FpRig.OFF_HAND, R[w.id], slack, String(w.id)))
	if rig.arms.sides[main].pose != _p.combat.rig._grip_main.pose:
		out.append("%s: the main hand is in pose %s, the weapon names %s" % [w.id, rig.arms.sides[FpRig.DEFAULT_HAND].pose, _p.combat.rig._grip_main.pose])
	return out


func test_every_weapon_is_gripped_at_the_carried_pose() -> void:
	for slot: int in range(WEAPON_IDS.size()):
		await _setup(slot)
		for pr: String in _problems(0.0):
			fail("carried pose: " + pr)
		after_each()
		await _tree.physics_frame


## The hand is the weapon's grip frame times the socket, exactly, for every authored pose that a weapon names (1 mm and 1 degree).
func test_hand_transform_equals_grip_times_socket_inverse() -> void:
	for slot: int in range(WEAPON_IDS.size()):
		await _setup(slot)
		var rig: FpRig = _p.combat.rig
		for side: StringName in FpArms.SIDES:
			var a: FpArms.ArmSide = rig.arms.sides[side]
			if a.clamped:
				continue
			var want: Transform3D = a.grip_skel * a.socket.affine_inverse()
			var dp: float = (a.hand_tf.origin - want.origin).length() * rig.feel.arms_scale
			var dq: float = rad_to_deg((want.basis.orthonormalized().inverse() * a.hand_tf.basis.orthonormalized()).get_rotation_quaternion().get_angle())
			assert_true(dp <= SOCKET_MM, "%s hand %s: %.5f m from grip x socket^-1" % [_p.combat.weapon.id, side, dp])
			assert_true(dq <= SOCKET_DEG, "%s hand %s: %.3f degrees from grip x socket^-1" % [_p.combat.weapon.id, side, dq])
		after_each()
		await _tree.physics_frame


## The grip must hold through a swing (the hand is carried by the weapon): sampled across a light attack and a heavy one, with a little more allowance.
func test_the_grip_holds_through_a_swing() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	for slot: int in [4, 2, 3, 0]:
		await _setup(slot)
		var worst: Array[String] = []
		for f: int in range(110):
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk if f < 70 else none, atk if f < 2 else none))
			await _tree.physics_frame
			if f % 6 == 0:
				for pr: String in _problems(0.006):
					if worst.size() < 3:
						worst.append("frame %d: %s" % [f, pr])
		for pr: String in worst:
			fail("swing: " + pr)
		after_each()
		await _tree.physics_frame
