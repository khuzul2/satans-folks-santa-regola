extends TestCase
## P3-T: the hands really close round each handle. Per weapon, at the carried pose (and sampled through a swing for the sword and the club): the four fingertips end within
## a finger's width of the handle's surface, the index, middle and ring fingers on the side away from the palm; no finger segment's middle is inside the handle; no vertex of the hand's
## skin (CPU-skinned from the bones) is inside the handle. The handle is the cylinder WeaponDef.grip describes (radius from the forged model's grip), its axis through the grip marker.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const FINGERS: Array[String] = ["index", "middle", "ring", "pinky"]
const R: Dictionary[StringName, float] = {&"wpn_knife": 0.0150, &"wpn_pitchfork": 0.0195, &"wpn_club": 0.0260, &"wpn_handaxe": 0.0165, &"wpn_sword": 0.0188,
	&"wpn_bow": 0.0215, &"wpn_crossbow": 0.03, &"wpn_throwing_knife": 0.0115}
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
	var sk: Skeleton3D = _p.combat.rig.arms.skeleton
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("%s_%s" % [n, String(side)])).origin


func _measure(label: String) -> String:
	var rig: FpRig = _p.combat.rig
	var id: StringName = _p.combat.weapon.id
	var ax: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	if id == &"wpn_crossbow":
		ax = -rig.anchor.global_transform.basis.z.normalized()
	var o: Vector3 = rig.anchor.global_position
	var a: FpArms.ArmSide = rig.arms.sides[&"r"]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	var turn: Basis = hand.basis.orthonormalized() * a.rest_hand.basis.orthonormalized().inverse()
	var pd: Vector3 = sk.global_transform.basis.orthonormalized() * (turn * a.hand_frame_rest.y) * a.palm_sign
	pd = (pd - ax * pd.dot(ax)).normalized()
	var sd: Vector3 = ax.cross(pd)
	var line: String = "%s %s fit=%s" % [id, label, str(a.fit)]
	var names: Array[String] = []
	for f: String in FINGERS:
		var pts: Array[Vector3] = [_bw(&"r", f + "_01"), _bw(&"r", f + "_02"), _bw(&"r", f + "_03"), _bw(&"r", f + "_04_leaf")]
		var tip: Vector3 = pts[3] - o
		var tp: Vector3 = tip - ax * tip.dot(ax)
		var ang: float = rad_to_deg(atan2(tp.dot(sd), tp.dot(pd)))
		var mind: float = 9.0
		for i: int in range(1, 4):
			var m: Vector3 = (pts[i] + pts[i - 1]) * 0.5 - o
			mind = minf(mind, (m - ax * m.dot(ax)).length())
		var j2: Vector3 = pts[1] - o
		var j3: Vector3 = pts[2] - o
		line += "\n   %-6s tip d=%.4f ang=%4.0f  min mid d=%.4f  j2 %.4f j3 %.4f" % [f, tp.length(), ang, mind, (j2 - ax * j2.dot(ax)).length(), (j3 - ax * j3.dot(ax)).length()]
	var th: Array[Vector3] = [_bw(&"r", "thumb_02"), _bw(&"r", "thumb_03"), _bw(&"r", "thumb_04_leaf")]
	for i: int in range(3):
		var t: Vector3 = th[i] - o
		var tp: Vector3 = t - ax * t.dot(ax)
		line += "\n   thumb%d d=%.4f ang=%4.0f al=%+.3f" % [i + 2, tp.length(), rad_to_deg(atan2(tp.dot(sd), tp.dot(pd))), t.dot(ax)]
	return line


func skin_info(mi: MeshInstance3D) -> String:
	return "binds %d skel_path %s" % [mi.skin.get_bind_count() if mi.skin != null else -1, str(mi.skeleton)]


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


## Per group: the least distance of a vertex from the handle axis, within `half` of the grip, and the angle (from the palm direction) it is at.
func _skin_report(radius: float) -> String:
	var rig: FpRig = _p.combat.rig
	var id: StringName = _p.combat.weapon.id
	var ax: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	if id == &"wpn_crossbow":
		ax = -rig.anchor.global_transform.basis.z.normalized()
	var o: Vector3 = rig.anchor.global_position
	var a: FpArms.ArmSide = rig.arms.sides[&"r"]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	var turn: Basis = hand.basis.orthonormalized() * a.rest_hand.basis.orthonormalized().inverse()
	var pd: Vector3 = sk.global_transform.basis.orthonormalized() * (turn * a.hand_frame_rest.y) * a.palm_sign
	pd = (pd - ax * pd.dot(ax)).normalized()
	var sd: Vector3 = ax.cross(pd)
	var sr: Array = _skin("r")
	var pos: PackedVector3Array = sr[0]
	var grp: PackedInt32Array = sr[1]
	var mind: Array[float] = [9.0, 9.0, 9.0, 9.0, 9.0, 9.0]
	var inside: Array[int] = [0, 0, 0, 0, 0, 0]
	var angs: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i: int in range(pos.size()):
		var q: Vector3 = pos[i] - o
		var al: float = q.dot(ax)
		if absf(al) > 0.045:
			continue
		var pr: Vector3 = q - ax * al
		var d: float = pr.length()
		if d < radius * 0.95:
			inside[grp[i]] += 1
		if d < mind[grp[i]]:
			mind[grp[i]] = d
			angs[grp[i]] = rad_to_deg(atan2(pr.dot(sd), pr.dot(pd)))
	var t3: Vector3 = _bw(&"r", "thumb_03")
	var tp: Vector3 = t3.lerp(_bw(&"r", "thumb_04_leaf"), 0.69) - o
	var tpp: Vector3 = tp - ax * tp.dot(ax)
	var thumb_pad: String = "thumbpad d=%.4f@%.0f al=%+.3f" % [tpp.length(), rad_to_deg(atan2(tpp.dot(sd), tpp.dot(pd))), tp.dot(ax)]
	var names: Array[String] = ["hand", "index", "middle", "ring", "pinky", "thumb"]
	var line: String = "   skin R=%.4f: " % radius
	line += thumb_pad + " | "
	for g: int in range(6):
		line += "%s d=%.4f@%.0f in=%d | " % [names[g], mind[g], angs[g], inside[g]]
	return line


## Numbers of the closed hand against the handle: [score, text]. Lower is better.
func _score(radius: float) -> Array:
	var rig: FpRig = _p.combat.rig
	var id: StringName = _p.combat.weapon.id
	var ax: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	if id == &"wpn_crossbow":
		ax = -rig.anchor.global_transform.basis.z.normalized()
	var o: Vector3 = rig.anchor.global_position
	var a: FpArms.ArmSide = rig.arms.sides[&"r"]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	var turn: Basis = hand.basis.orthonormalized() * a.rest_hand.basis.orthonormalized().inverse()
	var pd: Vector3 = sk.global_transform.basis.orthonormalized() * (turn * a.hand_frame_rest.y) * a.palm_sign
	pd = (pd - ax * pd.dot(ax)).normalized()
	var sd: Vector3 = ax.cross(pd)
	var sr: Array = _skin("r")
	var pos: PackedVector3Array = sr[0]
	var grp: PackedInt32Array = sr[1]
	var mind: Array[float] = [9.0, 9.0, 9.0, 9.0, 9.0, 9.0]
	var inside: Array[int] = [0, 0, 0, 0, 0, 0]
	var angs: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i: int in range(pos.size()):
		var q: Vector3 = pos[i] - o
		var al: float = q.dot(ax)
		if absf(al) > 0.045:
			continue
		var pr: Vector3 = q - ax * al
		var d: float = pr.length()
		if d < radius - 0.002:
			inside[grp[i]] += 1
		if d < mind[grp[i]]:
			mind[grp[i]] = d
			angs[grp[i]] = rad_to_deg(atan2(pr.dot(sd), pr.dot(pd)))
	var score: float = 0.0
	for g: int in range(5):
		score += maxf(0.0, radius - 0.001 - mind[g]) * 60.0 + float(inside[g]) * 0.03
		if g >= 1:
			score += maxf(0.0, mind[g] - (radius + 0.006)) * 20.0
	score += maxf(0.0, mind[0] - (radius + 0.004)) * 30.0
	score += maxf(0.0, 105.0 - absf(angs[1])) * 0.02 + maxf(0.0, 105.0 - absf(angs[2])) * 0.02 + maxf(0.0, 80.0 - absf(angs[3])) * 0.01
	var text: String = "hand %.4f@%.0f idx %.4f@%.0f mid %.4f@%.0f ring %.4f@%.0f pnk %.4f@%.0f thb %.4f@%.0f in=%s" % [mind[0], angs[0], mind[1], angs[1], mind[2], angs[2], mind[3], angs[3], mind[4], angs[4], mind[5], angs[5], str(inside)]
	return [score, text]


const WEAPON_IDS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword", &"wpn_bow", &"wpn_crossbow", &"wpn_throwing_knife"]
const TIP_NEAR_M: float = 0.004      # the pad of a fingertip may be this far inside the handle's nominal surface (skin gives a little)
const TIP_FAR_M: float = 0.018       # ... and this far outside it
const MID_INSIDE_M: float = 0.003     # no segment middle nearer the axis than the radius minus this
const SKIN_INSIDE_M: float = 0.004    # no skin vertex nearer the axis than the radius minus this


## Finger pad: where the end of a finger touches (the artist's _04_leaf bone stands past the end of the skin: FpArms.FINGER_PAD).
func _pad(side: StringName, finger: String) -> Vector3:
	var sk: Skeleton3D = _p.combat.rig.arms.skeleton
	var last: Vector3 = _bw(side, finger + "_03")
	return last.lerp(_bw(side, finger + "_04_leaf"), FpArms.FINGER_PAD)


## Measures the main hand against the handle: returns failure texts (empty when the grip passes) and the numbers.
func _grip_problems(slack: float) -> Array[String]:
	var rig: FpRig = _p.combat.rig
	var w: WeaponDef = _p.combat.weapon
	var out: Array[String] = []
	if w.grip.size() < GripSpec.STRIDE:
		out.append("%s has no WeaponDef.grip" % w.id)
		return out
	var radius: float = w.grip[0]
	var ax: Vector3 = rig.anchor.global_transform.basis.y.normalized()
	if w.id == &"wpn_crossbow":
		ax = -rig.anchor.global_transform.basis.z.normalized()
	var o: Vector3 = rig.anchor.global_position
	var a: FpArms.ArmSide = rig.arms.sides[&"r"]
	var sk: Skeleton3D = rig.arms.skeleton
	var hand: Transform3D = sk.get_bone_global_pose(a.hand)
	var turn: Basis = hand.basis.orthonormalized() * a.rest_hand.basis.orthonormalized().inverse()
	var pd: Vector3 = sk.global_transform.basis.orthonormalized() * (turn * a.hand_frame_rest.y) * a.palm_sign
	pd = (pd - ax * pd.dot(ax)).normalized()
	var sd: Vector3 = ax.cross(pd)
	var names: Array[String] = ["index", "middle", "ring", "pinky"]
	for fi: int in range(4):
		var f: String = names[fi]
		var pts: Array[Vector3] = [_bw(&"r", f + "_01"), _bw(&"r", f + "_02"), _bw(&"r", f + "_03"), _pad(&"r", f)]
		var tip: Vector3 = pts[3] - o
		var tp: Vector3 = tip - ax * tip.dot(ax)
		var ang: float = absf(rad_to_deg(atan2(tp.dot(sd), tp.dot(pd))))
		if tp.length() < radius - TIP_NEAR_M - slack or tp.length() > radius + TIP_FAR_M + slack:
			out.append("%s %s tip is %.4f m from the axis (handle radius %.4f)" % [w.id, f, tp.length(), radius])
		if fi < 3 and ang < 90.0 - slack * 400.0:
			out.append("%s %s tip is on the palm side (%.0f degrees from the palm direction)" % [w.id, f, ang])
		for si: int in range(1, 4):
			var m: Vector3 = (pts[si] + pts[si - 1]) * 0.5 - o
			var md: float = (m - ax * m.dot(ax)).length()
			if md < radius - MID_INSIDE_M - slack:
				out.append("%s %s segment %d middle is inside the handle (%.4f m from the axis, radius %.4f)" % [w.id, f, si, md, radius])
	var sr: Array = _skin("r")
	var pos: PackedVector3Array = sr[0]
	var inside: int = 0
	var deepest: float = 0.0
	for i: int in range(pos.size()):
		var q: Vector3 = pos[i] - o
		var al: float = q.dot(ax)
		if absf(al) > 0.045:
			continue
		var d: float = (q - ax * al).length()
		if d < radius - SKIN_INSIDE_M - slack:
			inside += 1
			deepest = maxf(deepest, radius - d)
	if inside > 0:
		out.append("%s: %d skin vertices are inside the handle, the deepest %.4f m" % [w.id, inside, deepest])
	return out


func test_every_weapon_is_gripped_at_the_carried_pose() -> void:
	for slot: int in range(WEAPON_IDS.size()):
		await _setup(slot)
		var problems: Array[String] = _grip_problems(0.0)
		for pr: String in problems:
			fail("carried pose: " + pr)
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
			_p.feed(PlayerCommand.make(Vector2.ZERO, atk, atk if f < 2 or f > 40 else none))
			await _tree.physics_frame
			if f % 6 == 0:
				for pr: String in _grip_problems(0.006):
					if worst.size() < 3:
						worst.append("frame %d: %s" % [f, pr])
		for pr: String in worst:
			fail("swing: " + pr)
		after_each()
		await _tree.physics_frame


