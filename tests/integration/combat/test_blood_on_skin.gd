extends AiTestBase
## A blow leaves a mark that can be seen: the wound's centre lies within half its radius of the drawn skin (a sphere that only grazes the skin
## shows a speck or nothing), for a head, a torso and an arm hit of each melee weapon, on an upright and on a stooped Revived.

const WEAPONS: Dictionary[String, int] = {"knife": 0, "pitchfork": 1, "club": 2, "handaxe": 3, "sword": 4}
const POSES: Dictionary[String, StringName] = {"upright": &"Revived_Idle", "stooped": &"Revived_Walk_Rec"}
## what is aimed at -> the zone's bones it may be aimed by
const AIMS: Dictionary[int, Array] = {Enums.BodyPart.HEAD: ["Head"], Enums.BodyPart.TORSO: ["spine_03", "spine_01", "pelvis"],
	Enums.BodyPart.ARM_L: ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"]}
const DISTANCES: Array[float] = [1.0, 1.3, 1.6, 0.8, 1.15, 1.45, 0.65]
const OFFSETS: Array[float] = [0.0, 0.3, -0.3, 0.5, -0.5, 0.15, -0.15, 0.7, -0.7]    # a stooped one's arms catch most sword blows at the chest
const SEEN_AT: float = 0.5
const BURST_OFF_M: float = 0.08        # the burst node stands 2 cm off the skin; a flinch may have moved it since
const NEAR_M: float = 0.3

var _part: int = -1


func _on_hit(info: HitInfo, _result: HitResult, _point: Vector3) -> void:
	if _part < 0:
		_part = info.part


func _feed() -> void:
	player.feed(PlayerCommand.new())
	player._physics_process(DT)


func _is_arm(part: int) -> bool:
	return part == Enums.BodyPart.ARM_L or part == Enums.BodyPart.ARM_R


## Closest distance from `p` to the triangle abc.
func _to_triangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab: Vector3 = b - a
	var ac: Vector3 = c - a
	var n: Vector3 = ab.cross(ac)
	if n.length_squared() > 0.000000000001:
		n = n.normalized()
		var q: Vector3 = p - n * n.dot(p - a)
		if (b - a).cross(q - a).dot(n) >= 0.0 and (c - b).cross(q - b).dot(n) >= 0.0 and (a - c).cross(q - c).dot(n) >= 0.0:
			return p.distance_to(q)
	return minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b)),
			minf(p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)), p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a))))


## How far `p` (mesh space) is from the drawn skin of `mi` as it is posed now (skinned as BloodFx skins it).
func _to_skin(mi: MeshInstance3D, p: Vector3) -> float:
	var skel: Skeleton3D = mi.get_node_or_null(mi.skeleton) as Skeleton3D
	if skel == null or mi.skin == null:
		return INF
	var posed: Array[Transform3D] = []
	for k: int in range(mi.skin.get_bind_count()):
		var bone: int = mi.skin.get_bind_bone(k)
		if bone < 0:
			bone = skel.find_bone(mi.skin.get_bind_name(k))
		posed.append(skel.get_bone_global_pose(bone) * mi.skin.get_bind_pose(k) if bone >= 0 else Transform3D.IDENTITY)
	var best: float = INF
	for s: int in range(mi.mesh.get_surface_count()):
		var arrays: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var per: int = bones.size() / verts.size()
		var at: PackedVector3Array = PackedVector3Array()
		at.resize(verts.size())
		for i: int in range(verts.size()):
			var sum: Vector3 = Vector3.ZERO
			var total: float = 0.0
			for j: int in range(i * per, i * per + per):
				var w: float = weights[j]
				if w > 0.001:
					sum += (posed[bones[j]] * verts[i]) * w
					total += w
			at[i] = sum / maxf(total, 0.001)
		for t: int in range(0, index.size(), 3):
			var a: Vector3 = at[index[t]]
			if a.distance_to(p) > NEAR_M:
				continue
			best = minf(best, _to_triangle(p, a, at[index[t + 1]], at[index[t + 2]]))
	return best


## The best mark on the body: (metres from its centre to the drawn skin, its radius); best by their ratio. INF, 0: no mark.
func _best_mark(v: CombatActor) -> Vector2:
	var fx: BloodFx = BloodFx.instance()
	var best: Vector2 = Vector2(INF, 0.0)
	var ratio: float = INF
	if fx == null:
		return best
	for n: Node in v.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var rec: Dictionary = fx._stained.get(mi.get_instance_id(), {})
		if rec.is_empty() or not mi.is_visible_in_tree():
			continue
		var splats: Array = rec["splats"]
		for entry: Variant in splats:
			var wound: Dictionary = entry
			var at: Vector3 = wound["pos"]
			var r: float = wound["r"]
			var d: float = _to_skin(mi, at)
			if d / r < ratio:
				ratio = d / r
				best = Vector2(d, r)
	return best


## One swing at `bone`. Out: {part: what it counted (-1 nothing), mark: _best_mark}.
func _swing(pose_name: String, bone: String, dist: float, offset: float) -> Dictionary:
	var v: CombatActor = spawn(&"en_revived", Vector3(0.0, 0.05, -3.0), false)
	v.set_physics_process(false)
	v.health = 9999.0
	await frames(3)
	v.animator.tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	v.animator.play(POSES[pose_name], 1.0, true)
	for i: int in range(30 if pose_name == "stooped" else 18):
		v.animator.tick(DT)
		v.animator.tree.advance(DT)
	await frames(3)
	var target: Vector3 = v.chest()
	for z: HitZone in v.zones:
		if (z.get_parent() as ZoneMount).bone_name == bone:
			target = (z.get_child(0) as CollisionShape3D).global_position
	var at: Vector3 = v.global_position
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	for k: int in range(2):
		var to: Vector3 = target - player.camera.global_position
		player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	player.combat.cancel()
	for i: int in range(45):
		_feed()
	player.global_position = Vector3(at.x + offset, 0.05, at.z + dist)
	player.velocity = Vector3.ZERO
	player.stamina.value = player.tuning.stamina_max
	_part = -1
	var fx: BloodFx = BloodFx.ensure(player.get_parent())
	var thrown: int = fx._burst_next
	player.request_state(PlayerFsm.Id.ATTACK)
	player.combat._start_move(0, Vector2.ZERO)
	var guard: int = 0
	while player.combat.is_busy() and guard < 300:
		_feed()
		guard += 1
	var out: Dictionary = {"part": _part, "mark": Vector2(INF, 0.0), "bursts": 0, "from": INF}
	if _part >= 0:
		out["bursts"] = posmod(fx._burst_next - thrown, fx.tuning.burst_pool)
		var burst: Node3D = fx._bursts[posmod(fx._burst_next - 1, fx.tuning.burst_pool)]
		for n: Node in v.find_children("*", "MeshInstance3D", true, false):
			var mi: MeshInstance3D = n as MeshInstance3D
			if mi.skin != null and mi.is_visible_in_tree():
				var off: float = _to_skin(mi, mi.global_transform.affine_inverse() * burst.global_position)
				var so_far: float = out["from"]
				out["from"] = minf(so_far, off)
		var skel: Skeleton3D = v.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		# measured inside the pose update: only there do the bones hold the hit lean, as the picture shows them and the wound follows them
		var seen: Array[Vector2] = []
		var measure: Callable = func() -> void: seen.append(_best_mark(v))
		skel.skeleton_updated.connect(measure)
		for i: int in range(3):                     # the wound is bound to the skin at the next pose
			v.animator.tick(DT)
			v.animator.tree.advance(DT)
			await frames(1)
		skel.skeleton_updated.disconnect(measure)
		if not seen.is_empty():
			out["mark"] = seen[seen.size() - 1]
	v.global_position += Vector3(0.0, -50.0, 0.0)
	v.queue_free()
	await frames(2)
	return out


func _weapon(name: String) -> void:
	var exact: bool = ExactCuts.enabled
	ExactCuts.enabled = false                 # with exact cuts these bodies wear an exact wound instead of the ordinary mark
	await _all_poses(name)
	ExactCuts.enabled = exact


func _all_poses(name: String) -> void:
	await make_world(91)
	player.combat.equip_slot(WEAPONS[name])
	await frames(30)
	player.set_physics_process(false)
	player.combat.rig.interpolate_bones = false
	player.hit_landed.connect(_on_hit)
	for pose_name: String in POSES:
		for wanted: int in AIMS:
			var found: bool = false
			var bones: Array = AIMS[wanted]
			for bone: String in bones:
				for dist: float in DISTANCES:
					for offset: float in OFFSETS:
						if found:
							continue
						var got: Dictionary = await _swing(pose_name, bone, dist, offset)
						var part: int = got["part"]
						var mark: Vector2 = got["mark"]
						var bursts: int = got["bursts"]
						var from: float = got["from"]
						if part != wanted and not (wanted == Enums.BodyPart.ARM_L and _is_arm(part)):
							continue
						found = true
						print("[SKIN] %s %s %s d=%.1f o=%.1f off_cm=%.1f r_cm=%.1f" % [name, pose_name, Enums.BodyPart.keys()[part], dist, offset, mark.x * 100.0, mark.y * 100.0])
						assert_eq(bursts, 1, "%s %s: one burst of blood to a blow" % [name, pose_name])
						print("[FROM] %s %s %s %.1f" % [name, pose_name, Enums.BodyPart.keys()[part], from * 100.0])
						assert_true(from < BURST_OFF_M, "%s %s %s: the blood is thrown %.1f cm from the drawn skin" % [name, pose_name,
								Enums.BodyPart.keys()[part], from * 100.0])
						assert_true(mark.x < mark.y * SEEN_AT, "%s %s %s: the mark's centre is %.1f cm off the skin, radius %.1f" % [name, pose_name,
								Enums.BodyPart.keys()[part], mark.x * 100.0, mark.y * 100.0])
			assert_true(found, "%s %s: no blow counted %s" % [name, pose_name, Enums.BodyPart.keys()[wanted]])


func test_marks_knife() -> void:
	await _weapon("knife")


func test_marks_pitchfork() -> void:
	await _weapon("pitchfork")


func test_marks_club() -> void:
	await _weapon("club")


func test_marks_handaxe() -> void:
	await _weapon("handaxe")


func test_marks_sword() -> void:
	await _weapon("sword")


## BloodFx leaves out most of the skin when it looks for a wound's place: what it finds is still the nearest there is, and the wound of a blow
## stays where its blood left, without a second search.
func test_the_quick_search_finds_the_nearest_skin() -> void:
	await make_world()
	var fx: BloodFx = BloodFx._auto()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	for id: StringName in [&"en_wolf", &"en_villager"]:
		var a: CombatActor = spawn(id, Vector3(0.0, 0.05, -4.0), false)
		await frames(20)
		var mi: MeshInstance3D = Dismemberment.skinned_body(a)
		var skel: Skeleton3D = mi.get_node(mi.skeleton) as Skeleton3D
		var map: SegmentMap = SegmentMap.for_mesh(mi.mesh, mi.skin)
		var tall: float = 0.8 if id == &"en_wolf" else 1.6
		var found: int = 0
		for k: int in 14:
			var at: Vector3 = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(0.3, tall), rng.randf_range(-0.3, 0.3))
			var hit: BloodFx.SkinHit = fx._onto_skin(map, fx._posed(mi.skin, skel), at, Vector3.ZERO)
			var near: float = _to_skin(mi, at)
			assert_eq(hit != null, near < BloodFx.ONTO_SKIN_M, "%s: skin near %s" % [id, at])
			if hit != null:
				found += 1
				assert_true(absf(hit.point.distance_to(at) - near) < 0.0002, "%s: the nearest to %s" % [id, at])
		assert_true(found > 6, "%s: %d points near skin" % [id, found])
		var point: Vector3 = a.global_position + Vector3(0.1, tall * 0.7, 0.0)
		var left: PackedVector3Array = BloodFx.burst_point(a, point, Vector3.BACK)
		BloodFx.stain_at(a, point, 0.6, Vector3.BACK)
		await frames(3)
		var mark: Dictionary = fx._stained[mi.get_instance_id()]
		var splats: Array = mark["splats"]
		var wound: Dictionary = splats[0]
		var where: Vector3 = wound["pos"]
		assert_false(wound.has("met"), "bound")
		assert_true((mi.global_transform * where).distance_to(left[0]) < 0.05, "%s: the wound lies where its blood left" % id)
		a.free()
