extends AiTestBase
## P3-Q: no enemy mesh gets within its clearance of the player's camera, whatever it does (approach, windup, blow, recover), for every
## enemy type. The skinned vertices are rebuilt on the CPU each sampled frame (a body's AABB is far too coarse). The player stands still.

## The limit of each body is its own clearance (ArchetypeDef.camera_clear_m: 0.45 m, and 0.27 m for the long-armed robed penitents and 0.25 m for sisters and
## thralls, whose arm reaches the camera from a body that must still stand within a club's reach) less TOLERANCE_M (the reach boxes are an estimate),
## and never less than the camera's near plane plus NEAR_MARGIN_M: nearer than that the arm is cut by the near plane and fills the screen.
const TOLERANCE_M: float = 0.04
const NEAR_MARGIN_M: float = 0.15
const ACTORS: Array[StringName] = [&"en_revived", &"en_struck", &"en_elite_revived", &"en_elite_struck", &"en_straw_man", &"en_penitent",
		&"en_cross_bearer", &"en_villager", &"en_zealot", &"en_thrall", &"en_sister", &"en_brigand", &"en_elite_brigand", &"en_watchman",
		&"en_shade", &"en_demon", &"en_wolf", &"en_fodder_proto", &"en_elite_proto"]
const RUN_FRAMES: int = 720
const ATTACKS_ENOUGH: int = 3                 # a body is done when it has started this many blows (and finished the last)
const CLEAN_JOINT_M: float = 0.09
const NEAR_M: float = 1.8                   # only bones this near the camera are skinned


## One skinned surface of a body: the bind-space vertices with up to four influences each.
class SkinnedSurface:
	var verts: PackedVector3Array = PackedVector3Array()
	var bones: PackedInt32Array = PackedInt32Array()
	var weights: PackedFloat32Array = PackedFloat32Array()
	var per: int = 4
	var mesh_instance: MeshInstance3D


func _collect(a: CombatActor) -> Array[SkinnedSurface]:
	var out: Array[SkinnedSurface] = []
	if a.skeleton == null:
		return out
	for node: Node in a.skeleton.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi == null or mi.mesh == null or mi.skin == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			if v.is_empty() or arrays[Mesh.ARRAY_BONES] == null:
				continue
			var ss: SkinnedSurface = SkinnedSurface.new()
			ss.mesh_instance = mi
			ss.verts = v
			ss.bones = arrays[Mesh.ARRAY_BONES]
			ss.weights = arrays[Mesh.ARRAY_WEIGHTS]
			ss.per = ss.bones.size() / v.size()
			out.append(ss)
	return out


var tip_m: float = 0.0


## Smallest distance from `eye` to any vertex of the body now, every influence blended as the GPU does (INF when nothing is near).
func _nearest_vertex(a: CombatActor, surfaces: Array[SkinnedSurface], eye: Vector3) -> float:
	var best: float = INF
	for ss: SkinnedSurface in surfaces:
		var skin: Skin = ss.mesh_instance.skin
		var xf: Dictionary[int, Transform3D] = {}                      # skin bind index -> bone * inverse bind, in world space
		for b: int in range(skin.get_bind_count()):
			var bone: int = skin.get_bind_bone(b)
			if bone < 0:
				bone = a.skeleton.find_bone(skin.get_bind_name(b))
			if bone >= 0:
				xf[b] = a.skeleton.global_transform * a.skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(b)
		var strongest: int = 0
		for i: int in range(ss.verts.size()):
			var p: Vector3 = Vector3.ZERO
			var wsum: float = 0.0
			for k: int in range(ss.per):
				var w: float = ss.weights[i * ss.per + k]
				var b: int = ss.bones[i * ss.per + k]
				if w > 0.0 and xf.has(b):
					p += (xf[b] * ss.verts[i]) * w
					wsum += w
			if wsum <= 0.0:
				continue
			p /= wsum
			var d: float = p.distance_to(eye)
			best = minf(best, d)
			if d < NEAR_M:
				tip_m = maxf(tip_m, Vector2(p.x - a.global_position.x, p.z - a.global_position.z).length())
	return best


## The thumbs' boxes as if the splinters were gone: a small cube on each joint (a clean finger joint measures about this much).
func _strip_splinter_boxes(a: CombatActor) -> void:
	a.camera_gap_m(player.global_position)                 # measures the boxes
	var skeleton: Skeleton3D = a.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var stripped: int = 0
	for i: int in range(a._reach_bones.size()):
		if skeleton.get_bone_name(a._reach_bones[i]).begins_with("thumb_"):
			a._reach_boxes[i] = AABB(Vector3.ONE * -0.5 * CLEAN_JOINT_M, Vector3.ONE * CLEAN_JOINT_M)
			stripped += 1
	assert_true(stripped > 0, "no thumb boxes to strip")


func test_no_enemy_mesh_comes_within_reach_of_the_camera() -> void:
	await make_world(77)
	for lamp: Node in tree.get_nodes_in_group(GroupNames.LAMP):      # the shades keep out of every light: in the dark they come
		(lamp as Light3D).visible = false
	var bad: Array[String] = []
	var report: Array[String] = []
	# P3-W3: every body of model_candidates, not one drawn by the seed: the limit is a matter of each mesh.
	var bodies: Array[Array] = []
	for id: StringName in ACTORS:
		var probe: CombatActor = spawn(id, Vector3(0.0, 0.05, -5.0))
		if probe == null:
			continue
		for v: int in range(maxi(probe.archetype.model_candidates.size(), 1)):
			var label: String = String(id) if v == 0 else "%s_%s" % [id, String.chr(97 + v)]
			bodies.append([id, v, label])
		probe.queue_free()
		await frames(2)
	# The old Revived mesh has splinters round the right arm that make its hand's box large, so it steps back early. It must hold without them.
	bodies.append([&"en_revived", 0, "en_revived_nosplinters"])
	for row: Array in bodies:
		var id: StringName = row[0]
		var variant: int = row[1]
		var label: String = row[2]
		var a: CombatActor = EnemySpawner.spawn(arena, id, Vector3(0.0, 0.05, -5.0), true, player.global_position, variant)
		if label == "en_revived_nosplinters":
			_strip_splinter_boxes(a)
		player.set_look(PI if id == &"en_straw_man" else 0.0, 0.0)      # a straw man moves only unseen: the player looks away from it
		await frames(3)
		var surfaces: Array[SkinnedSurface] = _collect(a)
		var worst: float = INF
		tip_m = 0.0
		var min_d: float = INF
		var worst_real_gap: float = INF
		var worst_est_gap: float = INF
		var attacks_seen: int = 0
		for f: int in range(RUN_FRAMES):
			await tree.physics_frame
			if not is_instance_valid(a) or not a.is_alive():
				break
			if f % 60 == 0:
				Game.state.player.wound_points = 0                    # the player is a post: it never falls
			attacks_seen = maxi(attacks_seen, a.attacks_started)
			if attacks_seen >= ATTACKS_ENOUGH and a.brain.state == Brain.S.RECOVER:
				break
			var eye: Vector3 = player.camera.global_position
			min_d = minf(min_d, a.distance_to_target())
			if a.global_position.distance_to(player.global_position) < NEAR_M + 0.6:
				var real: float = _nearest_vertex(a, surfaces, eye)
				worst = minf(worst, real)
				if real < worst_real_gap:
					worst_real_gap = real
					worst_est_gap = a.camera_gap_m(eye)
		report.append("%s %.3f m (centre never nearer than %.2f, tip %.2f from the centre, %d attacks; estimate at the worst frame %.2f)" % [label, worst, min_d, tip_m, attacks_seen, worst_est_gap])
		if attacks_seen == 0:
			bad.append("%s never attacked in %d frames (nothing was measured; it was %s)" % [label, RUN_FRAMES, a.brain.state_name() if is_instance_valid(a) else "gone"])
		var limit: float = maxf(a.archetype.camera_clear_m - TOLERANCE_M, player.camera.near + NEAR_MARGIN_M) if is_instance_valid(a) else 0.0
		if worst < limit:
			bad.append("%s %.3f m (limit %.2f)" % [label, worst, limit])
		if is_instance_valid(a):
			a.queue_free()
		await frames(2)
	print("[CLEAR] ", "; ".join(report))
	assert_true(bad.is_empty(), "meshes too near the camera: %s" % str(bad))
