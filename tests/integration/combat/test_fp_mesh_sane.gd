extends TestCase
## P3-K: the arm mesh does not break on big swings (spikes, shards and stray triangles on the forearm and the sleeve in the playtest of the heavy
## raises of the club and the axe). Every light and heavy move of every melee weapon is played through the real rig; every few frames the mesh is
## skinned on the CPU and no sampled edge may be stretched past MAX_STRETCH times its rest length, and no sampled vertex may be further from where
## its strongest bone alone would carry it than MAX_BLEND_M (the bones agree about where a vertex is).

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const MAX_STRETCH: float = 3.0       # before P3-K the wrist spiked to 4.1; P3-V: the arms of P3-V keep every edge under the old bound again
const MAX_BLEND_M: float = 0.06
const VERTEX_STEP: int = 3
const SAMPLE_EVERY: int = 3
const NONE: Array[StringName] = []
const MELEE: Array[StringName] = [&"wpn_knife", &"wpn_pitchfork", &"wpn_club", &"wpn_handaxe", &"wpn_sword"]

var _root: Node
var _tree: SceneTree
var _p: Player
var _surfaces: Array[Dictionary] = []     # per surface: verts, bones, weights, indices (sampled edges), rest edge lengths
var _bind: Array[Transform3D] = []        # per skeleton bone: inverse bind (skin space -> bone space at rest)
var _bind_of: PackedInt32Array = PackedInt32Array()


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
	var post: TrainingPost = arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 1.3)
	_p.set_look(0.0, deg_to_rad(-6.0))
	_p.feed(PlayerCommand.new())
	_p.combat.equip_slot(slot)
	_p.combat.rig.interpolate_bones = false
	for i: int in range(45):
		await _tree.physics_frame
	_prepare()


func _prepare() -> void:
	var arms: FpArms = _p.combat.rig.arms
	var mi: MeshInstance3D = arms.mesh
	var sk: Skeleton3D = arms.skeleton
	var skin: Skin = mi.skin
	_surfaces = []
	_bind = []
	_bind.resize(sk.get_bone_count())
	for k: int in range(sk.get_bone_count()):
		_bind[k] = Transform3D.IDENTITY
	_bind_of = PackedInt32Array()
	for k: int in range(skin.get_bind_count()):
		var bone: int = skin.get_bind_bone(k)
		if bone < 0:
			bone = sk.find_bone(skin.get_bind_name(k))
		_bind[bone] = skin.get_bind_pose(k)
	for s: int in range(mi.mesh.get_surface_count()):
		var arr: Array = mi.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var edges: PackedInt32Array = PackedInt32Array()
		var rest_len: PackedFloat32Array = PackedFloat32Array()
		for t: int in range(0, idx.size() - 2, 3 * VERTEX_STEP):
			for e: int in range(3):
				var a: int = idx[t + e]
				var b: int = idx[t + (e + 1) % 3]
				edges.append(a)
				edges.append(b)
				rest_len.append(verts[a].distance_to(verts[b]))
		_surfaces.append({"verts": verts, "bones": arr[Mesh.ARRAY_BONES], "weights": arr[Mesh.ARRAY_WEIGHTS], "edges": edges, "rest": rest_len})


func _skinned(s: int, i: int) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var d: Dictionary = _surfaces[s]
	var verts: PackedVector3Array = d["verts"]
	var bones: PackedInt32Array = d["bones"]
	var weights: PackedFloat32Array = d["weights"]
	var out: Vector3 = Vector3.ZERO
	for j: int in range(4):
		var w: float = weights[i * 4 + j]
		if w > 0.0:
			var b: int = bones[i * 4 + j]
			out += (sk.get_bone_global_pose(b) * _bind[b] * verts[i]) * w
	return out


## The vertex carried by its strongest bone alone.
func _rigid(s: int, i: int) -> Vector3:
	var arms: FpArms = _p.combat.rig.arms
	var sk: Skeleton3D = arms.skeleton
	var d: Dictionary = _surfaces[s]
	var verts: PackedVector3Array = d["verts"]
	var bones: PackedInt32Array = d["bones"]
	var weights: PackedFloat32Array = d["weights"]
	var best: int = 0
	for j: int in range(1, 4):
		if weights[i * 4 + j] > weights[i * 4 + best]:
			best = j
	var b: int = bones[i * 4 + best]
	return sk.get_bone_global_pose(b) * _bind[b] * verts[i]


var _worst_stretch: float = 0.0
var _worst_blend: float = 0.0
var _where: String = ""


func _measure(tag: String) -> void:
	for s: int in range(_surfaces.size()):
		var d: Dictionary = _surfaces[s]
		var edges: PackedInt32Array = d["edges"]
		var rest: PackedFloat32Array = d["rest"]
		var cache: Dictionary[int, Vector3] = {}
		for e: int in range(rest.size()):
			var a: int = edges[e * 2]
			var b: int = edges[e * 2 + 1]
			if rest[e] < 0.004:
				continue
			if not cache.has(a):
				cache[a] = _skinned(s, a)
			if not cache.has(b):
				cache[b] = _skinned(s, b)
			var pa: Vector3 = cache[a]
			var pb: Vector3 = cache[b]
			var ratio: float = pa.distance_to(pb) / rest[e]
			if ratio > _worst_stretch:
				_worst_stretch = ratio
				var wts: PackedFloat32Array = d["weights"]
				var bns: PackedInt32Array = d["bones"]
				var sk: Skeleton3D = _p.combat.rig.arms.skeleton
				_where = "%s surface %d edge %d (%d-%d) rest %.4f w_a %s bones %s %s w_b %s bones %s %s" % [tag, s, e, a, b, rest[e], str(wts.slice(a * 4, a * 4 + 2)), sk.get_bone_name(bns[a * 4]), sk.get_bone_name(bns[a * 4 + 1]), str(wts.slice(b * 4, b * 4 + 2)), sk.get_bone_name(bns[b * 4]), sk.get_bone_name(bns[b * 4 + 1])]
		for v: int in cache.keys():
			var blend: float = cache[v].distance_to(_rigid(s, v))
			if blend > _worst_blend:
				_worst_blend = blend
				if blend > MAX_BLEND_M:
					_where = "%s blend surface %d vertex %d" % [tag, s, v]


func _play(frames: int, tag: String, held: Array[StringName]) -> void:
	for i: int in range(frames):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held if i < 2 else NONE))
		await _tree.physics_frame
		if i % SAMPLE_EVERY == 0:
			_measure("%s@%d" % [tag, i])


func test_no_spikes_on_any_swing() -> void:
	var atk: Array[StringName] = [InputActions.ATTACK]
	var blk: Array[StringName] = [InputActions.BLOCK]
	for slot: int in range(MELEE.size()):
		await _setup(slot)
		var id: StringName = _p.combat.weapon.id
		_worst_stretch = 0.0
		_worst_blend = 0.0
		_where = ""
		await _play(100, "light-chain", atk)
		await _play(60, "rest", NONE)
		await _play(45, "heavy", atk)
		await _play(45, "release", NONE)
		await _play(80, "recover", NONE)
		await _play(30, "guard", blk)
		print("[P3K] mesh %s worst stretch %.2f worst blend %.3f at %s" % [id, _worst_stretch, _worst_blend, _where])
		assert_true(_worst_stretch <= MAX_STRETCH, "%s: an edge of the arm mesh is stretched %.2f times (at %s)" % [id, _worst_stretch, _where])
		assert_true(_worst_blend <= MAX_BLEND_M, "%s: a vertex is %.3f m from where its strongest bone carries it (at %s)" % [id, _worst_blend, _where])
		after_each()
		await _tree.physics_frame


## Blood sticks to the hands by the map of their skin, which needs the segment ids in UV2. It is read before anybody is struck: read at the first
## blow, the picture stood still for a tenth of a second.
func test_the_skin_is_ready_for_blood() -> void:
	SegmentMap.clear_cache()
	await _setup(0)
	var mesh: ArrayMesh = _p.combat.rig.arms.mesh.mesh as ArrayMesh
	assert_true(mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV2 != 0, "the arms have no segment ids")
	for i: int in range(600):
		if SegmentMap.cached(mesh):
			break
		await _tree.process_frame
	assert_true(SegmentMap.cached(mesh), "the map of the skin was not read ahead")
	assert_true(not SegmentMap.for_mesh(mesh, _p.combat.rig.arms.mesh.skin).patch_bind.is_empty(), "it finds no skin for the blood")
