extends TestCase
## Exact cuts, severing: seeded random sword and axe cuts on every human body and variant, at every limb segment, the neck
## and (as in Ire) the torso, on bent poses. A limb or neck cut never takes another limb; an accepted cut is closed, one
## that cannot be is refused (the game then cuts at the joint). The share of clean cuts is printed per body.

const SEGS: Array[int] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 0]
const WEAPONS: Array[StringName] = [&"wpn_sword", &"wpn_handaxe"]
const CUTS_EACH: int = 5                  # per segment and weapon
const BENT: Array[String] = ["upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r",
		"spine_02", "Head"]
const CAP_LIMB_M: float = 0.12
const CAP_TORSO_M: float = 0.25
const BODY_CLEAN_MIN: float = 0.90        # the worst body measured 92.7 (struck_c, neck), the brigand 99.5
const ALL_CLEAN_MIN: float = 0.975        # measured 98.9


class Rigged extends RefCounted:
	var root: Node
	var skeleton: Skeleton3D
	var map: SegmentMap
	var src: MeshSlicer.Source


## Every forged human body the listed enemies can wear.
static func bodies() -> Array[String]:
	var paths: Array[String] = []
	paths.append_array(YardFights.VILLAGER_BODIES)
	for id: StringName in ExactCuts.tuning().actor_ids:
		var actor: CombatActor = Content.actor(id).scene.instantiate() as CombatActor
		var arch: ArchetypeDef = Content.get_def(actor.archetype_id) as ArchetypeDef
		for path: String in arch.model_candidates:
			if ResourceLoader.exists(path):
				paths.append(path)
		for scene: PackedScene in arch.models:
			paths.append(scene.resource_path)
		actor.free()
	var out: Array[String] = []
	for path: String in paths:
		if path.begins_with("res://assets/forged/") and not out.has(path):
			out.append(path)
	out.sort()
	return out


func _load(path: String) -> Rigged:
	var out: Rigged = Rigged.new()
	out.root = (load(path) as PackedScene).instantiate()
	(Engine.get_main_loop() as SceneTree).root.add_child(out.root)
	out.skeleton = out.root.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var mi: MeshInstance3D = out.skeleton.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	out.map = SegmentMap.for_mesh(mi.mesh, mi.skin)
	out.src = MeshSlicer.read(MeshSlicer.with_rest(mi.mesh))
	return out


func _bend(r: Rigged, rng: RandomNumberGenerator) -> void:
	for bone_name: String in BENT:
		var b: int = r.skeleton.find_bone(bone_name)
		if b >= 0:
			var turn: Quaternion = Quaternion.from_euler(Vector3(rng.randf_range(-0.5, 0.5), rng.randf_range(-0.3, 0.3), rng.randf_range(-0.5, 0.5)))
			r.skeleton.set_bone_pose_rotation(b, r.skeleton.get_bone_rest(b).basis.get_rotation_quaternion() * turn)


## The plane of a drawn blade through `at`, as the game takes it: the sword's long blade swept mostly across, the axe's
## short edge mostly down, seen from an eye in front.
static func drawn_plane(rng: RandomNumberGenerator, weapon: StringName, at: Vector3) -> Plane:
	var eye: Vector3 = at + Vector3(rng.randf_range(-0.4, 0.4), rng.randf_range(0.0, 0.7), 1.2)
	var chop: bool = ExactCuts.tuning().chop_weapon_ids.has(weapon)
	var length: float = 0.1 if chop else 0.9
	var motion: Vector3 = Vector3(rng.randf_range(-0.6, 0.6), -1.0, rng.randf_range(-0.4, 0.4)) if chop \
			else Vector3(1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(-0.9, 0.6), rng.randf_range(-0.3, 0.3))
	motion = motion.normalized()
	var axis: Vector3 = Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(0.2, 1.0), -rng.randf_range(0.2, 1.0))
	if not chop:
		axis = motion.cross(Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3), 1.0))
	axis = (axis - motion * axis.dot(motion)).normalized()
	var base: Vector3 = at - axis * length * BladePlane.MOTION_AT
	var now: PackedVector3Array = PackedVector3Array([base, base + axis * length])
	var step: Vector3 = motion * 0.12
	return BladePlane.make(PackedVector3Array([now[0] - step, now[1] - step]), now, eye, Vector3.UP).plane


static func _areas(surface: Dictionary, pose: Array[Transform3D], stride: int) -> PackedFloat32Array:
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


## [another limb or the head left (limb and neck cuts) / the wrong half took the head or a leg (torso),
##  the whole chain below the struck segment left]
static func _parts(res: MeshSlicer.Result, cut: MeshSlicer.Cut, segment: int, stride: int) -> Array[bool]:
	var keep_skin: Dictionary = res.keep[0]
	var off_skin: Dictionary = res.off[0]
	var keep: PackedFloat32Array = _areas(keep_skin, cut.pose, stride)
	var off: PackedFloat32Array = _areas(off_skin, cut.pose, stride)
	if segment == DismemberRules.TORSO:
		var right: bool = off[DismemberRules.HEAD] > keep[DismemberRules.HEAD]
		for leg: int in [DismemberRules.LEG_LO_L, DismemberRules.LEG_LO_R]:
			right = right and keep[leg] > off[leg]
		return [not right, true]
	var chain: int = DismemberRules.chain_mask(segment)
	var other: bool = false
	var whole: bool = off[segment] > 0.0
	for s: int in range(DismemberRules.SEGMENTS):
		if (chain >> s) & 1 == 0:
			other = other or off[s] > keep[s]
		elif s != segment and keep[s] > off[s]:
			whole = false
	return [other, whole]


func test_random_sword_and_axe_cuts_on_every_body() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 41
	var total: int = 0
	var clean_total: int = 0
	var list: Array[String] = bodies()
	assert_true(list.size() >= 22, "%d bodies" % list.size())
	for path: String in list:
		var body: String = path.get_file().get_basename()
		var r: Rigged = _load(path)
		var n: int = 0
		var clean: int = 0
		var refused: int = 0
		var others: int = 0
		var open: int = 0
		var bad: Dictionary[int, int] = {}
		for segment: int in SEGS:
			for i: int in range(CUTS_EACH * WEAPONS.size()):
				var ends: PackedVector3Array = ExactBody.bone_line(r.skeleton, segment)
				if ends.is_empty():
					continue
				_bend(r, rng)
				ends = ExactBody.bone_line(r.skeleton, segment)
				var at: Vector3 = ends[0].lerp(ends[1], rng.randf_range(0.15, 0.85))
				var plane: Plane = drawn_plane(rng, WEAPONS[i % WEAPONS.size()], at)
				var cut: MeshSlicer.Cut = ExactBody.plan_cut(r.skeleton, ExactBody.pose_of(r.skeleton, r.map), plane, segment, at, 0)
				var res: MeshSlicer.Result = MeshSlicer.slice_squaring(r.src, cut)
				n += 1
				var good: bool = false
				if not res.ok:
					refused += 1
				else:
					open += 1 if res.loops == 0 or res.max_gap > MeshSlicer.MAX_GAP_M else 0
					var parts: Array[bool] = _parts(res, cut, segment, r.src.stride)
					others += 1 if parts[0] and segment != DismemberRules.TORSO else 0
					var reach: float = CAP_TORSO_M if segment == DismemberRules.TORSO else CAP_LIMB_M
					good = res.clean and res.cap_centre.distance_to(cut.centre) < reach and not parts[0] and parts[1]
				clean += 1 if good else 0
				if not good:
					bad[segment] = bad.get(segment, 0) + 1
		total += n
		clean_total += clean
		print("[SEVER] %s: clean %.1f%% (%d/%d), refused %d, unclean by segment %s" % [body, 100.0 * clean / n, clean, n, refused, bad])
		assert_eq(others, 0, "%s: accepted limb or neck cuts that take another limb or the head" % body)
		assert_eq(open, 0, "%s: accepted cuts left open" % body)
		assert_true(float(clean) / float(n) >= BODY_CLEAN_MIN, "%s: clean %d of %d" % [body, clean, n])
		r.root.free()
	print("[SEVER] all: clean %.1f%% (%d/%d)" % [100.0 * clean_total / total, clean_total, total])
	assert_true(float(clean_total) / float(total) >= ALL_CLEAN_MIN, "all: clean %d of %d" % [clean_total, total])
