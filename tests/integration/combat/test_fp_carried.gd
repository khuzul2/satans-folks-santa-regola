extends TestCase
## P3-V: the authored carried arms in the game: every weapon (both hands where authored), the lantern and the buckler.
##  1. every joint stands on the screen where the authored picture has it (assets/forged/fp_arms/fp_arms_carried.json `screen`), within 1.5% of the screen height;
##  2. no vertex of the arm or hand skin is inside any part of the weapon, at the carried pose and through a light, a heavy and a chain.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
## The weapons in CombatArena.WEAPON_IDS order; then the off-hand items, held with the sword.
const WEAPONS: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword", &"wpn_bow", &"wpn_crossbow", &"wpn_throwing_knife"]
const ITEMS: Array[StringName] = [&"off_lantern", &"shd_buckler"]
const SWORD_SLOT: int = 4
const SCREEN_TOL: float = 0.015          # of the screen height
const ASPECT: float = 16.0 / 9.0
const INSIDE_TOL_M: float = 0.001        # a vertex this deep under the weapon's surface is inside it (skinning in floats; the authored grips keep 0.4 mm outside)
const KNUCKLE_MAX_M: float = 0.045       # a finger's middle joint this far from the middle of a stave 3.3 cm thick is closed round it
const EVERY: int = 4
const FRAMES: Dictionary[String, int] = {"carried": 1, "light": 60, "heavy": 130, "chain": 140}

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
	_p.combat.rig.layers_on = false
	for i: int in range(50):
		await _tree.physics_frame


## Where a camera-space point shows, 0..1 from the top left: shaders/inc/viewmodel.gdshaderinc for a 16:9 picture.
func _screen(at: Vector3) -> Vector2:
	var feel: CombatFeel = _p.combat.rig.feel
	var tw: float = tan(deg_to_rad(_p.camera.fov * 0.5))
	var f: float = maxf(tw / tan(deg_to_rad(feel.vm_fov_deg * 0.5)), 1.0)
	var depth: float = feel.vm_ref_depth_m * (f - 1.0) - at.z
	var k: float = f * feel.vm_scale / (depth * tw)
	return Vector2(0.5 + 0.5 * at.x * k / ASPECT, 0.5 - 0.5 * at.y * k)


func _equip(id: StringName) -> void:
	await _setup(SWORD_SLOT if ITEMS.has(id) else WEAPONS.find(id))
	if id == &"shd_buckler":
		_p.off_hand.grant(OffHand.Kind.SHIELD)
		_p.off_hand.select(OffHand.Kind.SHIELD)
		for i: int in range(50):
			await _tree.physics_frame


## The torch, beside the sword.
func _take_torch() -> void:
	await _setup(SWORD_SLOT)
	_p.off_hand.grant(OffHand.Kind.TORCH)
	_p.off_hand.select(OffHand.Kind.TORCH)
	for i: int in range(80):
		await _tree.physics_frame


## What the hand of `data` holds: the weapon's grip frame, or the lantern's or buckler's node.
func _held(id: StringName) -> Node3D:
	if id == &"off_lantern":
		return _p.combat.rig.lantern
	if id == &"shd_buckler":
		return _p.combat.rig.off_item
	return _p.combat.rig.anchor


func _joint_world(id: StringName, side: StringName, joint: String) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	match joint:
		"elbow":
			return arms.bone_world(side, "lowerarm")
		"hand":
			return arms.bone_world(side, "hand")
		"weapon":
			return _held(id).global_position
	return arms.bone_world(side, joint)


func test_the_carried_arm_is_where_the_authored_picture_has_it() -> void:
	var ids: Array[StringName] = WEAPONS + ITEMS
	for id: StringName in ids:
		await _equip(id)
		var data: FpPoseTable.CarriedData = FpPoseTable.carried(id)
		assert_not_null(data, "%s has a carried arm" % id)
		var hands: Array[FpPoseTable.CarriedData] = [data]
		if data.second != null:
			hands.append(data.second)
		var view: Transform3D = _p.camera.global_transform.affine_inverse()
		for hand: FpPoseTable.CarriedData in hands:
			var worst: float = 0.0
			var worst_joint: String = ""
			for joint: String in hand.screen:
				var off: Vector2 = _screen(view * _joint_world(id, hand.hand, joint)) - hand.screen[joint]
				var err: float = Vector2(off.x * ASPECT, off.y).length()
				if err > worst:
					worst = err
					worst_joint = joint
			print("[P3V] screen %s %s: worst %.4f of the height (%s)" % [id, hand.hand, worst, worst_joint])
			assert_true(worst <= SCREEN_TOL, "%s hand %s: %s is %.3f of the screen height from the authored picture" % [id, hand.hand, worst_joint, worst])
		after_each()
		await _tree.physics_frame


## The drawn bow: the authored states (nocked, half drawn, drawn) stand on the screen as authored, and no skin is inside bow or arrow there.
func test_the_drawn_bow_is_where_the_authored_states_have_it() -> void:
	await _equip(&"wpn_bow")
	var rig: FpRig = _p.combat.rig
	for state: FpPoseTable.BowState in FpPoseTable.bow_states():
		_p.combat.scripted_pose = PlayerRanged.transform_of(state.bow.idle_pose)
		_p.combat.scripted_pose_on = true
		rig.bow_raised = 1.0
		rig.bow_draw = state.draw
		rig.string_w = 1.0
		for i: int in range(20):
			await _tree.physics_frame
		var view: Transform3D = _p.camera.global_transform.affine_inverse()
		for hand: FpPoseTable.CarriedData in [state.bow, state.string]:
			var worst: float = 0.0
			var worst_joint: String = ""
			for joint: String in hand.screen:
				if joint == "weapon":
					continue
				var off: Vector2 = _screen(view * _joint_world(&"wpn_bow", hand.hand, joint)) - hand.screen[joint]
				var err: float = Vector2(off.x * ASPECT, off.y).length()
				if err > worst:
					worst = err
					worst_joint = joint
			print("[P3V] screen bow draw %.1f %s: worst %.4f of the height (%s)" % [state.draw, hand.hand, worst, worst_joint])
			assert_true(worst <= SCREEN_TOL, "bow at draw %.1f hand %s: %s is %.3f of the screen height from the authored picture" % [state.draw, hand.hand, worst_joint, worst])
		var got: Array[float] = _inside(&"wpn_bow")
		assert_true(got[0] == 0.0, "bow at draw %.1f: %d skin vertices inside, %.1f mm" % [state.draw, int(got[0]), got[1] * 1000.0])


# --- skin against the whole weapon -------------------------------------------------------------------------------

## World positions of the skin of both arms as posed now (CPU skinning).
func _arm_skin() -> PackedVector3Array:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var mi: MeshInstance3D = arms.mesh
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per: int = bones.size() / verts.size()
	var skin: Skin = mi.skin
	var xf: Array[Transform3D] = []
	var right: PackedByteArray = PackedByteArray()
	for si: int in range(skin.get_bind_count()):
		var bi: int = skin.get_bind_bone(si)
		if bi < 0:
			bi = sk.find_bone(skin.get_bind_name(si))
		xf.append(sk.get_bone_global_pose(bi) * skin.get_bind_pose(si))
		var bone: String = sk.get_bone_name(bi)
		right.append(1 if bone.ends_with("_r") or bone.ends_with("_l") else 0)
	var out: PackedVector3Array = PackedVector3Array()
	var to_world: Transform3D = sk.global_transform
	for vi: int in range(verts.size()):
		var pos: Vector3 = Vector3.ZERO
		var total: float = 0.0
		var mine: float = 0.0
		for k: int in range(per):
			var w: float = weights[vi * per + k]
			if w <= 0.0:
				continue
			var s: int = bones[vi * per + k]
			pos += (xf[s] * verts[vi]) * w
			total += w
			if right[s] == 1:
				mine += w
		if total > 0.0 and mine >= 0.5 * total:
			out.append(to_world * (pos / total))
	return out


## The triangles of what is held, in world space, one array per mesh (part).
func _weapon_parts(id: StringName) -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	var todo: Array[Node] = [_held(id) if ITEMS.has(id) else _p.combat.rig.model]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi != null and mi.mesh != null and mi.is_visible_in_tree():
			var part: PackedVector3Array = PackedVector3Array()
			for p: Vector3 in mi.mesh.get_faces():
				part.append(mi.global_transform * p)
			if not part.is_empty():
				out.append(part)
	return out


## Winding number of the surface round `p`: about 1 (or -1) inside a closed part, about 0 outside.
func _winding(p: Vector3, faces: PackedVector3Array) -> float:
	var sum: float = 0.0
	for i: int in range(0, faces.size(), 3):
		var a: Vector3 = faces[i] - p
		var b: Vector3 = faces[i + 1] - p
		var c: Vector3 = faces[i + 2] - p
		var la: float = a.length()
		var lb: float = b.length()
		var lc: float = c.length()
		sum += 2.0 * atan2(a.dot(b.cross(c)), la * lb * lc + a.dot(b) * lc + b.dot(c) * la + c.dot(a) * lb)
	return sum / (4.0 * PI)


func _depth(p: Vector3, faces: PackedVector3Array) -> float:
	var best: float = 1.0e9
	for i: int in range(0, faces.size(), 3):
		best = minf(best, p.distance_to(_closest(p, faces[i], faces[i + 1], faces[i + 2])))
	return best


func _closest(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	var n: Vector3 = (b - a).cross(c - a)
	if n.length_squared() > 1.0e-14:
		n = n.normalized()
		var q: Vector3 = p - n * (p - a).dot(n)
		if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0:
			return q
	var best: Vector3 = Geometry3D.get_closest_point_to_segment(p, a, b)
	for q2: Vector3 in [Geometry3D.get_closest_point_to_segment(p, b, c), Geometry3D.get_closest_point_to_segment(p, c, a)]:
		if p.distance_squared_to(q2) < p.distance_squared_to(best):
			best = q2
	return best


## The faces of a part sorted into columns along x of the held thing's frame: a point that no face lies before or behind of an odd number of times is outside.
## Only the points it leaves over are measured with _winding (a film-quality weapon has 20,000 faces).
class Rays:
	const CELL: float = 0.008
	const REACH: int = 4
	var faces: PackedVector3Array = PackedVector3Array()
	var columns: Dictionary[Vector2i, PackedInt32Array] = {}

	func _init(local: Transform3D, part: PackedVector3Array) -> void:
		faces.resize(part.size())
		for i: int in range(part.size()):
			faces[i] = local * part[i]
		for i: int in range(0, faces.size(), 3):
			var a: Vector3 = faces[i]
			var b: Vector3 = faces[i + 1]
			var c: Vector3 = faces[i + 2]
			for y: int in range(floori(minf(a.y, minf(b.y, c.y)) / CELL), floori(maxf(a.y, maxf(b.y, c.y)) / CELL) + 1):
				for z: int in range(floori(minf(a.z, minf(b.z, c.z)) / CELL), floori(maxf(a.z, maxf(b.z, c.z)) / CELL) + 1):
					var at: Vector2i = Vector2i(y, z)
					if not columns.has(at):
						columns[at] = PackedInt32Array()
					columns[at].append(i)

	## True when the way out of `p` along +x or -x meets the surface oftener from one side than from the other.
	func crosses(p: Vector3) -> bool:
		var ahead: int = 0
		var behind: int = 0
		var q: Vector2 = Vector2(p.y + 1.3e-6, p.z + 1.7e-6)              # never along an edge
		var at: Vector2i = Vector2i(floori(q.x / CELL), floori(q.y / CELL))
		if not columns.has(at):
			return false
		for i: int in columns[at]:
			var a: Vector2 = Vector2(faces[i].y, faces[i].z) - q
			var b: Vector2 = Vector2(faces[i + 1].y, faces[i + 1].z) - q
			var c: Vector2 = Vector2(faces[i + 2].y, faces[i + 2].z) - q
			var u: float = b.cross(c)
			var v: float = c.cross(a)
			var w: float = a.cross(b)
			if (u > 0.0 and v > 0.0 and w > 0.0) or (u < 0.0 and v < 0.0 and w < 0.0):
				var x: float = (faces[i].x * u + faces[i + 1].x * v + faces[i + 2].x * w) / (u + v + w)
				var way: int = 1 if u > 0.0 else -1
				if x > p.x:
					ahead += way
				else:
					behind += way
		return ahead != 0 or behind != 0

	## The triangles of `part` (in its own space) within 3 cm of `p`; all of them where there are none.
	func faces_near(part: PackedVector3Array, p: Vector3) -> PackedVector3Array:
		var seen: Dictionary[int, bool] = {}
		var out: PackedVector3Array = PackedVector3Array()
		var at: Vector2i = Vector2i(floori(p.y / CELL), floori(p.z / CELL))
		for y: int in range(at.x - REACH, at.x + REACH + 1):
			for z: int in range(at.y - REACH, at.y + REACH + 1):
				var cell: Vector2i = Vector2i(y, z)
				if columns.has(cell):
					for i: int in columns[cell]:
						if not seen.has(i):
							seen[i] = true
							out.append(part[i])
							out.append(part[i + 1])
							out.append(part[i + 2])
		return out if not out.is_empty() else part


## [vertices inside the weapon, the deepest (m)]
func _inside(id: StringName) -> Array[float]:
	var parts: Array[PackedVector3Array] = _weapon_parts(id)
	if parts.is_empty():
		if not ITEMS.has(id) and not _p.combat.rig.model.is_visible_in_tree():
			return [0.0, 0.0]        # thrown: there is no weapon in the hand
		fail("%s: nothing to measure under %s" % [id, _held(id)])
		return [0.0, 0.0]
	var local: Transform3D = _held(id).global_transform.orthonormalized().affine_inverse()      # boxes in the held thing's own axes are far tighter
	var boxes: Array[AABB] = []
	for part: PackedVector3Array in parts:
		var box: AABB = AABB(local * part[0], Vector3.ZERO)
		for p: Vector3 in part:
			box = box.expand(local * p)
		boxes.append(box)
	var skin: PackedVector3Array = _arm_skin()
	var rays: Array[Rays] = []
	for part: PackedVector3Array in parts:
		rays.append(Rays.new(local, part))
	var count: float = 0.0
	var deepest: float = 0.0
	for v: Vector3 in skin:
		var here: Vector3 = local * v
		var winding: float = 0.0
		var near: PackedInt32Array = PackedInt32Array()
		for i: int in range(parts.size()):
			if boxes[i].has_point(here):
				near.append(i)
		if near.is_empty():
			continue
		var maybe: bool = false
		for i: int in near:
			maybe = maybe or rays[i].crosses(here)
		if not maybe:
			continue
		for i: int in near:
			winding += _winding(v, parts[i])
		if absf(winding) > 0.5:
			var d: float = 1.0e9
			for i: int in near:
				d = minf(d, _depth(v, rays[i].faces_near(parts[i], here)))
			if d > INSIDE_TOL_M:
				count += 1.0
				deepest = maxf(deepest, d)
	return [count, deepest]


func _command(mode: String, f: int) -> PlayerCommand:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var none: Array[StringName] = []
	if mode == "light":
		return PlayerCommand.make(Vector2.ZERO, none, atk if f == 1 else none)
	if mode == "heavy":
		if f == 1:
			return PlayerCommand.make(Vector2.ZERO, atk, atk)
		return PlayerCommand.make(Vector2.ZERO, atk, none) if f < 40 else PlayerCommand.new()
	if mode == "chain" and (f == 1 or (_p.combat.phase == PlayerCombat.Phase.RECOVER and f % 7 == 0)):
		return PlayerCommand.make(Vector2.ZERO, atk, atk)
	return PlayerCommand.new()


func test_no_skin_of_the_arm_is_inside_the_weapon() -> void:
	var ids: Array[StringName] = WEAPONS + ITEMS
	for id: StringName in ids:
		for mode: String in FRAMES:
			if ITEMS.has(id) and mode != "carried" and mode != "light":
				continue
			await _equip(id)
			var bad: int = 0
			var worst: Array[float] = [0.0, 0.0]
			var worst_f: int = 0
			for f: int in range(FRAMES[mode]):
				if mode != "carried":
					_p.feed(_command(mode, f))
					await _tree.physics_frame
				if f % EVERY == 0:
					var got: Array[float] = _inside(id)
					if got[0] > 0.0:
						bad += 1
						if got[1] > worst[1]:
							worst = got
							worst_f = f
			print("[P3V] skin in weapon %s %s: %d sampled frames bad, worst %d vertices %.1f mm at frame %d" % [id, mode, bad, int(worst[0]), worst[1] * 1000.0, worst_f])
			assert_true(bad == 0, "%s %s: arm skin inside the weapon in %d frames (frame %d: %d vertices, %.1f mm)" % [id, mode, bad, worst_f, int(worst[0]), worst[1] * 1000.0])
			after_each()
			await _tree.physics_frame


## The check itself sees: the weapon slid 2 cm across its haft, into the fist, is found.
func test_the_inside_check_finds_a_weapon_pushed_into_the_hand() -> void:
	for id: StringName in [&"wpn_sword", &"wpn_club"]:
		await _equip(id)
		var model: Node3D = _p.combat.rig.model
		var found: float = 0.0
		for step: Vector3 in [Vector3(0.02, 0.0, 0.0), Vector3(-0.02, 0.0, 0.0), Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, -0.02)]:
			var home: Vector3 = model.position
			model.position = home + step
			found = maxf(found, _inside(id)[0])
			model.position = home
		assert_true(found > 0.0, "%s: a haft 2 cm inside the fist is not seen" % id)
		after_each()
		await _tree.physics_frame


## The torch is held by no authored pose: its place must lie within the arm's reach, and the fist must close round the stave, in rest and in a blow.
func test_the_torch_stands_in_the_fist() -> void:
	await _take_torch()
	var rig: FpRig = _p.combat.rig
	assert_eq(rig.lantern.kind, PlayerLantern.KIND_TORCH, "the torch is in the hand")
	for f: int in range(FRAMES["light"]):
		_p.feed(_command("light", f))
		await _tree.physics_frame
		if f % EVERY != 0:
			continue
		var grip: Vector3 = rig.lantern.to_global(rig.feel.torch_grip)
		var axis: Vector3 = (rig.lantern.global_transform.basis * rig.feel.torch_handle_dir).normalized()
		var knuckle: Vector3 = rig.arms.bone_world(&"l", "middle_02") - grip
		var off: float = (knuckle - axis * knuckle.dot(axis)).length()
		var up: Vector3 = rig.arms.skeleton.global_transform.basis.inverse() * rig.arms.global_transform.basis.y
		assert_eq(FpWrist.problem(FpWrist.measure(rig.arms.sides[&"l"], up.normalized())), "", "frame %d: the wrist under the torch" % f)
		assert_true(off < KNUCKLE_MAX_M, "frame %d: the middle finger closes %.1f cm from the stave's middle" % [f, off * 100.0])
		var got: Array[float] = _inside(&"off_lantern")
		assert_true(got[0] == 0.0, "frame %d: %d vertices of the hand inside the torch, %.1f mm" % [f, int(got[0]), got[1] * 1000.0])
