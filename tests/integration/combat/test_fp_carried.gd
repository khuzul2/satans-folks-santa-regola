extends TestCase
## P3-V: the authored carried arm in the game (sword and club).
##  1. every joint stands on the screen where the authored picture has it (assets/forged/fp_arms/fp_arms_carried.json `screen`), within 1.5% of the screen height;
##  2. no vertex of the arm or hand skin is inside any part of the weapon, at the carried pose and through a light, a heavy and a chain.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const SLOTS: Dictionary[StringName, int] = {&"wpn_sword": 4, &"wpn_club": 2}
const SCREEN_TOL: float = 0.015          # of the screen height
const ASPECT: float = 16.0 / 9.0
const INSIDE_TOL_M: float = 0.001        # a vertex this deep under the weapon's surface is inside it (skinning in floats; the authored grips keep 0.4 mm outside)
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


func _joint_world(joint: String) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	match joint:
		"elbow":
			return arms.bone_world(&"r", "lowerarm")
		"hand":
			return arms.bone_world(&"r", "hand")
		"weapon":
			return _p.combat.rig.anchor.global_position
	return arms.bone_world(&"r", joint)


func test_the_carried_arm_is_where_the_authored_picture_has_it() -> void:
	for id: StringName in SLOTS:
		await _setup(SLOTS[id])
		assert_eq(_p.combat.weapon.id, id)
		var data: FpPoseTable.CarriedData = FpPoseTable.carried(id)
		assert_not_null(data, "%s has a carried arm" % id)
		var worst: float = 0.0
		var worst_joint: String = ""
		var view: Transform3D = _p.camera.global_transform.affine_inverse()
		for joint: String in data.screen:
			var off: Vector2 = _screen(view * _joint_world(joint)) - data.screen[joint]
			var err: float = Vector2(off.x * ASPECT, off.y).length()
			if err > worst:
				worst = err
				worst_joint = joint
		print("[P3V] screen %s: worst %.4f of the height (%s)" % [id, worst, worst_joint])
		assert_true(worst <= SCREEN_TOL, "%s: %s is %.3f of the screen height from the authored picture" % [id, worst_joint, worst])
		after_each()
		await _tree.physics_frame


# --- skin against the whole weapon -------------------------------------------------------------------------------

## World positions of the skin of the right arm as posed now (CPU skinning).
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
		right.append(1 if sk.get_bone_name(bi).ends_with("_r") else 0)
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


## The weapon's triangles (every part of it) in world space, three points each.
func _weapon_faces() -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var todo: Array[Node] = [_p.combat.rig.model]
	while not todo.is_empty():
		var n: Node = todo.pop_back()
		todo.append_array(n.get_children())
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi != null and mi.mesh != null:
			for p: Vector3 in mi.mesh.get_faces():
				out.append(mi.global_transform * p)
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


## [vertices inside the weapon, the deepest (m)]
func _inside() -> Array[float]:
	var faces: PackedVector3Array = _weapon_faces()
	var box: AABB = AABB(faces[0], Vector3.ZERO)
	for p: Vector3 in faces:
		box = box.expand(p)
	var frame: Transform3D = _p.combat.rig.anchor.global_transform
	var local: Transform3D = frame.affine_inverse()
	var lbox: AABB = AABB(local * faces[0], Vector3.ZERO)          # the box of the weapon's own axes is far tighter than the world's
	for p: Vector3 in faces:
		lbox = lbox.expand(local * p)
	var count: float = 0.0
	var deepest: float = 0.0
	for v: Vector3 in _arm_skin():
		if not box.has_point(v) or not lbox.has_point(local * v):
			continue
		if absf(_winding(v, faces)) > 0.5:
			var d: float = _depth(v, faces)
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
	for id: StringName in SLOTS:
		for mode: String in FRAMES:
			await _setup(SLOTS[id])
			var bad: int = 0
			var worst: Array[float] = [0.0, 0.0]
			var worst_f: int = 0
			for f: int in range(FRAMES[mode]):
				if mode != "carried":
					_p.feed(_command(mode, f))
					await _tree.physics_frame
				if f % EVERY == 0:
					var got: Array[float] = _inside()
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
	for id: StringName in SLOTS:
		await _setup(SLOTS[id])
		var model: Node3D = _p.combat.rig.model
		var found: float = 0.0
		for step: Vector3 in [Vector3(0.02, 0.0, 0.0), Vector3(-0.02, 0.0, 0.0), Vector3(0.0, 0.0, 0.02), Vector3(0.0, 0.0, -0.02)]:
			var home: Vector3 = model.position
			model.position = home + step
			found = maxf(found, _inside()[0])
			model.position = home
		assert_true(found > 0.0, "%s: a haft 2 cm inside the fist is not seen" % id)
		after_each()
		await _tree.physics_frame
