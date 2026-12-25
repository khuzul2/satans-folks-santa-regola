extends TestCase
## Trial "exact cuts": MeshSlicer on the forged bodies. 700 random cuts (limbs, neck, torso) on bent poses must close
## the body cleanly; both halves keep normalised skin weights and the cut lies on the plane.

const BODIES: Array[String] = ["en_brigand", "en_revived", "en_villager"]
const SEGS: Array[int] = [3, 4, 6, 7, 9, 10, 11, 12, 1, 0]
const BENT: Array[String] = ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r",
		"spine_02", "Head"]
const CUTS_PER_BODY: int = 234
const FIVE: Array[String] = ["en_brigand", "en_brigand_b", "en_brigand_c", "en_revived", "en_villager"]
const LIMB_SEGS: Array[int] = [1, 3, 4, 6, 7, 9, 10, 11, 12]
const LIMB_CUTS: int = 200
const CAP_LIMB_M: float = 0.12          # the cut face may sit this far from the wanted point
const CAP_TORSO_M: float = 0.25
const CLEAN_MIN: float = 0.97            # measured 97.7; refused cuts count against it
const FALLBACK_MAX: float = 0.02         # measured 0 of 1000 limb and neck cuts go to the joint cut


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


func _skin_of(half: Array) -> Dictionary:
	var out: Dictionary = half[0]
	return out


## Per segment: the area of its flesh and cloth (no gear, no cut faces) in one half, measured from the built arrays.
func _areas(surface: Dictionary, pose: Array[Transform3D], stride: int) -> PackedFloat32Array:
	var half: MeshSlicer.Source = MeshSlicer.Source.new()
	half.verts = surface["v"]
	half.bones = surface["b"]
	half.weights = surface["w"]
	half.stride = stride
	var posed: PackedVector3Array = MeshSlicer.skin(half, pose)
	var uv2: PackedVector2Array = surface["uv2"]
	var colors: PackedColorArray = surface["c"]
	var index: PackedInt32Array = surface["i"]
	var out: PackedFloat32Array = PackedFloat32Array()
	out.resize(16)
	for t: int in range(0, index.size(), 3):
		var a: int = index[t]
		if colors[a].a < 0.5:
			continue
		var size: float = (posed[index[t + 1]] - posed[a]).cross(posed[index[t + 2]] - posed[a]).length() * 0.5
		out[clampi(floori(uv2[a].x * 16.0), 0, 15)] += size
	return out


## The first segment outside the cut chain that mostly left, and whether the chain (below the struck segment) left.
func _taken(res: MeshSlicer.Result, cut: MeshSlicer.Cut, segment: int, stride: int) -> Vector2i:
	var keep: PackedFloat32Array = _areas(_skin_of(res.keep), cut.pose, stride)
	var off: PackedFloat32Array = _areas(_skin_of(res.off), cut.pose, stride)
	var chain: int = DismemberRules.chain_mask(segment)
	var other: int = -1
	var left: int = 1 if off[segment] > 0.0 else 0
	for s: int in range(DismemberRules.SEGMENTS):
		if (chain >> s) & 1 == 0:
			if off[s] > keep[s]:
				other = s
		elif s != segment and keep[s] > off[s]:
			left = 0
	return Vector2i(other, left)


## 200 random limb and neck cuts on each of five bodies: a cut that is accepted takes no other limb and not the head;
## one that would is refused (the game then cuts at the joint).
func test_a_limb_or_neck_cut_takes_no_other_limb() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 21
	var total: int = 0
	var refused: int = 0
	var strays: int = 0
	for body: String in FIVE:
		var r: Rigged = _load(body)
		var others: int = 0
		var body_refused: int = 0
		var body_strays: int = 0
		for i: int in range(LIMB_CUTS):
			_bend(r, rng)
			var segment: int = LIMB_SEGS[i % LIMB_SEGS.size()]
			var cut: MeshSlicer.Cut = _random_cut(r, rng, segment)
			var res: MeshSlicer.Result = MeshSlicer.slice_squaring(r.src, cut)
			total += 1
			body_strays += 1 if res.stray >= 0 else 0
			if not res.ok:
				body_refused += 1
				continue
			var taken: Vector2i = _taken(res, cut, segment, r.src.stride)
			others += 1 if taken.x >= 0 else 0
		refused += body_refused
		strays += body_strays
		print("[SLICE] %s: accepted cuts taking another limb %d; fallback %d of %d (%d for a stray part)" % [body, others,
				body_refused, LIMB_CUTS, body_strays])
		assert_eq(others, 0, "%s: accepted cuts that take another limb or the head" % body)
		r.root.free()
	print("[SLICE] limb and neck fallback share %.1f%% (stray %.1f%%)" % [100.0 * refused / total, 100.0 * strays / total])
	assert_true(float(refused) / float(total) < FALLBACK_MAX, "fallback %d of %d" % [refused, total])


## "Clean" is what a player would accept: the outline closed, the chain gone with the piece, the rest still on the body,
## and the cut face where it was wanted. Over all cuts, refused ones included.
func test_700_random_cuts_close_cleanly() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 7
	var total: int = 0
	var clean: int = 0
	var closed: int = 0
	var failed: int = 0
	var fans: int = 0
	var far: int = 0
	var wrong: int = 0
	var torso_total: int = 0
	var torso_clean: int = 0
	var times: Dictionary[String, PackedInt32Array] = {}
	for body: String in BODIES:
		var r: Rigged = _load(body)
		var body_clean: int = 0
		var by_segment: Dictionary[int, int] = {}
		for i: int in range(CUTS_PER_BODY):
			_bend(r, rng)
			var segment: int = SEGS[i % SEGS.size()]
			var cut: MeshSlicer.Cut = _random_cut(r, rng, segment)
			var res: MeshSlicer.Result = MeshSlicer.slice_squaring(r.src, cut)
			var torso: bool = segment == DismemberRules.TORSO
			var near: bool = res.cap_centre.distance_to(cut.centre) < (CAP_TORSO_M if torso else CAP_LIMB_M)
			var parts_right: bool = true
			if res.ok and not torso:
				var taken: Vector2i = _taken(res, cut, segment, r.src.stride)
				parts_right = taken.x < 0 and taken.y == 1
			elif res.ok:
				# the parted trunk: the head and arms leave, the legs stay
				var keep: PackedFloat32Array = _areas(_skin_of(res.keep), cut.pose, r.src.stride)
				var off: PackedFloat32Array = _areas(_skin_of(res.off), cut.pose, r.src.stride)
				parts_right = off[DismemberRules.HEAD] > keep[DismemberRules.HEAD]
				for leg: int in [DismemberRules.LEG_LO_L, DismemberRules.LEG_LO_R]:
					parts_right = parts_right and keep[leg] > off[leg]
			var good: bool = res.clean and near and parts_right
			total += 1
			closed += 1 if res.clean else 0
			clean += 1 if good else 0
			body_clean += 1 if good else 0
			torso_total += 1 if torso else 0
			torso_clean += 1 if torso and good else 0
			failed += 0 if res.ok else 1
			fans += 1 if res.fan_used else 0
			far += 1 if res.ok and not near else 0
			wrong += 1 if res.ok and not parts_right else 0
			if not good:
				by_segment[segment] = by_segment.get(segment, 0) + 1
			if not res.ok:
				continue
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
	print("[SLICE] clean %.1f%% (torso %d/%d), closed %.1f%%, refused %d, cap far %d, wrong parts %d, fan %d of %d; ms median/p95:%s" % [
			100.0 * clean / total, torso_clean, torso_total, 100.0 * closed / total, failed, far, wrong, fans, total, line])
	assert_true(float(clean) / float(total) >= CLEAN_MIN, "clean %d of %d" % [clean, total])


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
