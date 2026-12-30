class_name Dismemberment
extends Node
## Dismemberment of one actor (architecture.md 6.4). A child node named "Dismemberment" of the actor, beside its
## Skeleton3D (the body MeshInstance3D is found under it: one mesh, one surface, UV2 as in the architecture).
##
## Integration surface for the AI: `get_node_or_null("Dismemberment")`, then `on_hit(info, result)` for every applied hit.
## Signals: `severed(segment)` per cut, `killed_by_sever` when the head (or, by an execution, the waist) comes off. `execute(kind)` is for the player-side
## executions during Ire (kinds in DismemberRules: decapitate, dismember_limbs).
##
## A cut sets the bits of the segment and everything below it on the body (DismemberGuard.apply_mask), parts the
## limb as a second instance of the mesh with `keep_only` on a RigidBody3D (SeveredLimb: skinned copy frozen in the pose of
## the cut), sprays the stump (BloodFx.spray), pools blood, and plays hit_bone and blood_splat.

signal severed(segment: int)
signal cutting                              # just before the pose of a cut is read: whoever poses bones after the animation writes them now
signal killed_by_sever

## The actor's definition: age group and faction decide whether it can be cut (children never). If empty the parent's
## `actor_def` property is used; with neither, the actor counts as an adult villager if its mesh has more than one segment.
@export var actor_def: ActorDef
## Where limbs are put; default: the parent of the actor.
@export var limb_parent_path: NodePath

var tuning: DismemberTuning
var severed_mask: int = 0
var exact_mask: int = 0        # of severed_mask: segments cut exactly (ExactBody): the mesh itself is cut, nothing is hidden for them
var mesh_cut: bool = false      # the body's mesh was cut exactly (it has cut faces of its own)
var dead_by_sever: bool = false
var limbs_made: int = 0

var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _map: SegmentMap
var _bind_bone: PackedInt32Array = PackedInt32Array()   # bind index -> skeleton bone index
var _bound: bool = false
var _mute_cues: bool = false


func _ready() -> void:
	if not _bound:
		bind_auto()


## Binds to an explicit skeleton and body mesh (tests, odd actor scenes).
func bind(skeleton: Skeleton3D, body: MeshInstance3D) -> bool:
	_skeleton = skeleton
	_body = body
	_bound = false
	if skeleton == null or body == null or body.mesh == null or body.skin == null:
		push_warning("Dismemberment: needs a Skeleton3D and a skinned body mesh")
		return false
	tuning = DismemberGuard.tuning()
	ExactBody.finish_warm(body.mesh)            # a body that comes while it is being read ahead: not read a second time
	_map = SegmentMap.for_mesh(body.mesh, body.skin)
	_bind_bone.resize(_map.bind_names.size())
	for i: int in range(_map.bind_names.size()):
		_bind_bone[i] = skeleton.find_bone(_map.bind_names[i])
	_bound = true
	return true


## Finds the Skeleton3D and its skinned MeshInstance3D under the parent.
func bind_auto() -> bool:
	var root: Node = get_parent()
	if root == null:
		return false
	var mi: MeshInstance3D = skinned_body(root)
	if mi != null:
		return bind(mi.get_parent() as Skeleton3D, mi)
	return false


## The mesh `bind_auto` takes under `root`: the first skinned one that is a Skeleton3D's child, nearest first; null without one.
static func skinned_body(root: Node) -> MeshInstance3D:
	var todo: Array[Node] = [root]
	while not todo.is_empty():
		var current: Node = todo.pop_front()
		if current is Skeleton3D:
			for c: Node in current.get_children():
				var mi: MeshInstance3D = c as MeshInstance3D
				if mi != null and mi.skin != null:
					return mi
		todo.append_array(current.get_children())
	return null


func is_bound() -> bool:
	return _bound


## The body mesh was cut exactly: take the new one's map (made with the cut; read from the mesh when not).
func rebind_cut(map: SegmentMap = null) -> void:
	mesh_cut = true
	_map = map if map != null else SegmentMap.of_own(_body.mesh, _body.skin)
	_body.mesh.set_meta(SegmentMap.OWN, _map)         # BloodFx asks for it at the next ordinary blow


## An exact cut that was booked and will never be applied (the actor leaves the tree): its segments are hidden at the joint.
func drop_exact(bits: int) -> void:
	exact_mask &= ~bits
	DismemberGuard.apply_mask(_body, physical_mask())


func segment_map() -> SegmentMap:
	return _map


# ------------------------------------------------------------------------------------------------ the hit
## Call for every applied hit. Severs when DismemberRules says so and the guard allows.
func on_hit(info: HitInfo, result: HitResult) -> void:
	if not _bound or info == null or result == null:
		return
	var list: Array[int] = DismemberRules.candidates(result.part)
	var dists: Array[float] = []
	for s: int in list:
		dists.append(info.point.distance_to(_segment_world_centre(s)))
	var seg: int = DismemberRules.decide(info, result, severed_mask, dists)
	if seg == DismemberRules.NONE:
		return
	sever(seg, info, result.damage_dealt)


## An execution during Ire (decapitate, dismember_limbs, bisect). `direction` = the way the blow goes (empty: outward).
## Returns true when at least one segment came off.
func execute(kind: StringName, direction: Vector3 = Vector3.ZERO) -> bool:
	var info: HitInfo = HitInfo.new()
	info.is_ire = true
	info.kind = Enums.MoveKind.EXECUTION
	info.tags = Enums.TAG_SLASH
	info.direction = direction
	var any: bool = false
	for seg: int in DismemberRules.execution_segments(kind):
		if sever(seg, info, 60.0):
			any = true
			_mute_cues = true                           # one bone crack and one splash for the whole execution
	_mute_cues = false
	return any


## Cuts `segment` and everything below it. `info` null counts as an Ire cut: a test hook, the game always passes the blow
## (a blow that is not Ire never gets here: PlayerExecution checks Soul.is_in_ire() at the strike).
func sever(segment: int, info: HitInfo = null, damage: float = 40.0) -> bool:
	if not _bound or not DismemberRules.can_cut(segment):
		return false
	var hit: HitInfo = info
	if hit == null:
		hit = HitInfo.new()
		hit.is_ire = true
	if not DismemberGuard.can_sever_kind(_age(), _faction(), hit):
		return false
	if (_map.present_mask & DismemberRules.bit(segment)) == 0:
		return false
	var new_bits: int = DismemberRules.chain_mask(segment) & _map.present_mask & ~physical_mask()
	if (new_bits & DismemberRules.bit(segment)) == 0:
		return false   # this segment is gone already
	var parent_seg: int = DismemberRules.PARENT[segment]
	var rng: RandomNumberGenerator = Rng.stream(tuning.rng_stream)
	cutting.emit()
	var pose: Array[Transform3D] = _bind_matrices()
	severed_mask |= new_bits
	exact_mask &= ~new_bits
	DismemberGuard.apply_mask(_body, physical_mask())
	var dir: Vector3 = hit.direction
	if dir.length() < 0.001:
		dir = (_segment_world_centre(segment) - _segment_world_centre(parent_seg)).normalized()
	var limb: SeveredLimb = _spawn_limb(segment, new_bits, pose, dir, damage, rng)
	_gore(segment, parent_seg, limb, pose)
	severed.emit(segment)
	if DismemberRules.kills(segment) and not dead_by_sever:
		dead_by_sever = true
		killed_by_sever.emit()
	return true


# ------------------------------------------------------------------------------------------------ exact cuts (trial)
## Books an exact cut of `segment` (the mesh is cut by ExactBody): the same gate, bits, signals and consequences as a cut
## at the joint, without hiding anything. Returns the bits newly gone, 0 when refused.
func mark_exact(segment: int, info: HitInfo, killed: bool) -> int:
	if not _bound or not DismemberRules.can_cut(segment):
		return 0
	if not DismemberGuard.can_sever_kind(_age(), _faction(), info) and not DismemberGuard.can_sever_trial(_age(), _faction(), info, killed):
		return 0
	if (_map.present_mask & DismemberRules.bit(segment)) == 0 or (severed_mask & DismemberRules.bit(segment)) != 0:
		return 0
	var new_bits: int = DismemberRules.chain_mask(segment) & _map.present_mask & ~severed_mask
	cutting.emit()                                        # before the caller reads the pose of the cut
	severed_mask |= new_bits
	exact_mask |= new_bits
	severed.emit(segment)
	if DismemberRules.kills(segment) and not dead_by_sever:
		dead_by_sever = true
		killed_by_sever.emit()
	return new_bits


## The fallback of a failed exact cut: the booked segment comes off at its joint after all.
func sever_at_joint(segment: int, bits: int, direction: Vector3, damage: float, bone_rung: bool = false) -> void:
	var rng: RandomNumberGenerator = Rng.stream(tuning.rng_stream)
	var pose: Array[Transform3D] = _bind_matrices()
	exact_mask &= ~bits
	DismemberGuard.apply_mask(_body, physical_mask())
	var dir: Vector3 = direction
	var parent_seg: int = DismemberRules.PARENT[segment]
	if dir.length() < 0.001:
		dir = (_segment_world_centre(segment) - _segment_world_centre(parent_seg)).normalized()
	var limb: SeveredLimb = _spawn_limb(segment, bits, pose, dir, damage, rng)
	_gore(segment, parent_seg, limb, pose, bone_rung)


## The segments that are hidden on the body mesh (cut at a joint).
func physical_mask() -> int:
	return severed_mask & ~exact_mask


func skeleton() -> Skeleton3D:
	return _skeleton


func body_mesh() -> MeshInstance3D:
	return _body


func definition() -> ActorDef:
	return _def()


func limb_parent() -> Node:
	return _limb_parent()


## A posed copy of the body's skeleton carrying `mesh` (null: the body's own mesh).
func copy_rig(mesh: Mesh = null) -> Skeleton3D:
	var rig: Skeleton3D = _copy_skeleton()
	if mesh != null:
		(rig.get_child(0) as MeshInstance3D).mesh = mesh
	return rig


func _age() -> Enums.AgeGroup:
	var def: ActorDef = _def()
	if def != null:
		return def.age_group
	return Enums.AgeGroup.ADULT if _map.is_segmented() else Enums.AgeGroup.CHILD


func _faction() -> Enums.Faction:
	var def: ActorDef = _def()
	return def.faction if def != null else Enums.Faction.VILLAGE


func _def() -> ActorDef:
	if actor_def != null:
		return actor_def
	var p: Node = get_parent()
	if p != null:
		var raw: Variant = p.get(&"actor_def")
		if raw is ActorDef:
			var found: ActorDef = raw
			return found
	return null


# ------------------------------------------------------------------------------------------------ geometry
## Per bind: skeleton-space matrix of that bind in the current pose (bone global pose x bind pose).
func _bind_matrices() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in range(_bind_bone.size()):
		var b: int = _bind_bone[i]
		if b < 0:
			out.append(Transform3D.IDENTITY)
		else:
			out.append(_skeleton.get_bone_global_pose(b) * _map.bind_pose(i))
	return out


func _segment_world_centre(segment: int) -> Vector3:
	if segment < 0 or segment >= DismemberRules.SEGMENTS:
		return _skeleton.global_position
	var bi: int = _map.main_bind[segment]
	var local: Vector3 = _map.centre[segment]
	if bi < 0:
		return _skeleton.global_transform * local
	var b: int = _bind_bone[bi]
	if b < 0:
		return _skeleton.global_transform * local
	return _skeleton.global_transform * (_skeleton.get_bone_global_pose(b) * (_map.bind_pose(bi) * local))


## World position of the CPU-skinned vertex `v` (skeleton space matrices in `pose`).
func _posed(v: int, pose: Array[Transform3D]) -> Vector3:
	var out: Vector3 = Vector3.ZERO
	var total: float = 0.0
	for j: int in range(_map.stride):
		var idx: int = v * _map.stride + j
		var w: float = _map.weights[idx] if idx < _map.weights.size() else 0.0
		if w <= 0.0:
			continue
		var bi: int = _map.bones[idx]
		if bi >= pose.size():
			continue
		out += (pose[bi] * _map.vertices[v]) * w
		total += w
	if total <= 0.0:
		return _map.vertices[v]
	return out / total


func _spawn_limb(segment: int, bits: int, pose: Array[Transform3D], dir: Vector3, damage: float, rng: RandomNumberGenerator) -> SeveredLimb:
	# frame: the bone of the cut segment, in the world
	var frame_bind: int = _map.main_bind[segment]
	var frame: Transform3D = _skeleton.global_transform
	if frame_bind >= 0:
		frame = _skeleton.global_transform * pose[frame_bind]
	var basis: Basis = frame.basis.orthonormalized()
	var lo: Vector3 = Vector3(INF, INF, INF)
	var hi: Vector3 = Vector3(-INF, -INF, -INF)
	var inv: Basis = basis.inverse()
	for v: int in range(_map.vertex_count):
		if ((bits >> _map.seg_of[v]) & 1) == 0:
			continue
		var p: Vector3 = inv * (_skeleton.global_transform * _posed(v, pose))
		lo = lo.min(p)
		hi = hi.max(p)
	if lo.x == INF:
		lo = Vector3.ZERO
		hi = Vector3.ZERO
	var mid: Vector3 = (lo + hi) * 0.5
	var body_xf: Transform3D = Transform3D(basis, basis * mid)
	var mass_kg: float = 0.0
	for s: int in range(DismemberRules.SEGMENTS):
		if ((bits >> s) & 1) == 1 and s < tuning.segment_mass_kg.size():
			mass_kg += tuning.segment_mass_kg[s]
	var rig: Skeleton3D = _copy_skeleton()
	var mesh: MeshInstance3D = rig.get_child(0) as MeshInstance3D
	mesh.set_instance_shader_parameter(&"keep_only", bits)
	var limb: SeveredLimb = SeveredLimb.new()
	limb.reduced_gore = DismemberGuard.reduced_gore
	limb.setup(segment, bits, rig, mesh, hi - lo, mass_kg, tuning)
	var parent: Node = _limb_parent()
	parent.add_child(limb)
	limb.global_transform = body_xf
	# the rig sits where the body's skeleton sits, seen from the limb body
	rig.transform = body_xf.affine_inverse() * _skeleton.global_transform
	limb.linear_velocity = DismemberRules.launch_velocity(dir, damage, rng, tuning)
	limb.angular_velocity = DismemberRules.launch_spin(rng, tuning)
	limbs_made += 1
	DismemberGuard.register(limb)
	return limb


## A Skeleton3D with the bones and the current pose of the body's, carrying a copy of the body mesh (and its blood).
func _copy_skeleton() -> Skeleton3D:
	var rig: Skeleton3D = Skeleton3D.new()
	rig.name = "Skeleton3D"
	for i: int in range(_skeleton.get_bone_count()):
		rig.add_bone(_skeleton.get_bone_name(i))
	for i: int in range(_skeleton.get_bone_count()):
		rig.set_bone_parent(i, _skeleton.get_bone_parent(i))
		rig.set_bone_rest(i, _skeleton.get_bone_rest(i))
		rig.set_bone_pose_position(i, _skeleton.get_bone_pose_position(i))
		rig.set_bone_pose_rotation(i, _skeleton.get_bone_pose_rotation(i))
		rig.set_bone_pose_scale(i, _skeleton.get_bone_pose_scale(i))
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = _body.mesh
	mi.skin = _body.skin
	mi.layers = _body.layers
	mi.skeleton = NodePath("..")
	mi.material_override = _body.material_override
	if _body.material_override == null:
		if mesh_cut:                                      # a body cut exactly: its old cut faces stay with it
			mi.set_surface_override_material(0, _body.get_active_material(0))
			var unseen: StandardMaterial3D = StandardMaterial3D.new()
			unseen.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			unseen.albedo_color = Color(0.0, 0.0, 0.0, 0.0)
			for s: int in range(1, _body.mesh.get_surface_count()):
				mi.set_surface_override_material(s, unseen)
		else:
			mi.material_override = _body.get_active_material(0)
	mi.cast_shadow = _body.cast_shadow
	mi.custom_aabb = AABB(Vector3(-2.5, -1.0, -2.5), Vector3(5.0, 3.5, 5.0))
	rig.add_child(mi)
	for key: StringName in [&"blood_amount", &"blood_dry", Gaze.EYES]:
		var val: Variant = _body.get_instance_shader_parameter(key)
		if val != null:
			mi.set_instance_shader_parameter(key, val)
	return rig


func _limb_parent() -> Node:
	if not limb_parent_path.is_empty():
		var n: Node = get_node_or_null(limb_parent_path)
		if n != null:
			return n
	var actor: Node = get_parent()
	if actor != null and actor.get_parent() != null:
		return actor.get_parent()
	return actor


# ------------------------------------------------------------------------------------------------ gore
func _gore(segment: int, parent_seg: int, limb: SeveredLimb, pose: Array[Transform3D], bone_rung: bool = false) -> void:
	if DismemberGuard.reduced_gore:
		return
	var world_pos: Vector3 = _stump_world(segment, parent_seg, pose)
	if not _mute_cues:
		if not bone_rung:
			Audio.play_cue(&"hit_bone", world_pos)
		Audio.play_cue(&"blood_splat", world_pos)
	# the stump on the body: a bone attachment on the parent segment follows the (falling) body
	var pb: int = _map.main_bind[parent_seg] if parent_seg >= 0 else -1
	var k_body: int = SegmentMap.key_of(parent_seg, segment)
	if pb >= 0 and _bind_bone[pb] >= 0 and _map.cap_pos.has(k_body):
		var att: BoneAttachment3D = BoneAttachment3D.new()
		att.name = "Stump_%d" % segment
		att.bone_name = _skeleton.get_bone_name(_bind_bone[pb])
		_skeleton.add_child(att)
		var local_pos: Vector3 = _map.bind_pose(pb) * _map.cap_pos[k_body]
		var local_dir: Vector3 = (_map.bind_pose(pb).basis * _map.cap_dir[k_body]).normalized()
		BloodFx.spray(att, local_pos, local_dir, tuning.spray_body_s)
		get_tree().create_timer(tuning.spray_body_s + 1.0).timeout.connect(att.queue_free)
	BloodFx.pool(world_pos, tuning.pool_body_radius_m)
	# the stump on the limb
	var k_limb: int = SegmentMap.key_of(segment, parent_seg)
	var lb: int = _map.main_bind[segment]
	if lb >= 0 and _map.cap_pos.has(k_limb) and limb != null:
		var wp: Vector3 = _skeleton.global_transform * (pose[lb] * _map.cap_pos[k_limb])
		var wd: Vector3 = ((_skeleton.global_transform.basis * pose[lb].basis) * _map.cap_dir[k_limb]).normalized()
		BloodFx.spray(limb, limb.to_local(wp), limb.global_transform.basis.inverse() * wd, tuning.spray_limb_s)
		limb.landed.connect(_on_limb_landed)


func _stump_world(segment: int, parent_seg: int, pose: Array[Transform3D]) -> Vector3:
	var k: int = SegmentMap.key_of(segment, parent_seg)
	var lb: int = _map.main_bind[segment]
	if lb >= 0 and _map.cap_pos.has(k):
		return _skeleton.global_transform * (pose[lb] * _map.cap_pos[k])
	return _segment_world_centre(segment)


func _on_limb_landed(limb: SeveredLimb) -> void:
	if not DismemberGuard.reduced_gore:
		BloodFx.pool(limb.global_position + Vector3.UP * 0.3, tuning.pool_limb_radius_m)
