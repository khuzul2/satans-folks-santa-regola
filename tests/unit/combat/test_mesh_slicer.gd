extends TestCase
## Trial "exact cuts": MeshSlicer on the forged bodies. 700 random cuts (limbs, neck, torso) on bent poses must close
## the body cleanly; both halves keep normalised skin weights and the cut lies on the plane.

const BODIES: Array[String] = ["en_brigand", "en_revived", "en_villager"]
const SEGS: Array[int] = [3, 4, 6, 7, 9, 10, 11, 12, 1, 0]
const BENT: Array[String] = ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r",
		"spine_02", "Head"]
const CUTS_PER_BODY: int = 234


class Rigged extends RefCounted:
	var root: Node
	var skeleton: Skeleton3D
	var mi: MeshInstance3D
	var map: SegmentMap
	var src: MeshSlicer.Source


func _load(body: String) -> Rigged:
	var out: Rigged = Rigged.new()
	var packed: PackedScene = load("res://assets/forged/characters/%s/%s.glb" % [body, body]) as PackedScene
	out.root = packed.instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(out.root)
	out.skeleton = out.root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	out.mi = out.skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	out.map = SegmentMap.for_mesh(out.mi.mesh, out.mi.skin)
	out.src = MeshSlicer.read(MeshSlicer.with_rest(out.mi.mesh))
	return out


func _bend(r: Rigged, rng: RandomNumberGenerator) -> void:
	for bone_name: String in BENT:
		var b: int = r.skeleton.find_bone(bone_name)
		if b >= 0:
			var turn: Quaternion = Quaternion.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5)))
			r.skeleton.set_bone_pose_rotation(b, r.skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * turn)


func _random_cut(r: Rigged, rng: RandomNumberGenerator, segment: int) -> MeshSlicer.Cut:
	var ends: PackedVector3Array = ExactBody.bone_line(r.skeleton, segment)
	var axis: Vector3 = (ends[1] - ends[0]).normalized()
	var normal: Vector3 = (axis + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * 0.7).normalized()
	var contact: Vector3 = ends[0].lerp(ends[1], rng.randf_range(0.15, 0.85))
	return ExactBody.plan_cut(r.skeleton, ExactBody.pose_of(r.skeleton, r.map), Plane(normal, contact), segment, contact, 0)


func _pct(list: PackedInt32Array, p: float) -> float:
	list.sort()
	return float(list[clampi(floori(p * float(list.size())), 0, list.size() - 1)]) / 1000.0


func test_700_random_cuts_close_cleanly() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var total: int = 0
	var clean: int = 0
	var failed: int = 0
	var fans: int = 0
	var gaps: Array[float] = []
	var times: Dictionary[String, PackedInt32Array] = {}
	for body: String in BODIES:
		var r: Rigged = _load(body)
		var body_clean: int = 0
		var by_segment: Dictionary[int, int] = {}
		for i: int in range(CUTS_PER_BODY):
			_bend(r, rng)
			var segment: int = SEGS[i % SEGS.size()]
			var cut: MeshSlicer.Cut = _random_cut(r, rng, segment)
			var res: MeshSlicer.Result = MeshSlicer.slice(r.src, cut)
			total += 1
			clean += 1 if res.clean else 0
			body_clean += 1 if res.clean else 0
			failed += 0 if res.ok else 1
			fans += 1 if res.fan_used else 0
			if not res.clean:
				gaps.append(snappedf(res.max_gap, 0.01))
				var ends: PackedVector3Array = ExactBody.bone_line(r.skeleton, segment)
				var keep0: Dictionary = res.keep[0]
				var off0: Dictionary = res.off[0]
				var ki: PackedInt32Array = keep0["i"]
				var oi: PackedInt32Array = off0["i"]
				print("[SLICE] bad seg %d gap %.2f loops %d tris %d/%d t %.2f tilt %.0f" % [segment, res.max_gap, res.loops, ki.size() / 3, oi.size() / 3,
						(cut.centre - ends[0]).dot(ends[1] - ends[0]) / (ends[1] - ends[0]).length_squared(),
						rad_to_deg(cut.plane.normal.angle_to(ends[1] - ends[0]))])
			if not res.clean:
				by_segment[segment] = by_segment.get(segment, 0) + 1
			var t0: int = Time.get_ticks_usec()
			MeshSlicer.build(res.keep, null, null)
			MeshSlicer.build(res.off, null, null)
			res.usec["build"] = Time.get_ticks_usec() - t0
			for stage: String in res.usec:
				if not times.has(stage):
					times[stage] = PackedInt32Array()
				var usec: int = res.usec[stage]
				times[stage].append(usec)
		print("[SLICE] %s clean %d/%d, unclean by segment %s" % [body, body_clean, CUTS_PER_BODY, by_segment])
		r.root.free()
	var line: String = ""
	for stage: String in times:
		line += " %s %.2f/%.2f" % [stage, _pct(times[stage], 0.5), _pct(times[stage], 0.95)]
	print("[SLICE] clean %.1f%% failed %d fan %d of %d; ms median/p95:%s" % [100.0 * clean / total, failed, fans, total, line])
	gaps.sort()
	print("[SLICE] unclean gaps %s" % [gaps])
	assert_true(float(clean) / float(total) >= 0.97, "clean %d of %d" % [clean, total])


func test_halves_keep_weights_plane_and_winding() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 11
	var r: Rigged = _load("en_brigand")
	# the mesh's own winding: (c - a) x (b - a) points out
	var agree: int = 0
	for t: int in range(0, r.src.indices.size(), 3):
		var a: int = r.src.indices[t]
		var face: Vector3 = (r.src.verts[r.src.indices[t + 2]] - r.src.verts[a]).cross(r.src.verts[r.src.indices[t + 1]] - r.src.verts[a])
		agree += 1 if face.dot(r.src.normals[a]) > 0.0 else 0
	assert_true(agree > r.src.indices.size() / 3 * 3 / 4, "front faces: %d of %d" % [agree, r.src.indices.size() / 3])
	for segment: int in [4, 7, 10, 1, 0]:
		_bend(r, rng)
		var cut: MeshSlicer.Cut = _random_cut(r, rng, segment)
		var res: MeshSlicer.Result = MeshSlicer.slice(r.src, cut)
		assert_true(res.ok, "segment %d" % segment)
		var keep: Dictionary = res.keep[0]
		var off: Dictionary = res.off[0]
		var keep_v: PackedVector3Array = keep["v"]
		var off_v: PackedVector3Array = off["v"]
		assert_true(keep_v.size() > 100 and off_v.size() > 20, "both halves have a body: %d %d" % [keep_v.size(), off_v.size()])
		assert_true(keep_v.size() + off_v.size() >= r.src.verts.size() and keep_v.size() + off_v.size() < r.src.verts.size() + 900,
				"vertices %d + %d of %d" % [keep_v.size(), off_v.size(), r.src.verts.size()])
		for surface: Dictionary in [keep, off, res.keep[1], res.off[1]]:
			var w: PackedFloat32Array = surface["w"]
			var bad: int = 0
			for v: int in range(w.size() / r.src.stride):
				var sum: float = 0.0
				for j: int in range(r.src.stride):
					sum += w[v * r.src.stride + j]
				bad += 1 if absf(sum - 1.0) > 0.02 else 0
			assert_eq(bad, 0, "weights sum to 1")
		# the cut faces lie on the plane and look away from their half
		for side: int in range(2):
			var cap: Dictionary = (res.keep if side == 0 else res.off)[1]
			var half: MeshSlicer.Source = MeshSlicer.Source.new()
			half.verts = cap["v"]
			half.bones = cap["b"]
			half.weights = cap["w"]
			half.stride = r.src.stride
			var posed: PackedVector3Array = MeshSlicer.skin(half, cut.pose)
			var off_plane: float = 0.0
			for p: Vector3 in posed:
				off_plane = maxf(off_plane, absf(cut.plane.distance_to(p)))
			assert_true(off_plane < 0.002, "cap on the plane: %.4f m" % off_plane)
			var idx: PackedInt32Array = cap["i"]
			var facing: float = 0.0
			for t: int in range(0, idx.size(), 3):
				facing += (posed[idx[t + 2]] - posed[idx[t]]).cross(posed[idx[t + 1]] - posed[idx[t]]).dot(cut.plane.normal)
			assert_true(facing > 0.0 if side == 0 else facing < 0.0, "cap winding, side %d" % side)
	r.root.free()


func test_a_cut_mesh_can_be_cut_again() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 3
	var r: Rigged = _load("en_brigand")
	var first: MeshSlicer.Result = MeshSlicer.slice(r.src, _random_cut(r, rng, 4))
	assert_true(first.ok)
	var mesh: ArrayMesh = MeshSlicer.build(first.keep, null, null)
	assert_eq(mesh.get_surface_count(), 2, "skin and cut face")
	var second: MeshSlicer.Result = MeshSlicer.slice(MeshSlicer.read(mesh), _random_cut(r, rng, 10))
	assert_true(second.ok)
	var cap: Dictionary = second.keep[1]
	var old: Dictionary = first.keep[1]
	var now_v: PackedVector3Array = cap["v"]
	var old_v: PackedVector3Array = old["v"]
	assert_true(now_v.size() > old_v.size(), "the old cut face stays with the body")
	r.root.free()
