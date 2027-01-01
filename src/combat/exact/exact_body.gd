class_name ExactBody
extends Node
## The exact wounds and cuts of one actor (trial "exact cuts"): a child "ExactBody" made on the first arming-sword hit.
## `on_hit` turns a blow (BladePlane.Blow) into a wound on the skin at once: a gash along the drawn blade, a puncture per
## point, or a crushed patch, and, when the blow severs,
## has MeshSlicer cut the mesh on a worker thread and applies the result on the first tick it is
## ready, without waiting for it.

const NAME: String = "ExactBody"
const WARM_NAME: String = "ExactWarm"
const WARM_S: float = 0.5
const LIGHT: String = "_light"           # a body's glb may have a lighter sibling "<name>_light.glb": cuts use that one
const BONE_OF: Array[Array] = [
	["spine_01", "neck_01"], ["neck_01", "Head"], ["pelvis", "spine_01"],
	["upperarm_l", "lowerarm_l"], ["lowerarm_l", "hand_l"], ["hand_l", "middle_01_l"],
	["upperarm_r", "lowerarm_r"], ["lowerarm_r", "hand_r"], ["hand_r", "middle_01_r"],
	["thigh_l", "calf_l"], ["calf_l", "foot_l"], ["thigh_r", "calf_r"], ["calf_r", "foot_r"]]
const SKULL_M: float = 0.18              # the head reaches this far past the Head joint
const BROKEN_META: StringName = &"exact_broken_limbs"   # on the actor: segment -> its ExactBrokenLimb (read it for a fall)
const LIMB_SEGMENTS: Array[int] = [DismemberRules.ARM_UP_L, DismemberRules.ARM_LO_L, DismemberRules.ARM_UP_R,
		DismemberRules.ARM_LO_R, DismemberRules.LEG_UP_L, DismemberRules.LEG_LO_L, DismemberRules.LEG_UP_R, DismemberRules.LEG_LO_R]
const BONY: Array[int] = [DismemberRules.HEAD, DismemberRules.ARM_LO_L, DismemberRules.ARM_LO_R, DismemberRules.LEG_LO_L,
		DismemberRules.LEG_LO_R]                                          # bone close under the skin: a heavy club splits it
const GASH_REACH_M: float = 0.35         # skin farther than this from the blow is not wounded
const GASH_STEP_M: float = 0.04
const GASH_JUMP_M: float = 0.12          # a gash does not step from one surface to another this far behind it
const GASH_LOWER_M: float = 0.02         # a torso gash that would lie above the chest's top is tried this much lower ...
const GASH_LOWER_TRIES: int = 5          # ... at most this many times
const WEDGE_SKIN_M: float = 0.05         # a wedge's point is looked for on skin this far in front of its line or behind it
const WEDGE_EDGE_M: float = 0.1          # ... on triangles with a corner this much farther off than the wedge reaches
const RUN_SLACK_M: float = 0.001         # a run's box at rest is taken this much wider (rounding)
const ON_BODY_MARGIN_M: float = 0.05
const COVER_GROUP: int = 12              # triangles with one box round them in a search for what lies in the way
var under_gear: int = 0                # wounds that fell wholly under gear (for tests only)
var moved_m: float = 0.0               # how far the last wound under gear was moved (for tests only)
var cover_tests: int = 0               # triangles tried in looking for gear and flesh in the way (for tests only)
const RAY_BACK_M: float = 0.6            # a shot is followed from this far before the point where it met the hit zone
const SPIKE_MARGIN_M: float = 0.08         # past the spikes' spread: what a spike's ray is still tried against
const AIM_OVER_NECK_M: float = 0.02      # an aimed head blow lands this far above the neck joint or higher
const BESIDE_M: float = 0.1              # the hit zones are wider than the body: a point passing this near still marks it
# a fork that no drawn tine touched is shifted onto the body (`_shifted`): cells of this size, at most this far, this much
# farther than it must for one tine more, looking this far along the shaft either way
const SHIFT_CELL_M: float = 0.012
const SHIFT_MOST_M: float = 0.6
const SHIFT_MORE_M: float = 0.25
const SHIFT_DEEP_M: float = 0.25             # (a tine's length: the tips of one fork land no deeper apart)
const NUDGES: Array[Vector2] = [Vector2.ZERO, Vector2(0.5, 0.0), Vector2(-0.5, 0.0), Vector2(0.0, 0.5), Vector2(0.0, -0.5)]

## Microseconds of each stage of every exact hit, newest last (read for the frame cost).
static var stats: Dictionary[String, PackedInt32Array] = {}


class Job extends RefCounted:
	var src: MeshSlicer.Source
	var cut: MeshSlicer.Cut
	var result: MeshSlicer.Result
	var segment: int = -1
	var bits: int = 0
	var torso: bool = false
	var direction: Vector3 = Vector3.ZERO
	var damage: float = 0.0
	var task: int = -1
	var ticks: int = 0
	var bone_rung: bool = false          # the blow has sounded the bone already
	var killed: bool = false
	var burst: Crush = null              # gore Extreme: the head the club takes apart, nothing is made of it

	func run() -> void:
		result = MeshSlicer.slice_squaring(src, cut)


## A club's blow worked out on a worker thread, in two tasks: first the skin in its pose and the wound, which is shown by the
## next tick, then the dent and a break, shown when ready. `planner` is an ExactBody outside the tree that sees the body as it stood when the blow was counted (no node is read off the main thread).
class Crush extends RefCounted:
	var planner: ExactBody
	var src: MeshSlicer.Source
	var pose: Array[Transform3D] = []
	var to_skel: Transform3D
	var found: Anchor
	var struck: Array[int] = []
	var blow: BladePlane.Blow
	var info: HitInfo
	var result: HitResult
	var struck_gear: ExactWound = null
	var made: ExactWound = null
	var again: bool = false
	var by: ExactWound = null            # where the body is pushed in (the wound, or the gear over the place)
	var segment: int = -1
	var smash: Smash = null
	var burst: bool = false              # gore Extreme: a killing heavy blow to the head of one who dies of it
	var shown: bool = false              # the wound is: `task` is now the dent's
	var frame: int = 0                   # the physics frame it was struck on
	var struck_ms: int = 0               # ... and the clock then
	var task: int = -1
	var usec: int = 0

	func run() -> void:
		var start: int = Time.get_ticks_usec()
		planner._work(self)
		usec = Time.get_ticks_usec() - start

	func run_dent() -> void:
		var start: int = Time.get_ticks_usec()
		smash = planner._plan_smash(src, by, info, result, segment, to_skel)
		if smash != null:
			MeshSlicer.index_runs(smash.src)          # here, not in the first cut of the dented body (it has a deadline)
			smash.src.follow(src)                     # its blocks, for the next blow on it
		usec = Time.get_ticks_usec() - start


## A broken limb, worked out: what ExactBrokenLimb is given.
class Break extends RefCounted:
	var segment: int = -1
	var bone: int = -1
	var child: int = -1
	var point: Vector3 = Vector3.ZERO
	var turn: Basis = Basis.IDENTITY
	var angle_deg: float = 0.0
	var bend: ExactDent.Bend
	var front: Vector3 = Vector3.BACK
	var tear: ExactWound = null


## The geometry of a club blow, worked out: the body's new skin and the limb it broke.
class Smash extends RefCounted:
	var src: MeshSlicer.Source
	var map: SegmentMap
	var broke: Break = null


## What `prewarm` reads of one body mesh, read ahead of the body (AmbushWarmup) without a long frame: the sums run on
## worker tasks on plain arrays, and each `step` on the main thread does one engine call. What is cached meanwhile is left alone.
class Warm extends RefCounted:
	var source: Mesh
	var skin: Skin
	var map_only: bool = false                     # a mesh that is never cut: only its map
	const LAST: int = 7
	var _stage: int = 0
	var _task: int = -1
	var _surfaces: Array[Array] = []
	var _map: SegmentMap = null
	var _read: MeshSlicer.Source = null

	## True when all is cached; false while there is more to do or a task is still running.
	func step() -> bool:
		if _stage > LAST:
			return true
		if _task >= 0:
			if not WorkerThreadPool.is_task_completed(_task):
				return false
			_wait()
		var start: int = Time.get_ticks_usec()
		var stage: int = _stage
		_stage += 1
		match stage:
			0:                                             # the light sibling
				if not map_only and not ExactBody._lights.has(source):
					ExactBody._lights[source] = ExactBody._light_of(source, skin)
			1:                                             # the map of the worn mesh, which the actor binds to
				if not SegmentMap.cached(source):
					MeshSlicer.readbacks += 1
					_start_map(source.surface_get_arrays(0))
			2:
				_keep_map(source)
				if map_only:
					_stage = LAST + 1
					ExactBody._warming.erase(source)
					return true
			3:
				if not ExactBody._prepared.has(source):
					var from: Mesh = _cut_from()
					if from.has_meta(MeshSlicer.REST_META):
						var had: ArrayMesh = from.get_meta(MeshSlicer.REST_META)
						ExactBody._keep_cut(source, had)
					else:
						_surfaces = MeshSlicer.rest_arrays(from)
						_run(MeshSlicer.mark_rest.bind(_surfaces, MeshSlicer.body_name(from)))
			4:
				if not ExactBody._prepared.has(source):
					ExactBody._keep_cut(source, MeshSlicer.build_rest(_cut_from(), _surfaces))
				_surfaces = []
			5:
				var cut: ArrayMesh = ExactBody._prepared[source]
				if not MeshSlicer.has_source(cut):
					_surfaces = MeshSlicer.read_back(cut)
					_run(_read_cut)
			6:
				var cut: ArrayMesh = ExactBody._prepared[source]
				if _read != null and not MeshSlicer.has_source(cut):
					MeshSlicer.remember(cut, _read)
				if not SegmentMap.cached(cut):
					if _surfaces.is_empty():               # (its Source was there already)
						MeshSlicer.readbacks += 1
						_start_map(cut.surface_get_arrays(0))
					else:
						_start_map(_surfaces[0])
			_:
				_keep_map(ExactBody._prepared[source])
				_surfaces = []
				ExactBody._warming.erase(source)
				return true
		ExactBody.record("warm_%d" % stage, Time.get_ticks_usec() - start)
		return false

	## All the rest at once, waiting for a running task: the body is here.
	func finish() -> void:
		_wait()
		while not step():
			_wait()

	## Given up (the scene is left): the task is waited for and what it made is thrown away.
	func drop() -> void:
		_wait()
		if ExactBody._warming.get(source) == self:
			ExactBody._warming.erase(source)

	func _cut_from() -> Mesh:
		var light: Mesh = ExactBody._lights[source]
		return source if light == null else light

	func _run(work: Callable) -> void:
		_task = WorkerThreadPool.add_task(work, true, "exact wounds read ahead")

	func _wait() -> void:
		if _task >= 0:
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1

	func _read_cut() -> void:
		_read = MeshSlicer.source_from(_surfaces)
		_read.gear()
		_read.blocked()

	func _start_map(arrays: Array) -> void:
		_map = SegmentMap.new()
		_map.take_binds(skin)
		_run(_map.read_surface.bind(arrays))

	func _keep_map(mesh: Mesh) -> void:
		if _map != null:
			SegmentMap.keep(mesh, _map)
			_map = null


var wounds: ExactWounds
var _crushes: Array[Crush] = []          # club blows not yet shown, oldest first; only the oldest is being worked out
# what a planner sees of the body (a Crush's ExactBody; unused by one that is in the tree, which reads the nodes)
var _snap_world: Transform3D
var _snap_hidden: int = 0
var _snap_gone: int = 0                  # every severed segment
var _snap_poses: Array[Transform3D] = []
var _snap_parents: PackedInt32Array = PackedInt32Array()
var _snap_names: Dictionary[String, int] = {}
var _snap_map: SegmentMap
var _snap_marks: Array[ExactWound] = []
var _snap_broken: PackedInt32Array = PackedInt32Array()   # segments broken already
var _snap_slicing: bool = false          # a slice was on its way: no dent
var last_wound: ExactWound = null
var last_result: MeshSlicer.Result = null
var last_plane: Plane = Plane()          # skeleton space, of the last blow's gash
var last_posed: PackedVector3Array = PackedVector3Array()   # the gash in the pose of the blow (skeleton space)
var last_piece: Node3D = null
var piece_wounds: ExactWounds = null     # of last_piece
var dents: int = 0                       # places of the mesh pushed in (read by tests)
var broken: Array[ExactBrokenLimb] = []
var tines_touching: int = 0              # of the last fork blow: tines whose drawn path met the body (read by tools and tests)
var _spots: Array[Spot] = []             # of the last wound made of points
var booked_cut: bool = false             # the last blow booked an exact cut (else the joint rules still apply to it)
var drips: int = 0                       # drops that fell off this body (read by tests)
var pools_fed: bool = false
var _drip_left: float = 0.5
var _struck_along: Vector3 = Vector3.FORWARD   # from the striker's eyes to the last wound (world), for the spatter
var _more_drip_left: float = 0.3       # the drops a gore level adds, with dice of their own
var _dead_s: float = 0.0

var _actor: Node3D
var _cutter: Dismemberment
var _skeleton: Skeleton3D
var _body: MeshInstance3D
var _job: Job = null
var _head_axis: PackedVector3Array = PackedVector3Array()   # while a blow aimed at the head is placed: neck and crown;
# while a blow is placed: the pose it is skinned in, block by block as it is looked at (null: the `posed` given is whole)
var _lazy: MeshSlicer.Posed = null
var _fork_blows: Array[Landing] = []     # fork blows counted and not yet landed
var _late: Array[Job] = []               # slices given up on: collected when their task ends
var _parted: bool = false                # the trunk is in two already

# what was read for each body mesh, held while the game runs: the data lives on these meshes and goes when they go
static var _prepared: Dictionary[Mesh, ArrayMesh] = {}
static var _lights: Dictionary[Mesh, Mesh] = {}
static var _warming: Dictionary[Mesh, Warm] = {}         # body meshes being read ahead


static func record(stage: String, usec: int) -> void:
	if not stats.has(stage):
		stats[stage] = PackedInt32Array()
	var list: PackedInt32Array = stats[stage]
	list.append(usec)
	if list.size() > 512:
		list.remove_at(0)
	stats[stage] = list


## A fork's blow waiting for the drawn fork to reach the body: the body as it stood when the blow was counted.
class Landing extends RefCounted:
	var src: MeshSlicer.Source
	var posed: PackedVector3Array
	var lazy: MeshSlicer.Posed = null   # of `posed`, all of it skinned: its blocks' boxes (null: the mesh has none)
	var seen: Array[Transform3D] = []   # the pose `posed` is skinned in
	var to_skel: Transform3D
	var found: Anchor
	var blow: BladePlane.Blow
	var info: HitInfo
	var result: HitResult
	var ticks: int = 0


## The ExactBody of `actor`, made now if it has none; null when the actor cannot be cut exactly.
static func of(actor: Node3D) -> ExactBody:
	var had: ExactBody = actor.get_node_or_null(NAME) as ExactBody
	if had != null:
		return had
	var cutter: Dismemberment = actor.get_node_or_null("Dismemberment") as Dismemberment
	if cutter == null or not cutter.is_bound() or not cutter.segment_map().is_segmented():
		return null
	var out: ExactBody = ExactBody.new()
	out.name = NAME
	out._actor = actor
	out._cutter = cutter
	out._skeleton = cutter.skeleton()
	out._body = cutter.body_mesh()
	actor.add_child(out)
	out._prepare()
	return out


## What is read once per body mesh, done when an actor spawns so that the first hit has no hitch: the mesh arrays and the
## segment map (no read-back from the GPU later), and the two shaders, drawn once on a speck so their pipelines exist.
static func prewarm(cutter: Dismemberment) -> void:
	if cutter == null or not cutter.is_bound() or not cutter.segment_map().is_segmented():
		return
	var start: int = Time.get_ticks_usec()
	var mesh: ArrayMesh = cut_mesh(cutter.body_mesh())
	MeshSlicer.read(mesh).gear()
	MeshSlicer.read(mesh).blocked()
	SegmentMap.for_mesh(mesh, cutter.body_mesh().skin)
	_warm_pipelines(cutter, mesh)
	record("prewarm", Time.get_ticks_usec() - start)


## Starts reading ahead the body mesh `mesh`, worn with `skin`; null when it is being read already. The caller steps it.
static func warm(mesh: Mesh, skin: Skin, map_only: bool = false) -> Warm:
	if _warming.has(mesh):
		return null
	ExactCuts.tuning()                       # made here: the tasks only read it
	var out: Warm = Warm.new()
	out.source = mesh
	out.skin = skin
	out.map_only = map_only
	_warming[mesh] = out
	return out


## A body of `mesh` is needed now: what is being read ahead for it is done here.
static func finish_warm(mesh: Mesh) -> void:
	if _warming.has(mesh):
		_warming[mesh].finish()


## The mesh that `body` is wounded and cut as: its own, or its glb's light sibling's, with rest positions. Loaded and
## made once per body mesh, so a prewarmed one costs nothing at the first blow.
static func cut_mesh(body: MeshInstance3D) -> ArrayMesh:
	var source: Mesh = body.mesh
	finish_warm(source)
	if _prepared.has(source):
		return _prepared[source]
	var light: Mesh = light_mesh(body)
	return _keep_cut(source, MeshSlicer.with_rest(source if light == null else light))


## `out`, the copy that is cut, in the materials of the body's own mesh, and kept for it.
static func _keep_cut(source: Mesh, out: ArrayMesh) -> ArrayMesh:
	if _lights.get(source) != null:
		for s: int in range(out.get_surface_count()):
			out.surface_set_material(s, source.surface_get_material(s))
	_prepared[source] = out
	return out


## The light sibling's mesh as it was imported, with the engine's own levels of detail (the copy that is cut has none);
## null for a body without one. Looked up once per body mesh.
static func light_mesh(body: MeshInstance3D) -> Mesh:
	if not _lights.has(body.mesh):
		_lights[body.mesh] = _light_of(body.mesh, body.skin)
	return _lights[body.mesh]


## `<name>_light.glb` beside the glb `source` is of; "" without one.
static func _light_path(source: Mesh) -> String:
	return light_file(source.resource_path.get_slice("::", 0))


## The lighter sibling of the glb `file`; "" without one.
static func light_file(file: String) -> String:
	var path: String = file.get_basename() + LIGHT + ".glb"
	return path if file.get_extension() == "glb" and ResourceLoader.exists(path) else ""


## The body mesh of `<name>_light.glb` beside the glb `source` is of; null without one, or when its skin is not bound as
## `skin` is (the actor keeps its Skin).
static func _light_of(source: Mesh, skin: Skin) -> Mesh:
	var path: String = _light_path(source)
	if path.is_empty() or skin == null:
		return null
	var root: Node = (load(path) as PackedScene).instantiate()
	var out: Mesh = null
	for node: Node in root.find_children("*", "MeshInstance3D", true, false):
		var body: MeshInstance3D = node as MeshInstance3D
		if body.skin != null and body.mesh != null:
			if _same_binds(skin, body.skin) and body.mesh.get_surface_count() == source.get_surface_count():
				out = body.mesh
			break
	root.free()
	if out == null:
		push_warning("ExactBody: %s is not bound as its detailed body is; it is left unused" % path)
	return out


static func _same_binds(a: Skin, b: Skin) -> bool:
	if a.get_bind_count() != b.get_bind_count():
		return false
	for i: int in range(a.get_bind_count()):
		if a.get_bind_name(i) != b.get_bind_name(i) or a.get_bind_bone(i) != b.get_bind_bone(i) \
				or not a.get_bind_pose(i).is_equal_approx(b.get_bind_pose(i)):
			return false
	return true


static func _warm_pipelines(cutter: Dismemberment, mesh: ArrayMesh) -> void:
	var holder: Node3D = Node3D.new()
	holder.name = WARM_NAME
	holder.scale = Vector3.ONE * 0.001
	holder.position = Vector3(0.0, 1.0, 0.0)
	var skin: ShaderMaterial = ShaderMaterial.new()
	skin.shader = ExactWounds.skin_shader(cutter.body_mesh())
	for material: ShaderMaterial in [skin, ExactWounds.cap_material(0), ExactWounds.inside_material()]:
		var speck: MeshInstance3D = MeshInstance3D.new()
		speck.mesh = mesh
		speck.material_override = material
		holder.add_child(speck)
	var clot: MeshInstance3D = MeshInstance3D.new()
	clot.mesh = BloodFx._clot_mesh()
	clot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(clot)
	if GoreTuning.current().pieces_kill.y > 0:
		var piece: MeshInstance3D = MeshInstance3D.new()
		piece.mesh = FleshPieces.mesh_of(FleshPieces.Shape.LUMP)
		piece.material_override = FleshPieces.material()
		holder.add_child(piece)
	var actor: Node = cutter.get_parent()
	# its clock stands still while the body is made out of sight (not processing): the specks are there to be drawn
	var clock: Timer = Timer.new()
	clock.wait_time = WARM_S
	clock.one_shot = true
	clock.autostart = true
	clock.timeout.connect(holder.queue_free)
	holder.add_child(clock)
	actor.add_child(holder)


func _prepare() -> void:
	var start: int = Time.get_ticks_usec()
	var mesh: ArrayMesh = cut_mesh(_body)
	_body.mesh = mesh
	wounds = ExactWounds.new()
	wounds.setup(_skeleton, _body)
	_cutter.bind(_skeleton, _body)
	MeshSlicer.read(mesh).blocked()
	record("prepare", Time.get_ticks_usec() - start)


## The holes of a fork's blow, read now that the drawn fork has gone in.
func _land(landing: Landing) -> void:
	_spots.clear()
	_head_axis = _bone_line(DismemberRules.HEAD) if landing.blow.aimed != Vector3.ZERO else PackedVector3Array()
	_lazy = landing.lazy
	var made: ExactWound = _points(landing.src, landing.posed, landing.blow.wound, landing.found, landing.to_skel, landing.blow,
			landing.info, landing.result)
	_lazy = null
	_head_axis = PackedVector3Array()
	if made == null:
		if _actor is CombatActor:          # no place for the holes: the usual blood, as for a club
			(_actor as CombatActor).blood_without_wound(landing.info, landing.result)
		return
	_gorier(made)
	wounds.add(made)
	last_wound = made
	landing.blow.struck_at = _skeleton.global_transform * last_posed[floori(float(last_posed.size()) / 2.0)]
	_bleed(landing.info, landing.result, landing.blow, made, false)


func _land_forks(all: bool) -> void:
	while not _fork_blows.is_empty() and (all or _fork_blows[0].ticks >= ExactCuts.tuning().tine_wait_ticks):
		var next: Landing = _fork_blows.pop_front()
		var start: int = Time.get_ticks_usec()
		_land(next)
		record("fork_land", Time.get_ticks_usec() - start)


func pending() -> bool:
	return _job != null or not _crushes.is_empty()


## A cut that takes the head is on its way.
func taking_head() -> bool:
	return _job != null and _job.segment == DismemberRules.HEAD and _job.burst == null


## The blow that takes the head has sounded the bone itself: the cut's gore leaves it out.
func bone_heard() -> void:
	if _job != null:
		_job.bone_rung = true


# --- the body as this ExactBody sees it: the nodes' own, or a planner's copy
func _to_world() -> Transform3D:
	return _skeleton.global_transform if _skeleton != null else _snap_world


func _hidden() -> int:
	return _cutter.severed_mask & ~_cutter.exact_mask if _cutter != null else _snap_hidden


func _bone_id(bone_name: String) -> int:
	if _skeleton != null:
		return _skeleton.find_bone(bone_name)
	return _snap_names.get(bone_name, -1)


func _bone_pose(bone: int) -> Transform3D:
	return _skeleton.get_bone_global_pose(bone) if _skeleton != null else _snap_poses[bone]


func _parent_of(bone: int) -> int:
	return _skeleton.get_bone_parent(bone) if _skeleton != null else _snap_parents[bone]


func _segment_map() -> SegmentMap:
	return _cutter.segment_map() if _cutter != null else _snap_map


func _marks() -> Array[ExactWound]:
	return wounds.wounds() if wounds != null else _snap_marks


func _broken_already(segment: int) -> bool:
	if _actor == null:
		return _snap_broken.has(segment)
	var held: Dictionary = _actor.get_meta(BROKEN_META, {})
	return held.has(segment)


## A copy of this body that reads no node.
func _planner() -> ExactBody:
	var out: ExactBody = ExactBody.new()
	out._snap_world = _skeleton.global_transform
	for i: int in range(_skeleton.get_bone_count()):
		out._snap_poses.append(_skeleton.get_bone_global_pose(i))
		out._snap_parents.append(_skeleton.get_bone_parent(i))
		out._snap_names[_skeleton.get_bone_name(i)] = i
	_brief(out)
	return out


## What a planner knows that the blows before may have changed: read again when its turn comes.
func _brief(planner: ExactBody) -> void:
	planner._snap_hidden = _hidden()
	planner._snap_gone = _cutter.severed_mask
	planner._snap_map = _cutter.segment_map()
	planner._snap_marks = wounds.wounds().duplicate()
	planner._snap_broken.clear()
	var held: Dictionary = _actor.get_meta(BROKEN_META, {})
	for segment: int in held:
		planner._snap_broken.append(segment)
	planner._snap_slicing = _job != null


## Books a club's blow: everything that walks the mesh is done on a worker, and the wound and then the dent are shown when ready (`_move_crushes`).
func _book_crush(crush: Crush) -> void:
	crush.planner = _planner()
	_crushes.append(crush)
	if _crushes.size() == 1:
		_start_crush()


func _start_crush() -> void:
	var crush: Crush = _crushes[0]      # its wound: the dent of the blow before is in the mesh by now
	crush.src = MeshSlicer.read(_body.mesh as ArrayMesh)
	_brief(crush.planner)
	crush.task = WorkerThreadPool.add_task(crush.run, true, "exact crush wound")


## Runs on a worker, on a planner.
func _work(crush: Crush) -> void:
	var src: MeshSlicer.Source = crush.src
	var blow: BladePlane.Blow = crush.blow
	var posed: PackedVector3Array = _skinned(src, crush.pose)
	var aimed: bool = blow.aimed != Vector3.ZERO and crush.result.part == Enums.BodyPart.HEAD
	_head_axis = _bone_line(DismemberRules.HEAD) if aimed else PackedVector3Array()
	var found: Anchor = _aim_anchor(blow, src, posed, crush.to_skel) if aimed else crush.found
	if found == null:
		_lazy = null
		return
	var line: Plane = crush.to_skel * _seen_line(blow, found)
	line = line.normalized()
	var made: ExactWound = _points(src, posed, blow.wound, found, crush.to_skel, blow, crush.info, crush.result)
	# (a club over gear it cannot paint still pushes it in, and breaks what lies under it)
	var struck_gear: ExactWound = _gear_mark(made, crush.info)
	if made == null:           # (the ray met a pauldron or a plate well before any flesh)
		struck_gear = ExactSmashLook.met_gear(self, src, posed, crush.to_skel, blow, found.at, crush.info)
	if made != null and not made.on_gear:
		made = _uncovered(made, src, posed, line, crush.struck, found.segment, crush.to_skel, blow, crush.info, crush.result)
	if made != null:
		crush.again = _crush(made, src, posed, crush.to_skel, blow, crush.info, crush.result)
	_lazy = null
	_head_axis = PackedVector3Array()
	crush.made = made
	crush.struck_gear = struck_gear
	crush.by = made if made != null else struck_gear
	crush.segment = found.segment


## Moves the oldest club blows on: each wound is shown when it is ready (waited out only after `wound_wait_ticks`: the wait
## was a stutter of up to 10 ms), its dent when that is ready. A blow waiting behind does not wait for a dent: it is waited for instead.
func _move_crushes() -> void:
	while not _crushes.is_empty():
		var crush: Crush = _crushes[0]
		var age: int = Engine.get_physics_frames() - crush.frame
		var steady: int = ExactCuts.tuning().steady_ticks
		var due: bool = WorkerThreadPool.is_task_completed(crush.task) or (not crush.shown and age >= ExactCuts.tuning().wound_wait_ticks) or _crushes.size() > 1
		if steady > 0:
			due = age >= (steady if crush.shown else 1) or _crushes.size() > 1
		if not due:
			return
		if crush.shown:
			_show_dent()
		else:
			_show_wound()


## The oldest club blow's wound and blood, on the main thread; then its dent is set going.
func _show_wound() -> void:
	var crush: Crush = _crushes[0]
	var start: int = Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(crush.task)
	record("crush_wait", Time.get_ticks_usec() - start)
	start = Time.get_ticks_usec()
	var made: ExactWound = crush.made
	last_posed = crush.planner.last_posed
	under_gear += crush.planner.under_gear
	if crush.planner.under_gear > 0:
		moved_m = crush.planner.moved_m
	_spots = crush.planner._spots
	if made != null and crush.burst and _start_burst(crush):
		crush.blow.struck_at = _skeleton.global_transform * last_posed[0]
		_bleed(crush.info, crush.result, crush.blow, made, crush.again)
		last_wound = made
		crush.by = null                              # (no dent: the head goes)
	elif made != null:
		_gorier(made)
		wounds.add(made)
		last_wound = made
		crush.blow.struck_at = _skeleton.global_transform * last_posed[0]
		_bleed(crush.info, crush.result, crush.blow, made, crush.again)
	elif crush.struck_gear != null and not DismemberGuard.reduced_gore:
		# (a pauldron takes no wound: it is beaten in and smeared, never the round stain)
		var beaten: ExactWound = ExactSmashLook.on_gear(crush.struck_gear)
		_gorier(beaten)
		wounds.add(beaten)
		crush.blow.struck_at = _skeleton.global_transform * last_posed[0]
		_bleed(crush.info, crush.result, crush.blow, crush.struck_gear, false)
	elif _actor is CombatActor:
		(_actor as CombatActor).blood_without_wound(crush.info, crush.result)
	record("crush_work", crush.usec)
	record("crush_show", Time.get_ticks_usec() - start)
	if crush.by == null or _job != null:
		_drop_crush()
		return
	crush.shown = true
	crush.task = WorkerThreadPool.add_task(crush.run_dent, true, "exact crush dent")


## The oldest club blow's dent and break. A dent that comes too long after the blow is not shown (a break still is).
func _show_dent() -> void:
	var crush: Crush = _crushes[0]
	var start: int = Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(crush.task)
	record("dent_wait", Time.get_ticks_usec() - start)
	record("dent_work", crush.usec)
	if crush.smash != null and _job == null:
		var late_s: float = float(Time.get_ticks_msec() - crush.struck_ms) * 0.001
		if late_s <= ExactCuts.tuning().dent_late_s or ExactCuts.tuning().steady_ticks > 0:
			_show_smash(crush.smash)
		elif crush.smash.broke != null:
			_add_break(crush.smash.broke)
			_wear(ExactDent.bent(MeshSlicer.read(_body.mesh as ArrayMesh), crush.smash.broke.bend))
	_drop_crush()


func _drop_crush() -> void:
	var crush: Crush = _crushes.pop_front()
	crush.planner.free()
	if not _crushes.is_empty():
		_start_crush()


## Where a club blow that may land on gear presses it in: kept from before the wound is moved clear of the gear.
func _gear_mark(made: ExactWound, info: HitInfo) -> ExactWound:
	if made == null or made.kind != ExactWound.Kind.CRUSH:
		return null
	var out: ExactWound = ExactWound.new()
	out.points = PackedVector3Array([made.points[0]])
	out.normals = PackedVector3Array([made.normals[0]])
	out.bone = made.bone
	out.force = ExactCuts.tuning().crush_force.y if info.kind == Enums.MoveKind.HEAVY else ExactCuts.tuning().crush_force.x
	return out


## Shows every club blow still being worked out, waiting for it.
func _finish_crushes() -> void:
	while not _crushes.is_empty():
		if _crushes[0].shown:
			_show_dent()
		else:
			_show_wound()


## One applied hit. True when it was taken care of exactly (a wound, a cut, or both): the caller then leaves out its round
## stain (and, for the severing weapon, its joint cut).
func on_hit(blow: BladePlane.Blow, info: HitInfo, result: HitResult) -> bool:
	booked_cut = false
	if blow == null or blow.wound == null or result.outcome != Enums.HitOutcome.HIT or result.damage_dealt <= 0.0:
		return false
	finish()                                              # applies a slice that is ready; never waits
	var crushes: bool = blow.wound.kind == ExactWound.Kind.CRUSH and not blow.ray
	if not crushes:
		_finish_crushes()                                 # (a blade on a body a club has just struck: the dent first)
	var start: int = Time.get_ticks_usec()
	var src: MeshSlicer.Source = MeshSlicer.read(_body.mesh as ArrayMesh)
	var pose: Array[Transform3D] = _seen_pose()
	var to_skel: Transform3D = _skeleton.global_transform.affine_inverse()
	var contact: Vector3 = to_skel * blow.contact
	var plane: Plane = to_skel * blow.plane
	plane = plane.normalized()
	var struck: Array[int] = []
	if result.part == Enums.BodyPart.TORSO:
		struck.assign([DismemberRules.TORSO, DismemberRules.PELVIS])
	else:
		struck = DismemberRules.candidates(result.part)
	# Where the drawn blade crossed the struck part, and the line it drew there: seen from the eye, the gash lies on it.
	# A severing cut keeps the blade's own swept plane (below), moved to the same place.
	var found: Anchor = null
	var line: Plane = plane
	var segment: int = -1
	var aimed: bool = not blow.ray and blow.aimed != Vector3.ZERO and result.part == Enums.BodyPart.HEAD
	if crushes:
		var crush: Crush = Crush.new()
		crush.pose = pose
		crush.to_skel = to_skel
		crush.struck = struck
		crush.blow = blow
		crush.info = info
		crush.result = result
		crush.frame = Engine.get_physics_frames()
		crush.struck_ms = Time.get_ticks_msec()
		var struck_foe: CombatActor = _actor as CombatActor
		crush.burst = GoreTuning.current().head_burst and result.part == Enums.BodyPart.HEAD and info.kind == Enums.MoveKind.HEAVY \
				and result.killed and (struck_foe == null or struck_foe.dies_of(info, result.part))   # asked now: die() comes after this
		if not aimed:
			crush.found = _anchor(blow, struck)
			if crush.found == null:
				return false
		_book_crush(crush)
		record("hit_main", Time.get_ticks_usec() - start)
		return true
	var posed: PackedVector3Array = _skinned(src, pose)
	record("pose_skin", Time.get_ticks_usec() - start)
	# a blow aimed at the head: from here on only the head's own skin is looked at, whatever hangs or is held before it
	_head_axis = _bone_line(DismemberRules.HEAD) if aimed else PackedVector3Array()
	if not blow.ray:
		found = _aim_anchor(blow, src, posed, to_skel) if aimed else _anchor(blow, struck)
		if found == null:
			_head_axis = PackedVector3Array()
			_lazy = null
			return false
		segment = found.segment
		var anchor: Vector3 = to_skel * found.at
		line = to_skel * _seen_line(blow, found)
		line = line.normalized()
		plane = Plane(plane.normal, anchor)
		contact = anchor
	if blow.wound.tines and not blow.ray and found != null:
		var landing: Landing = Landing.new()
		landing.src = src
		_all_posed()                          # (a landing's `posed` is whole: it is read, and may be landed at once)
		landing.posed = posed
		landing.lazy = _lazy
		landing.seen = pose
		landing.to_skel = to_skel
		landing.found = found
		landing.blow = blow
		landing.info = info
		landing.result = result
		_fork_blows.append(landing)
		_lazy = null
		_head_axis = PackedVector3Array()
		record("hit_main", Time.get_ticks_usec() - start)
		return true
	# (while a slice is on its way the mesh it cuts is about to be replaced: a blow in those few ticks only wounds)
	var foe: CombatActor = _actor as CombatActor
	var dies: bool = result.killed and (foe == null or foe.dies_of(info, result.part))   # asked now: die() comes after this
	var sever: bool = blow.may_sever and segment >= 0 and _job == null and _severs(info, result, segment, blow.stab, blow.may_part, dies)
	var t1: int = Time.get_ticks_usec()
	var made: ExactWound = null
	var edged: bool = blow.wound.kind == ExactWound.Kind.GASH
	_spots.clear()
	var slit: bool = false
	if edged and (sever or not (blow.stab or blow.thrust)):
		made = _gash(src, posed, plane if sever else line, struck, contact, segment, to_skel, blow, info, result)
	else:
		var wound_class: ExactWoundClass = ExactCuts.tuning().thrust_class() if edged else blow.wound
		made = _points(src, posed, wound_class, found, to_skel, blow, info, result)
		slit = made != null and blow.wound.slit_m > 0.0 and not _spots.is_empty()
	# (a severing cut takes the limb off with its gear; a tine lands on whatever lies on the body)
	# (a club over gear it cannot paint still pushes it in, and breaks what lies under it)
	var struck_gear: ExactWound = _gear_mark(made, info)
	var hidden_before: int = under_gear
	if made != null and not sever and not made.on_gear:
		made = _uncovered(made, src, posed, line, struck, segment, to_skel, blow, info, result)
	var again: bool = false
	if made != null:
		if made.kind == ExactWound.Kind.GASH and not slit \
				and ExactCuts.tuning().chop_weapon_ids.has(ExactCuts.tuning().chop_id_of(blow.wound)):
			# (one that was moved out from under gear keeps the line it was found on: straightened, it could slip back)
			var plain_points: PackedVector3Array = made.points
			var plain_normals: PackedVector3Array = made.normals
			_wedge(made, src, under_gear == hidden_before)
			# a straightened line that would run under gear goes back to the one found on the skin
			if not src.gear().is_empty() and is_covered(made, struck, blow.eye):
				made.points = plain_points
				made.normals = plain_normals
		if slit:
			_slit(made, src, posed, to_skel, blow)
		if made.kind == ExactWound.Kind.CRUSH:
			again = _crush(made, src, posed, to_skel, blow, info, result)
		_gorier(made)
		wounds.add(made)
		last_wound = made
		var middle: int = 0 if made.kind == ExactWound.Kind.CRUSH else floori(float(last_posed.size()) / 2.0)
		blow.struck_at = _skeleton.global_transform * last_posed[middle]
		_bleed(info, result, blow, made, again)
		if made.kind == ExactWound.Kind.CRUSH:
			_smash(made, info, result, segment, to_skel)
	elif struck_gear != null:
		_smash(struck_gear, info, result, segment, to_skel)
	_lazy = null
	_head_axis = PackedVector3Array()
	record("gash", Time.get_ticks_usec() - t1)
	var cut_started: bool = sever and _start_cut(plane, segment, contact, info, result)
	booked_cut = cut_started
	record("hit_main", Time.get_ticks_usec() - start)
	return made != null or cut_started


## Where a blow is taken to have landed, as the player saw it.
class Anchor extends RefCounted:
	var segment: int = -1
	var at: Vector3 = Vector3.ZERO       # on the struck bone (world)
	var bone: Vector3 = Vector3.ZERO     # that bone's direction (world)


## The picture's axes of one blow: right, up and forward from the eye.
static func _picture(blow: BladePlane.Blow) -> Basis:
	var look: Vector3 = blow.seen_at if blow.seen_at != Vector3.ZERO else blow.contact
	var forward: Vector3 = (look - blow.eye).normalized()
	var right: Vector3 = forward.cross(blow.up)
	right = forward.cross(Vector3.RIGHT).normalized() if right.length() < 0.01 else right.normalized()
	return Basis(right, right.cross(forward), forward)


static func _flat(picture: Basis, eye: Vector3, point: Vector3) -> Vector2:
	var v: Vector3 = point - eye
	return Vector2(v.dot(picture.x), v.dot(picture.y)) / maxf(v.dot(picture.z), 0.05)


## Triangle `t` is no place for a blow that was aimed at the head: not the head's, or a hood or mantle hanging below the neck.
func _off_target(src: MeshSlicer.Source, posed: PackedVector3Array, t: int) -> bool:
	if _head_axis.is_empty():
		return false
	if src.tri_seg[t] != DismemberRules.HEAD:
		return true
	var middle: Vector3 = (posed[src.indices[t * 3]] + posed[src.indices[t * 3 + 1]] + posed[src.indices[t * 3 + 2]]) / 3.0
	return (middle - _head_axis[0]).dot((_head_axis[1] - _head_axis[0]).normalized()) < AIM_OVER_NECK_M


## Where a blow aimed at the head lands: the head's skin seen at the contact's point (else its skin nearest to it).
func _aim_anchor(blow: BladePlane.Blow, src: MeshSlicer.Source, posed: PackedVector3Array, to_skel: Transform3D) -> Anchor:
	if _head_axis.is_empty():
		return null
	var eye: Vector3 = to_skel * blow.eye
	var aim: Vector3 = to_skel * blow.aimed
	var spot: Spot = _meet(src, posed, eye, (aim - eye).normalized(), BESIDE_M)
	var at: Vector3 = spot.posed if spot != null else Vector3.INF
	if spot == null:
		_all_posed()
		for t: int in range(src.tri_seg.size()):
			if src.tri_cap[t] >= 0 or _off_target(src, posed, t) or src.colors[src.indices[t * 3]].a < 0.5:
				continue
			var a: Vector3 = posed[src.indices[t * 3]]
			var b: Vector3 = posed[src.indices[t * 3 + 1]]
			var c: Vector3 = posed[src.indices[t * 3 + 2]]
			var middle: Vector3 = (a + b + c) / 3.0
			if (c - a).cross(b - a).dot(eye - middle) > 0.0 and middle.distance_squared_to(aim) < at.distance_squared_to(aim):
				at = middle
	if at == Vector3.INF:
		return null
	var out: Anchor = Anchor.new()
	out.segment = DismemberRules.HEAD
	out.at = _to_world() * at
	out.bone = (_to_world().basis * (_head_axis[1] - _head_axis[0])).normalized()
	return out


## The point on the middle of the struck part's bones that the drawn blade came nearest to (across the picture) on any tick
## of this blow; where it crossed the part, the preferred height. Without a drawn blade: the point nearest the contact.
func _anchor(blow: BladePlane.Blow, struck: Array[int]) -> Anchor:
	var tuning: ExactCuts = ExactCuts.tuning()
	var picture: Basis = _picture(blow)
	var lines: Array[Vector2] = []
	for drawn: PackedVector3Array in blow.drawn:
		lines.append(_flat(picture, blow.eye, drawn[0]))
		lines.append(_flat(picture, blow.eye, drawn[1]))
	var to_world: Transform3D = _to_world()
	var out: Anchor = null
	var best: float = INF
	for s: int in struck:
		if (_hidden() >> s) & 1 == 1:
			continue
		var torso: bool = s == DismemberRules.TORSO or s == DismemberRules.PELVIS
		var ends: PackedVector3Array = _trunk() if torso else _bone_line(s)
		if ends.is_empty():
			continue
		var span: Vector3 = tuning.anchor_torso if torso else tuning.anchor_limb
		var penalty: float = 0.05 if s == DismemberRules.HAND_L or s == DismemberRules.HAND_R else 0.0
		for i: int in range(13):
			var t: float = lerpf(span.x, span.y, float(i) / 12.0)
			var at: Vector3 = to_world * ends[0].lerp(ends[1], t)
			var on: Vector2 = _flat(picture, blow.eye, at)
			var off: float = INF
			for k: int in range(0, lines.size(), 2):
				off = minf(off, on.distance_to(Geometry2D.get_closest_point_to_segment(on, lines[k], lines[k + 1])))
			if lines.is_empty():
				off = at.distance_to(blow.contact)
			var score: float = maxf(off - 0.03, 0.0) + 0.04 * absf(t - span.z) + penalty
			if score < best:
				best = score
				if out == null:
					out = Anchor.new()
				out.segment = s
				if torso:
					out.segment = DismemberRules.TORSO if _bone_line(DismemberRules.TORSO)[0].distance_squared_to(ends[0].lerp(ends[1], t)) \
							< _bone_line(DismemberRules.PELVIS)[0].distance_squared_to(ends[0].lerp(ends[1], t)) else DismemberRules.PELVIS
					if not struck.has(out.segment):
						out.segment = s
				out.at = at
				out.bone = (to_world.basis * (ends[1] - ends[0])).normalized()
	return out


## Hips to neck (skeleton space).
func _trunk() -> PackedVector3Array:
	var spine: PackedVector3Array = _bone_line(DismemberRules.TORSO)
	var pelvis: PackedVector3Array = _bone_line(DismemberRules.PELVIS)
	if spine.is_empty() or pelvis.is_empty():
		return PackedVector3Array()
	return PackedVector3Array([pelvis[0], spine[1]])


## The plane through the eye and the anchor that runs, on the picture, the way the blade moved (world). Across a limb it
## is turned to make at least gash_limb_min_deg with the bone.
func _seen_line(blow: BladePlane.Blow, anchor: Anchor) -> Plane:
	var picture: Basis = _picture(blow)
	var here: Vector2 = _flat(picture, blow.eye, anchor.at)
	var motion: Vector3 = blow.sweep if blow.sweep != Vector3.ZERO else blow.along
	var way: Vector2 = Vector2(motion.dot(picture.x), motion.dot(picture.y))
	var newest: PackedVector3Array = blow.drawn[blow.drawn.size() - 1] if not blow.drawn.is_empty() else PackedVector3Array()
	if (blow.stab or way.length() < 0.01) and not newest.is_empty():
		way = _flat(picture, blow.eye, newest[1]) - _flat(picture, blow.eye, newest[0])
	way = Vector2.RIGHT if way.length() < 0.001 else way.normalized()
	var torso: bool = anchor.segment == DismemberRules.TORSO or anchor.segment == DismemberRules.PELVIS
	var bone: Vector2 = _flat(picture, blow.eye, anchor.at + anchor.bone * 0.1) - here
	# (a blow aimed at the head lies along the weapon's own path: there is no limb to lie across)
	if not torso and not blow.stab and blow.aimed == Vector3.ZERO and bone.length() > 0.001:
		var lean: float = bone.angle_to(way)
		if lean > PI * 0.5:
			lean -= PI
		elif lean < -PI * 0.5:
			lean += PI
		var least: float = deg_to_rad(ExactCuts.tuning().gash_limb_min_deg)
		if absf(lean) < least:
			way = bone.normalized().rotated(least if lean >= 0.0 else -least)
	var dir: Vector3 = picture.x * way.x + picture.y * way.y
	var view: Vector3 = (anchor.at - blow.eye).normalized()
	return Plane(view.cross(dir).normalized(), anchor.at)


## `dies`: the blow really ends the enemy. One that only goes down (the Revived) keeps its limbs and trunk outside Ire and
## gets up whole. A strong killing blow to the head ends a Revived (CombatActor.is_final_head_blow), and an edged one takes
## the head off with it (unless ExactCuts.behead_revived_outside_ire is false: then the head stays on, dead all the same).
func _severs(info: HitInfo, result: HitResult, segment: int, stab: bool, may_part: bool, dies: bool) -> bool:
	if stab or not DismemberRules.is_melee(info.kind):
		return false
	var foe: CombatActor = _actor as CombatActor
	var min_damage: float = ExactCuts.tuning().sever_min_damage
	if min_damage <= 0.0 and foe != null:
		min_damage = foe.strong_blow_damage()
	var strong: bool = CombatActor.is_strong_blow(info, min_damage)
	if segment == DismemberRules.TORSO or segment == DismemberRules.PELVIS:
		return may_part and info.is_ire and dies
	if segment == DismemberRules.HEAD:
		var revived: bool = foe != null and foe.archetype.revives and not foe.archetype.immortal
		if revived and not info.is_ire and not ExactCuts.tuning().behead_revived_outside_ire:
			return false
		# off what really dies; in Ire also off a Revived that the beheading itself ends; never off what lives on regardless
		return result.killed and ((dies and (info.is_ire or strong)) or (revived and info.is_ire))
	if not info.is_ire:
		return dies and strong
	return result.wants_sever or (dies and strong)


func _start_cut(plane: Plane, segment: int, contact: Vector3, info: HitInfo, result: HitResult) -> bool:
	var torso: bool = segment == DismemberRules.TORSO or segment == DismemberRules.PELVIS
	var bits: int = 0
	var gone: int = _cutter.severed_mask
	if torso:
		if _parted or not DismemberGuard.can_sever(_cutter.definition(), info):
			return false
		_parted = true
		_cutter.cutting.emit()
	else:
		bits = _cutter.mark_exact(segment, info, result.killed)
		if bits == 0:
			return false
	var job: Job = Job.new()
	job.segment = segment
	job.bits = bits
	job.torso = torso
	job.direction = info.direction
	job.damage = result.damage_dealt
	job.killed = result.killed
	job.src = MeshSlicer.read(_body.mesh as ArrayMesh)
	job.cut = plan_cut(_skeleton, _pose(), plane, segment, contact, _cutter.severed_mask & ~_cutter.exact_mask)
	job.cut.gone = gone
	for s: int in range(DismemberRules.SEGMENTS):
		if (gone >> s) & 1 == 1:
			job.cut.region[s] = 0                         # never cut what is gone already
	job.cut.map = _cutter.segment_map()
	job.task = WorkerThreadPool.add_task(job.run, true, "exact cut")
	_job = job
	return true


func _physics_process(delta: float) -> void:
	if wounds != null:
		wounds.tick(delta)
	for landing: Landing in _fork_blows:
		landing.ticks += 1
		if landing.ticks == 1:           # the body as it is drawn with the blow (the animation has run since it was counted)
			landing.seen = _seen_pose()
			landing.posed = _skinned(landing.src, landing.seen)
			_all_posed()
			landing.lazy = _lazy
			_lazy = null
	_land_forks(false)
	_burst_on(false)
	_move_crushes()
	_bleed_on(delta)
	for i: int in range(_late.size() - 1, -1, -1):
		if WorkerThreadPool.is_task_completed(_late[i].task):
			WorkerThreadPool.wait_for_task_completion(_late[i].task)
			_late.remove_at(i)
	if _job == null:
		return
	_job.ticks += 1
	if finish():
		return
	if _job.ticks >= ExactCuts.tuning().wait_ticks_max and ExactCuts.tuning().steady_ticks <= 0:
		# too late to be seen as the same blow: the limb comes off at its joint instead, and nothing waits
		var job: Job = _job
		_job = null
		_late.append(job)
		record("late_ticks", job.ticks)
		Log.info(&"combat", &"exact_cut_late", {"segment": job.segment, "ticks": job.ticks})
		_fall_back(job)


## Applies the slice when it is ready; false while it is still being made (or there is none). Never waits, unless the tuning
## asks for steady ticks: then the slice is applied on its tick, neither sooner nor later.
func finish() -> bool:
	if _job == null:
		return false
	var steady: int = ExactCuts.tuning().steady_ticks
	if _job.ticks < steady if steady > 0 else not WorkerThreadPool.is_task_completed(_job.task):
		return false
	_finish_job(false)
	return true


## Applies a slice still on its way, waiting for it, and lands a fork's blow: for tools and tests, not for play.
func flush() -> void:
	_land_forks(true)
	_finish_crushes()
	_burst_on(true)
	if _job != null:
		_finish_job(true)


func _finish_job(at_once: bool) -> void:
	var job: Job = _job
	_job = null
	var start: int = Time.get_ticks_usec()
	WorkerThreadPool.wait_for_task_completion(job.task)
	record("wait", Time.get_ticks_usec() - start)
	record("late_ticks", job.ticks)
	record("retries", job.result.retries * 1000)      # shown as a count (stats are printed per thousand)
	start = Time.get_ticks_usec()
	for stage: String in job.result.usec:
		var usec: int = job.result.usec[stage]
		record("slice_" + stage, usec)
	last_result = job.result
	_apply(job, at_once)
	record("apply", Time.get_ticks_usec() - start)


func _fall_back(job: Job) -> void:
	if job.burst != null:                                 # the dented skull of the other levels
		var crush: Crush = job.burst
		_gorier(crush.made)
		wounds.add(crush.made)
		_smash(crush.made, crush.info, crush.result, DismemberRules.HEAD, crush.to_skel)
	elif job.torso:
		_parted = false                                   # the gash stays
	else:
		_cutter.sever_at_joint(job.segment, job.bits, job.direction, job.damage, job.bone_rung)


func _exit_tree() -> void:
	if not _crushes.is_empty():
		WorkerThreadPool.wait_for_task_completion(_crushes[0].task)    # the others were never started
		for crush: Crush in _crushes:
			crush.planner.free()
		_crushes.clear()
	if _job != null:
		# the actor leaves the tree with a cut booked and not shown: hide its segments at the joint
		var job: Job = _job
		_job = null
		_late.append(job)
		if not job.torso and job.burst == null:
			_cutter.drop_exact(job.bits)
	for late: Job in _late:
		WorkerThreadPool.wait_for_task_completion(late.task)
	_late.clear()


## `at_once`: with everything that a bursting head throws, not a part of it a tick.
func _apply(job: Job, at_once: bool = false) -> void:
	var result: MeshSlicer.Result = job.result
	if not result.ok:
		Log.info(&"combat", &"exact_cut_failed", {"segment": job.segment, "gap": result.max_gap, "loops": result.loops,
				"stray": result.stray})
		_fall_back(job)
		return
	var skin_material: Material = wounds.material()
	var cut_material: Material = ExactWounds.cap_material(0)
	var piece: Node3D
	if job.torso:
		var actor: CombatActor = _actor as CombatActor
		var ragdoll: ActorRagdoll = actor.ragdoll if actor != null else null
		if actor != null and ragdoll == null:
			_parted = false
			return                                            # no limp body to part: the gash stays
		# the halves do not collide with each other: the upper one is thrown off along the cut, or it sinks into the lower
		var off_way: Vector3 = (_skeleton.global_transform.basis * job.cut.plane.normal).normalized()
		var push: Vector3 = job.direction * ExactCuts.tuning().part_push + off_way * ExactCuts.tuning().part_lift
		var eyes: Camera3D = _skeleton.get_viewport().get_camera_3d()
		if eyes != null:
			push = aim_push(push, _skeleton.global_position, eyes.global_position, ExactCuts.tuning().part_away)
		piece = ExactPiece.make_torso(_cutter, result, skin_material, cut_material, ragdoll, push)
		if actor != null:
			actor.disarm(job.direction)
	elif job.burst == null:
		piece = ExactPiece.make_limb(_cutter, result, job.cut.pose, job.segment, job.bits, skin_material, cut_material,
				job.direction, job.damage)
	last_piece = piece
	wounds.open_inside()                                  # past every way out above: the mesh is replaced below
	_seep(job)
	_fork_wounds(piece, cut_material)
	_hand_over_torch(job, piece)
	var mesh: ArrayMesh = MeshSlicer.build(result.keep, skin_material, cut_material)
	var kept: Dictionary = result.keep[0]
	var kept_bones: PackedInt32Array = kept["b"]        # a parted torso moves bones of the kept half
	result.keep_source.bones = kept_bones
	if not result.keep_source.caps.is_empty():
		var kept_cap: Dictionary = result.keep[1]
		result.keep_source.caps["b"] = kept_cap["b"]
	if result.keep_map != null:
		result.keep_map.bones = kept_bones
		result.keep_map.indices = result.keep_source.indices
	MeshSlicer.remember(mesh, result.keep_source)
	_body.material_override = null
	_body.mesh = mesh
	for s: int in range(mesh.get_surface_count()):
		_body.set_surface_override_material(s, skin_material if s == 0 else cut_material)
	_cutter.rebind_cut(result.keep_map)
	_gore(job, piece)
	if job.burst != null:
		_burst_head(job)
		if at_once:
			_burst_on(true)


## `push` with whatever of it (seen from above) points at the eyes taken out, and `away` of it added the other way: what is
## thrown off a body goes sideways or away, never into the view.
static func aim_push(push: Vector3, from: Vector3, eye: Vector3, away: float) -> Vector3:
	var toward: Vector3 = Vector3(eye.x - from.x, 0.0, eye.z - from.z)
	if toward.length() < 0.01:
		return push
	toward = toward.normalized()
	return push - toward * (maxf(push.dot(toward), 0.0) + away)


## The stump runs: a wound with no opening round the rim of the cut, on the body and (forked with the rest) on the piece.
## None under reduced gore.
func _seep(job: Job) -> void:
	var rim: PackedVector3Array = job.result.cap_rim
	var bind: int = job.result.cap_bind
	if DismemberGuard.reduced_gore or rim.size() < 3 or bind < 0:
		return
	var middle: Vector3 = Vector3.ZERO
	for p: Vector3 in rim:
		middle += p / float(rim.size())
	var w: ExactWound = ExactWound.new()
	w.kind = ExactWound.Kind.SEEP
	w.depth = 1.0
	w.half_width_m = ExactCuts.tuning().seep_half_width_m
	w.bone = _skeleton.find_bone(_cutter.segment_map().bind_names[bind])
	var take: int = mini(rim.size(), ExactWounds.MAX_POINTS)
	for i: int in range(take):
		var at: Vector3 = rim[floori(float(i * rim.size()) / float(take))]
		w.points.append(at)
		w.normals.append((at - middle).normalized() if at.distance_to(middle) > 0.001 else Vector3.BACK)
	wounds.add(w)


## Blood that goes on after the blow: drops off the lowest run of a standing enemy, and a pool that keeps growing under
## what has fallen (the body, and the upper half of a parted one). Nothing under reduced gore.
func _bleed_on(delta: float) -> void:
	if DismemberGuard.reduced_gore or wounds == null or wounds.count() == 0:
		return
	var tuning: ExactCuts = ExactCuts.tuning()
	var actor: CombatActor = _actor as CombatActor
	if actor == null:
		return
	if not actor.is_dead():
		_drip_more(delta)
		_drip_left -= delta
		if _drip_left > 0.0:
			return
		var deepest: float = 0.0
		for w: ExactWound in wounds.wounds():
			if w.age_s <= tuning.drip_for_s:
				deepest = maxf(deepest, w.depth)
		if deepest <= tuning.trickle_from_depth:
			_drip_left = tuning.drip_every_s.y
			return
		_drip_left = lerpf(tuning.drip_every_s.y, tuning.drip_every_s.x, inverse_lerp(tuning.trickle_from_depth, 1.0, deepest))
		var from: Vector3 = wounds.lowest_blood(tuning.trickle_from_depth, tuning.drip_for_s)
		if from != Vector3.INF:
			drips += 1
			BloodFx.drip(from)
		return
	if pools_fed:
		return
	_dead_s += delta
	if _dead_s < tuning.feed_after_s:
		return
	pools_fed = true
	_feed(wounds)
	if last_piece != null and is_instance_valid(last_piece) and last_piece.has_meta(&"ragdoll") and piece_wounds != null:
		_feed(piece_wounds)


func _feed(from: ExactWounds) -> void:
	var tuning: ExactCuts = ExactCuts.tuning()
	var at: Vector3 = from.lowest_blood(0.0, INF, true)
	if at == Vector3.INF:
		return
	var depth: float = 0.0
	for w: ExactWound in from.wounds():
		depth += w.depth
	BloodFx.feed_pool(at, lerpf(tuning.feed_radius_m.x, tuning.feed_radius_m.y, clampf((depth - 0.5) / 2.5, 0.0, 1.0)),
			tuning.feed_grow_s)
	ExactSmashLook.pool_under_skull(from, tuning)


## The piece wears the body's wounds on a material of its own, so that its blood runs follow its own fall.
func _fork_wounds(piece: Node3D, cut_material: Material) -> void:
	if piece == null:
		return
	var limb: SeveredLimb = piece as SeveredLimb
	var mesh: MeshInstance3D = limb.mesh_instance() if limb != null else null
	if limb == null:
		mesh = piece.get_meta(&"mesh")
	var rig: Skeleton3D = mesh.get_parent() as Skeleton3D if mesh != null else null
	if rig == null:
		return
	piece_wounds = wounds.fork(rig, mesh, piece)
	ExactPiece._dress(mesh, mesh.mesh as ArrayMesh, piece_wounds.material(), cut_material)


## The brigand's torch of a parted torso: with whichever half holds more of the left arm's skin. A cut arm or hand drops it
## instead (CombatActor.drop_torch, by the Dismemberment's `severed`).
func _hand_over_torch(job: Job, piece: Node3D) -> void:
	var mount: Node3D = _skeleton.get_node_or_null("TorchMount") as Node3D
	if not job.torso or mount == null or mount.is_queued_for_deletion() or piece == null:
		return
	var map: SegmentMap = _cutter.segment_map()
	var bind: int = map.main_bind[DismemberRules.HAND_L]
	if bind >= 0 and job.result.off_weight[bind] > job.result.keep_weight[bind]:
		var mesh: MeshInstance3D = piece.get_meta(&"mesh")
		mount.reparent(mesh.get_parent(), false)


## Spray from both faces of the cut, a pool under it, the sounds: at the true centre of the cut.
func _gore(job: Job, piece: Node3D) -> void:
	if DismemberGuard.reduced_gore or job.result.cap_bind < 0:
		return
	var tuning: DismemberTuning = _cutter.tuning
	var bind: int = job.result.cap_bind
	var map: SegmentMap = _cutter.segment_map()
	var bone: int = _skeleton.find_bone(map.bind_names[bind])
	if bone < 0:
		return
	var at_hit: Transform3D = job.cut.pose[bind] * map.bind_pose(bind).affine_inverse()
	var local: Vector3 = at_hit.affine_inverse() * job.result.cap_centre
	var out: Vector3 = (at_hit.basis.inverse() * job.cut.plane.normal).normalized()
	var att: BoneAttachment3D = BoneAttachment3D.new()
	att.name = "Stump_exact"
	att.bone_name = _skeleton.get_bone_name(bone)
	_skeleton.add_child(att)
	BloodFx.spray(att, local, out, tuning.spray_body_s)
	get_tree().create_timer(tuning.spray_body_s + 1.0).timeout.connect(att.queue_free)
	var world: Vector3 = _skeleton.global_transform * (_skeleton.get_bone_global_pose(bone) * local)
	if not job.bone_rung:
		Audio.play_cue(&"hit_bone", world)
	Audio.play_cue(&"blood_splat", world)
	BloodFx.pool(world, tuning.pool_body_radius_m)
	_spatter_stump(job.segment)
	var limb: SeveredLimb = piece as SeveredLimb
	if not job.killed and job.burst == null:
		FleshPieces.burst(world, job.direction, GoreTuning.current().pieces_kill, false)
	if limb != null:
		var back: Vector3 = -(_skeleton.global_transform.basis * (_skeleton.get_bone_global_pose(bone).basis * out)).normalized()
		BloodFx.spray(limb, limb.to_local(world), limb.global_transform.basis.inverse() * back, tuning.spray_limb_s)
		limb.landed.connect(func(l: SeveredLimb) -> void:
			BloodFx.pool(l.global_position + Vector3.UP * 0.3, tuning.pool_limb_radius_m))


## The drops a gore level adds to those of a standing wounded man.
func _drip_more(delta: float) -> void:
	var rate: float = GoreTuning.current().drips
	if rate <= 1.0:
		return
	_more_drip_left -= delta
	if _more_drip_left > 0.0:
		return
	var tuning: ExactCuts = ExactCuts.tuning()
	_more_drip_left = tuning.drip_every_s.x / (rate - 1.0)
	var from: Vector3 = wounds.lowest_blood(tuning.trickle_from_depth, tuning.drip_for_s)
	if from != Vector3.INF:
		BloodFx.drip(from, true)


## Spatter and runs on the man himself, at a gore level: round the wound just made, down his front from a broken head,
## and over most of it after a kill.
func _spatter(wound: ExactWound, result: HitResult) -> void:
	var gore: GoreTuning = GoreTuning.current()
	if gore.spatter_m <= 0.0 or wound == null or wound.points.is_empty():
		return
	var at: Vector3 = wound.points[floori(float(wound.points.size()) / 2.0)]
	var down: Vector3 = wounds.rest_gravity(wound.bone)
	var side: Vector3 = wound.normals[floori(float(wound.normals.size()) / 2.0)]
	side = side - down * side.dot(down)
	side = side.normalized() if side.length() > 0.1 else wound.normals[0]
	var head: bool = result.part == Enums.BodyPart.HEAD
	wounds.add_blot(at, gore.spatter_m * (0.7 if head else 1.0), side, down, gore.spatter_run_m, 0.34)
	if head:                                           # it sheets on down the neck and the chest
		var neck: Vector3 = _rest_joint("neck_01")
		if neck != Vector3.INF:
			var front: Vector3 = _rest_side(_struck_along, "spine_03", down)
			wounds.add_blot(neck + front * 0.11 + down * 0.07, gore.spatter_m * 1.1, front, down, gore.spatter_run_m * 1.3, 0.55)
	if result.killed and gore.drench_m > 0.0:
		var chest: Vector3 = _rest_joint("spine_03")
		if chest != Vector3.INF:
			var before: Vector3 = _rest_side(_struck_along, "spine_03", down)
			wounds.add_blot(chest + before * 0.12, gore.drench_m, before, down, gore.spatter_run_m, 0.34)


## A part cut off soaks what is left of it and the side under it.
func _spatter_stump(segment: int) -> void:
	var gore: GoreTuning = GoreTuning.current()
	if gore.spatter_m <= 0.0 or DismemberGuard.reduced_gore or wounds == null:
		return
	var arm: bool = segment in [DismemberRules.ARM_UP_L, DismemberRules.ARM_LO_L, DismemberRules.ARM_UP_R, DismemberRules.ARM_LO_R]
	if not arm:
		return
	var letter: String = "l" if segment in [DismemberRules.ARM_UP_L, DismemberRules.ARM_LO_L] else "r"
	var chest: Vector3 = _rest_joint("spine_03")
	var shoulder: Vector3 = _rest_joint("upperarm_" + letter)
	var elbow: Vector3 = _rest_joint("lowerarm_" + letter)
	var bone: int = _skeleton.find_bone("spine_03")
	if chest == Vector3.INF or shoulder == Vector3.INF or elbow == Vector3.INF or bone < 0:
		return
	var down: Vector3 = wounds.rest_gravity(bone)
	var side: Vector3 = _rest_side(_struck_along, "spine_03", down)
	var sleeve: Vector3 = shoulder.lerp(elbow, 0.75)
	wounds.add_blot(sleeve + side * 0.04, gore.spatter_m, side, (elbow - shoulder).normalized() * -1.0, 0.16, 0.6)
	var flank: Vector3 = chest.lerp(shoulder, 0.75) + down * 0.14
	wounds.add_blot(flank + side * 0.08, gore.spatter_m * 1.25, side, down, gore.spatter_run_m * 1.3, 0.55)


## The side of the body a blow flying along `direction` (world) came from, as a level way in rest space.
func _rest_side(direction: Vector3, bone_name: String, down: Vector3) -> Vector3:
	var bone: int = _skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.BACK
	var posed: Vector3 = _skeleton.global_transform.basis.inverse() * -direction
	var side: Vector3 = _rest_frame(bone).inverse() * (_skeleton.get_bone_global_pose(bone).basis.orthonormalized().inverse() * posed)
	side = side - down * side.dot(down)
	return side.normalized() if side.length() > 0.1 else Vector3.BACK


## Where a bone's joint is in the rest space of the mesh; INF without that bone.
func _rest_joint(bone_name: String) -> Vector3:
	var bone: int = _skeleton.find_bone(bone_name)
	if bone < 0:
		return Vector3.INF
	return _bind_of(bone).affine_inverse().origin


func _rest_frame(bone: int) -> Basis:
	return _bind_of(bone).basis.orthonormalized()


func _bind_of(bone: int) -> Transform3D:
	var skin: Skin = _body.skin
	if skin != null:
		var bone_name: StringName = _skeleton.get_bone_name(bone)
		for i: int in range(skin.get_bind_count()):
			if skin.get_bind_name(i) == bone_name or (skin.get_bind_name(i) == &"" and skin.get_bind_bone(i) == bone):
				return skin.get_bind_pose(i)
	return _skeleton.get_bone_global_rest(bone).affine_inverse()


## A gore level makes the wound wider than it was worked out (its length is set where it is made, its soak by the shader).
func _gorier(made: ExactWound) -> void:
	var gore: GoreTuning = GoreTuning.current()
	made.half_width_m *= gore.crush_width if made.kind == ExactWound.Kind.CRUSH else gore.wound_width


## Takes the head off a body that died of the blow, to throw it away in pieces: the mesh is cut at the neck as for a
## beheading, but nothing is marked severed, so no rule sees anything. False when it has no head to lose.
func _start_burst(crush: Crush) -> bool:
	if _job != null or (_cutter.severed_mask & DismemberRules.bit(DismemberRules.HEAD)) != 0 \
			or (_segment_map().present_mask & DismemberRules.bit(DismemberRules.HEAD)) == 0:
		return false
	var neck: PackedVector3Array = bone_line(_skeleton, DismemberRules.HEAD)
	if neck.is_empty():
		return false
	var up: Vector3 = (neck[1] - neck[0]).normalized()
	var axis: Vector3 = up.cross(crush.to_skel.basis * crush.info.direction)
	var normal: Vector3 = up.rotated(axis.normalized(), 0.4) if axis.length() > 0.01 else up     # torn off aslant
	var contact: Vector3 = neck[0].lerp(neck[1], 0.3)
	var job: Job = Job.new()
	job.segment = DismemberRules.HEAD
	job.burst = crush
	job.killed = true
	job.direction = crush.info.direction
	job.damage = crush.result.damage_dealt
	job.src = MeshSlicer.read(_body.mesh as ArrayMesh)
	job.cut = plan_cut(_skeleton, _pose(), Plane(normal, contact), DismemberRules.HEAD, contact,
			_cutter.severed_mask & ~_cutter.exact_mask)
	job.cut.gone = _cutter.severed_mask
	for s: int in range(DismemberRules.SEGMENTS):
		if (_cutter.severed_mask >> s) & 1 == 1:
			job.cut.region[s] = 0
	job.cut.map = _cutter.segment_map()
	job.task = WorkerThreadPool.add_task(job.run, true, "exact head burst")
	_job = job
	return true


var _burst_rest: Array[Callable] = []            # what a burst head still throws, a part a tick


## Where the head was: flesh, bone and hair, and a great spray.
func _burst_head(job: Job) -> void:
	var bone: int = _skeleton.find_bone("Head")
	var at: Vector3 = _skeleton.global_transform * (_skeleton.get_bone_global_pose(bone).origin + Vector3.UP * 0.07)
	var gore: GoreTuning = GoreTuning.current()
	FleshPieces.burst(at, job.direction, gore.pieces_kill, true, true)
	FleshPieces.burst(at, job.direction, gore.pieces_heavy, true)
	# (the clots and the spray cost 2 ms and 1 ms: each on a tick of its own, so that no frame has it all)
	_burst_rest.append(func() -> void: BloodFx.clots(at, Vector3.UP, 1.5))
	_burst_rest.append(func() -> void: BloodFx.spawn_hit(at, job.direction + Vector3.UP * 0.6, 1.0, BloodFx.Kind.SLASH, false, false,
			job.direction + Vector3.UP * 0.4))


## The next part of what a burst head throws; `all` of it for tools and tests.
func _burst_on(all: bool) -> void:
	while not _burst_rest.is_empty():
		var part: Callable = _burst_rest.pop_front()
		part.call()
		if not all:
			return


func _bleed(info: HitInfo, result: HitResult, blow: BladePlane.Blow, wound: ExactWound, again: bool) -> void:
	var gore: GoreTuning = GoreTuning.current()
	var heavy: bool = info.kind == Enums.MoveKind.HEAVY
	var count: Vector2i = gore.pieces_kill if result.killed else (gore.pieces_heavy if heavy else gore.pieces_light)
	FleshPieces.burst(blow.struck_at, info.direction, count, heavy or wound.kind == ExactWound.Kind.CRUSH, false,
			not heavy and not result.killed)
	_struck_along = blow.struck_at - blow.eye     # (a swing's own way is across him or down: not the side it faces)
	_spatter(wound, result)
	var severity: float = clampf(result.damage_dealt / 16.0, 0.2, 1.0) * blow.wound.blood
	if wound.kind == ExactWound.Kind.CRUSH:
		# clots thrown out all round from the hit: few at first, many off a spot already broken
		var much: float = 0.2 + 0.35 * wound.force
		if not DismemberGuard.reduced_gore:
			BloodFx.smear_held(result.part == Enums.BodyPart.HEAD)
		BloodFx.clots(blow.struck_at, info.direction + Vector3.UP * 0.35, much * (ExactCuts.tuning().crush_again_blood if again else 1.0))
		return
	var kind: BloodFx.Kind = BloodFx.Kind.PIERCE if wound.kind == ExactWound.Kind.STAB else BloodFx.Kind.SLASH
	if wound.shape == ExactWound.Shape.SLIT:
		kind = BloodFx.Kind.PIERCE
		severity = minf(severity * ExactCuts.tuning().thrust_soak, 1.0)
	BloodFx.spawn_hit(blow.struck_at, info.direction + Vector3.UP * 0.25, severity, kind)


# ------------------------------------------------------------------------------------------------ punctures and crushes
## A place on the skin.
class Spot extends RefCounted:
	var posed: Vector3 = Vector3.ZERO    # skeleton space, in the pose of the blow
	var rest: Vector3 = Vector3.ZERO
	var normal: Vector3 = Vector3.BACK   # rest
	var vertex: int = 0
	var segment: int = -1
	var tri: int = -1
	var gear: bool = false


## The nearest flesh or cloth that the ray from `from` along `dir` (skeleton space) meets; null when it meets none, or gear
## well before it (a hat, a shield: the wound would be on the gear, and gear takes none). `beside_m`: a ray that passes the
## skin by this little still marks it where it passes nearest.
## `only`: the triangles looked at (empty: all of them).
func _meet(src: MeshSlicer.Source, posed: PackedVector3Array, from: Vector3, dir: Vector3, beside_m: float,
		only: PackedInt32Array = PackedInt32Array()) -> Spot:
	var hidden: int = _hidden()
	var best: float = INF
	var best_t: int = -1
	var gear_at: float = INF
	var near: float = beside_m * beside_m
	var near_t: int = -1
	var looked: PackedInt32Array = only
	var whole: bool = only.is_empty() and _lazy == null
	# a lazy pose looks first only at what the ray itself meets: the near miss counts only when it meets nothing at all
	var widths: PackedFloat32Array = PackedFloat32Array([beside_m])
	if only.is_empty() and _lazy != null:
		widths = PackedFloat32Array([0.001, beside_m] if beside_m > 0.001 else [0.001])
	for width: float in widths:
		if best_t >= 0 or gear_at != INF:
			break
		near = beside_m * beside_m
		near_t = -1
		if only.is_empty() and _lazy != null:
			looked = _lazy.along(from, dir, width)
		for n: int in range(src.tri_seg.size() if whole else looked.size()):
			var t: int = n if whole else looked[n]
			var i0: int = src.indices[t * 3]
			var a: Vector3 = posed[i0]
			var v: Vector3 = a - from
			var along: float = v.dot(dir)
			var off: float = (v - dir * along).length_squared()
			if (off > 0.09 and _far(posed[src.indices[t * 3 + 1]], from, dir) and _far(posed[src.indices[t * 3 + 2]], from, dir)) \
					or along < -0.6:
				continue
			if src.tri_cap[t] >= 0 or ((hidden >> src.tri_seg[t]) & 1) == 1 or _off_target(src, posed, t):
				continue
			var b: Vector3 = posed[src.indices[t * 3 + 1]]
			var c: Vector3 = posed[src.indices[t * 3 + 2]]
			# front faces are clockwise: (c - a) x (b - a) points out of the body
			if (c - a).cross(b - a).dot(-dir) <= 0.0:
				continue
			var gear: bool = src.colors[i0].a < 0.5
			var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, a, b, c)
			if hit != null:
				var at: Vector3 = hit
				var d: float = (at - from).dot(dir)
				if gear:
					gear_at = minf(gear_at, d)
				elif d < best:
					best = d
					best_t = t
			elif not gear and near_t != -2:
				var middle: Vector3 = (a + b + c) / 3.0 - from
				var miss: float = (middle - dir * middle.dot(dir)).length_squared()
				if miss < near:
					near = miss
					near_t = t
	if best_t < 0 and gear_at == INF and near_t >= 0:
		var middle: Vector3 = (posed[src.indices[near_t * 3]] + posed[src.indices[near_t * 3 + 1]] + posed[src.indices[near_t * 3 + 2]]) / 3.0
		return _spot(src, posed, near_t, middle)
	if best_t < 0 or best - gear_at > ExactCuts.tuning().gear_reach_m:
		return null
	return _spot(src, posed, best_t, from + dir * best)


## More than 0.3 m from the ray (a large triangle may be crossed by it with one corner far off).
static func _far(point: Vector3, from: Vector3, dir: Vector3) -> bool:
	var v: Vector3 = point - from
	return (v - dir * v.dot(dir)).length_squared() > 0.09


func _spot(src: MeshSlicer.Source, posed: PackedVector3Array, t: int, at: Vector3) -> Spot:
	var i0: int = src.indices[t * 3]
	var i1: int = src.indices[t * 3 + 1]
	var i2: int = src.indices[t * 3 + 2]
	var share: Vector3 = Geometry3D.get_triangle_barycentric_coords(at, posed[i0], posed[i1], posed[i2])
	var out: Spot = Spot.new()
	out.posed = at
	out.rest = _rest(src, i0) * share.x + _rest(src, i1) * share.y + _rest(src, i2) * share.z
	out.normal = (src.normals[i0] * share.x + src.normals[i1] * share.y + src.normals[i2] * share.z).normalized()
	out.vertex = i0
	out.segment = src.tri_seg[t]
	out.tri = t
	out.gear = src.colors[i0].a < 0.5
	return out


## A puncture at each point of what struck, or a crushed patch where it landed.
func _points(src: MeshSlicer.Source, posed: PackedVector3Array, wound_class: ExactWoundClass, found: Anchor, to_skel: Transform3D,
		blow: BladePlane.Blow, info: HitInfo, result: HitResult) -> ExactWound:
	var tuning: ExactCuts = ExactCuts.tuning()
	var eye: Vector3 = to_skel * blow.eye
	var aim: Vector3 = to_skel * (blow.contact if blow.ray else found.at)
	var forward: Vector3 = (aim - eye).normalized()
	if blow.ray:
		forward = (to_skel.basis * blow.along).normalized()
		eye = aim - forward * RAY_BACK_M
	var fork: bool = wound_class.tines and not blow.tines.is_empty() and not blow.ray
	var spots: Array[Spot] = []
	if fork:
		spots = _tines(src, posed, eye, to_skel, blow, found.segment, to_skel * found.at)
	else:
		var spot: Spot = _meet(src, posed, eye, forward, BESIDE_M)
		if spot != null and wound_class.kind == ExactWound.Kind.CRUSH and result.part == Enums.BodyPart.TORSO:
			spot = _under_chin(src, posed, spot, eye, forward)
		if spot != null:
			spots.append(spot)
	if spots.is_empty():
		return null
	_spots = spots
	var weight: float = clampf(info.damage / tuning.gash_damage_full, 0.0, 1.0)
	var wound: ExactWound = ExactWound.new()
	wound.kind = wound_class.kind
	wound.half_width_m = lerpf(wound_class.half_width_m.x, wound_class.half_width_m.y, weight)
	wound.depth = wound_class.depth.y if result.killed else clampf(weight, wound_class.depth.x, wound_class.depth.y)
	last_posed = PackedVector3Array()
	for spot: Spot in spots:
		wound.points.append(spot.rest)
		wound.normals.append(spot.normal)
		last_posed.append(spot.posed)
	var middle: Spot = spots[floori(float(spots.size()) / 2.0)]
	wound.bone = _main_bone(src, middle.vertex)
	if fork:
		var heavy: bool = info.kind == Enums.MoveKind.HEAVY
		wound.mark = true
		wound.on_gear = true
		wound.depth = 1.0 if heavy else wound.depth
		wound.stretch = (tuning.tine_stretch.y if heavy else tuning.tine_stretch.x) * GoreTuning.current().wound_length
		var drawn: PackedVector3Array = blow.drawn[blow.drawn.size() - 1]
		var pull: Vector3 = (to_skel.basis * (drawn[0] - drawn[1])).normalized() + Vector3.DOWN * 0.5
		wound.way = _rest_dir(src, posed, middle.tri, pull)
	# The head's skin takes a small wound. So does a mantle or a hood hanging over the chest, which wears its segment: an
	# arrow or a bolt there shows a small ring round its shaft. (An edge is sized by _gash, a blade's thrust by _slit.)
	if middle.segment == DismemberRules.HEAD and not fork and wound.kind != ExactWound.Kind.CRUSH:
		wound.half_width_m *= tuning.head_width
		wound.depth = minf(wound.depth, tuning.head_depth)
		wound.soak_scale = tuning.head_soak
	return wound


## Where each tine of the drawn fork goes in: along its own drawn path over the ticks of the blow, so a tine that misses
## leaves no hole. When none meets the body at all (a blow counted by the weapon's sweep that the drawn fork passes by), the
## whole fork is shifted onto the struck body as little as it has to be, and its tines keep their places to one another.
## A blow aimed at the head goes onto the head when no drawn tine goes into it.
func _tines(src: MeshSlicer.Source, posed: PackedVector3Array, eye: Vector3, to_skel: Transform3D, blow: BladePlane.Blow,
		struck: int, at: Vector3) -> Array[Spot]:
	var paths: Array[PackedVector3Array] = BladePlane.tine_paths()
	if paths.size() != blow.tines.size():          # no drawn model (a blow made by hand): the drawn line, spread
		paths.clear()
		for tine: Vector3 in blow.tines:
			var path: PackedVector3Array = PackedVector3Array()
			for i: int in range(blow.drawn.size() - 1, -1, -1):
				path.append(blow.drawn[i][0] + tine)
				path.append(blow.drawn[i][1] + tine)
			paths.append(path)
	for path: PackedVector3Array in paths:
		for i: int in range(path.size()):
			path[i] = to_skel * path[i]
	var long: float = ExactCuts.tuning().tine_length_m * to_skel.basis.x.length()          # (a scaled body's skeleton)
	var near: PackedInt32Array = _round_paths(src, posed, paths, long)
	var out: Array[Spot] = []
	var head: PackedVector3Array = _head_axis
	_head_axis = PackedVector3Array()          # a tine leaves its hole where it goes in, wherever the blow was aimed
	for path: PackedVector3Array in paths:
		var spot: Spot = _tine(src, posed, path, near, long)
		if spot != null:
			out.append(spot)
	_head_axis = head
	tines_touching = out.size()
	# (a blow aimed at the head is a blow to the head: when no tine goes into it as drawn, the fork is shifted onto it)
	var on_head: bool = head.is_empty()
	for spot: Spot in out:
		on_head = on_head or spot.segment == DismemberRules.HEAD
	if not out.is_empty() and on_head:
		return out
	out.clear()
	return _shifted(src, posed, eye, paths, struck, at)


## The triangles that the box round the drawn tines can reach.
func _round_paths(src: MeshSlicer.Source, posed: PackedVector3Array, paths: Array[PackedVector3Array], long: float) -> PackedInt32Array:
	var box: AABB = AABB(paths[0][1], Vector3.ZERO)
	for path: PackedVector3Array in paths:
		for i: int in range(0, path.size() - 1, 2):
			box = box.expand(path[i + 1])
			box = box.expand(path[i + 1] + (path[i] - path[i + 1]).limit_length(long))
	box = box.grow(0.01)
	var out: PackedInt32Array = PackedInt32Array()
	var looked: PackedInt32Array = PackedInt32Array()
	if _lazy != null:
		for k: int in range(_lazy.boxes.size()):
			if box.intersects(_lazy.boxes[k]):
				looked.append_array(_lazy.blocks.tris[k])
		return looked                       # (`_meet_any` finds its own there: this only says whether there is any)
	for t: int in range(src.tri_seg.size()):
		var a: Vector3 = posed[src.indices[t * 3]]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		if box.intersects(AABB(a, Vector3.ZERO).expand(b).expand(c).grow(0.001)):
			out.append(t)
	return out


## Where one tine goes in; null when its drawn path never meets the body. `path`: pairs (a point down the shaft, the tip),
## newest first (skeleton space). First the tick on which the tine stands deepest in the body; failing that the way its tip
## went from tick to tick (a graze); failing that the far side, for a tine drawn inside the body from the first.
func _tine(src: MeshSlicer.Source, posed: PackedVector3Array, path: PackedVector3Array, near: PackedInt32Array, long: float) -> Spot:
	if near.is_empty():
		return null
	var best: Spot = null
	var deepest: float = -1.0
	for backs: bool in [false, true]:
		for i: int in range(0, path.size() - 1, 2):
			var tip: Vector3 = path[i + 1]
			var back: Vector3 = (path[i] - tip).limit_length(long)
			if back.length() < 0.01:
				continue
			var spot: Spot = _meet_any(src, posed, tip + back, -back.normalized(), back.length(), near, backs)
			if spot != null and tip.distance_to(spot.posed) > deepest:
				deepest = tip.distance_to(spot.posed)
				best = spot
		if best != null:
			return best
		for i: int in range(path.size() - 3, 0, -2):          # oldest first
			var way: Vector3 = path[i] - path[i + 2]
			if way.length() < 0.002:
				continue
			var spot: Spot = _meet_any(src, posed, path[i + 2], way.normalized(), way.length(), near, backs)
			if spot != null:
				return spot
	return null


## The fork moved across its own shaft as little as it must be to stand on the struck part (segment `struck`), and then by
## up to SHIFT_MORE_M farther if that puts more of its tines on the body. `at`: the point struck (skeleton space).
func _shifted(src: MeshSlicer.Source, posed: PackedVector3Array, eye: Vector3, paths: Array[PackedVector3Array], struck: int,
		at: Vector3) -> Array[Spot]:
	var out: Array[Spot] = []
	var pair: int = 0                    # the tick on which the drawn tines came nearest the point struck
	var closest: float = INF
	for i: int in range(0, paths[0].size() - 1, 2):
		var mean: Vector3 = Vector3.ZERO
		for path: PackedVector3Array in paths:
			mean += path[i + 1] / float(paths.size())
		if mean.distance_squared_to(at) < closest:
			closest = mean.distance_squared_to(at)
			pair = i
	var way: Vector3 = Vector3.ZERO
	var middle: Vector3 = Vector3.ZERO
	for path: PackedVector3Array in paths:
		way += (path[pair + 1] - path[pair]).normalized()
		middle += path[pair + 1] / float(paths.size())
	# (aimed at the head, it goes in as it is seen: the shaft may still point anywhere)
	way = way.normalized() if way.length() > 0.01 and _head_axis.is_empty() else (at - eye).normalized()
	var across: Vector3 = way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var up: Vector3 = across.cross(way)
	var centre: Vector2 = Vector2((at - middle).dot(across), (at - middle).dot(up))
	# the body seen along the shaft, on a grid: 1 there is body in the cell, 2 it is the struck part
	var half: int = ceili(SHIFT_MOST_M / SHIFT_CELL_M)
	var side: int = half * 2 + 1
	var grid: PackedByteArray = PackedByteArray()
	grid.resize(side * side)
	var hidden: int = _hidden()
	_all_posed()                         # (every side of the body as seen down the shaft)
	var parts: Array[int] = [struck]
	if struck == DismemberRules.TORSO or struck == DismemberRules.PELVIS:
		parts = [DismemberRules.TORSO, DismemberRules.PELVIS]
	for t: int in range(src.tri_seg.size()):
		var i0: int = src.indices[t * 3]
		if src.tri_cap[t] >= 0 or ((hidden >> src.tri_seg[t]) & 1) == 1 or src.colors[i0].a < 0.5:
			continue
		var a: Vector3 = posed[i0]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		if (c - a).cross(b - a).dot(way) >= 0.0 or absf((a - at).dot(way)) > SHIFT_DEEP_M:
			continue
		var bit: int = 3 if parts.has(src.tri_seg[t]) and not _off_target(src, posed, t) else 1
		var flat: PackedVector2Array = PackedVector2Array()
		for p: Vector3 in [a, b, c]:
			flat.append(Vector2((p - middle).dot(across), (p - middle).dot(up)) - centre)
		var low: Vector2 = flat[0].min(flat[1]).min(flat[2])
		var high: Vector2 = flat[0].max(flat[1]).max(flat[2])
		for y: int in range(maxi(ceili(low.y / SHIFT_CELL_M), -half), mini(floori(high.y / SHIFT_CELL_M), half) + 1):
			for x: int in range(maxi(ceili(low.x / SHIFT_CELL_M), -half), mini(floori(high.x / SHIFT_CELL_M), half) + 1):
				if Geometry2D.point_is_inside_triangle(Vector2(x, y) * SHIFT_CELL_M, flat[0], flat[1], flat[2]):
					var k: int = (y + half) * side + x + half
					grid[k] = grid[k] | bit
	var tips: PackedVector2Array = PackedVector2Array()
	for path: PackedVector3Array in paths:
		var off: Vector3 = path[pair + 1] - middle
		tips.append(Vector2(off.dot(across), off.dot(up)))
	# every shift that stands a tine on the struck part: (length, tines on the body, x, y in cells)
	var fits: Array[Vector4i] = []
	var shortest: int = 1 << 30
	var from_x: int = -half
	var to_x: int = half
	var from_y: int = -half
	var to_y: int = half
	if not _head_axis.is_empty():                  # aimed at the head: the middle tine on the point struck
		var mid_tine: int = 0
		for i: int in range(tips.size()):
			mid_tine = i if tips[i].length_squared() < tips[mid_tine].length_squared() else mid_tine
		from_x = roundi(-tips[mid_tine].x / SHIFT_CELL_M)
		from_y = roundi(-tips[mid_tine].y / SHIFT_CELL_M)
		to_x = from_x
		to_y = from_y
	var cells: PackedInt32Array = PackedInt32Array()       # where the tines stand in the grid with no shift
	for tip: Vector2 in tips:
		cells.append(roundi(tip.x / SHIFT_CELL_M))
		cells.append(roundi(tip.y / SHIFT_CELL_M))
	for y: int in range(from_y, to_y + 1):
		for x: int in range(from_x, to_x + 1):
			var on_body: int = 0
			var on_struck: int = 0
			for k: int in range(0, cells.size(), 2):
				var cx: int = cells[k] + x
				var cy: int = cells[k + 1] + y
				if cx < -half or cx > half or cy < -half or cy > half:
					continue
				var bits: int = grid[(cy + half) * side + cx + half]
				if bits != 0:
					on_body += 1
					on_struck += bits >> 1
			if on_struck > 0:
				var long_mm: int = roundi((centre + Vector2(x, y) * SHIFT_CELL_M).length() * 1000.0)
				shortest = mini(shortest, long_mm)
				fits.append(Vector4i(long_mm, on_body, x, y))
	var best: Vector2 = Vector2.INF
	var most: int = 0
	var least: int = 1 << 30
	for fit: Vector4i in fits:
		if fit.x <= shortest + roundi(SHIFT_MORE_M * 1000.0) and (fit.y > most or (fit.y == most and fit.x < least)):
			most = fit.y
			least = fit.x
			best = centre + Vector2(fit.z, fit.w) * SHIFT_CELL_M
	if best == Vector2.INF:
		return out
	var all: PackedInt32Array = PackedInt32Array()
	for path: PackedVector3Array in paths:
		var from: Vector3 = path[pair + 1] + across * best.x + up * best.y
		from += way * (at - from).dot(way)                        # level with the point struck
		var spot: Spot = null
		for nudge: Vector2 in NUDGES:
			spot = _meet_any(src, posed, from - way * SHIFT_DEEP_M + (across * nudge.x + up * nudge.y) * SHIFT_CELL_M, way,
					SHIFT_DEEP_M * 2.0, all)
			if spot != null:
				break
		if spot != null:
			out.append(spot)
	return out


## A blow on the chest of a bent head's owner lands on the chest, not on the face that hangs over it: the first place
## below that is not the head's.
func _under_chin(src: MeshSlicer.Source, posed: PackedVector3Array, spot: Spot, eye: Vector3, forward: Vector3) -> Spot:
	var down: int = 1
	var out: Spot = spot
	while out != null and out.segment == DismemberRules.HEAD and down <= 3:
		var at: Vector3 = spot.posed + Vector3.DOWN * 0.08 * float(down)
		out = _meet(src, posed, eye, (at - eye).normalized(), 0.0)
		down += 1
	return out if out != null else spot


## The nearest skin, cloth or gear lying on the body that the ray meets within `far`; gear with no flesh near it (a shield
## held off the body) takes no hole, and nothing behind it does. `only`: the triangles looked at (empty: all); `backs`: also
## those facing away.
func _meet_any(src: MeshSlicer.Source, posed: PackedVector3Array, from: Vector3, dir: Vector3, far: float,
		only: PackedInt32Array = PackedInt32Array(), backs: bool = false) -> Spot:
	var hidden: int = _hidden()
	var best: float = far
	var best_t: int = -1
	# (a lazy pose: `only` is what the drawn tines can reach, and whatever this stretch meets is in it)
	var looked: PackedInt32Array = only if _lazy == null else _lazy.across(from, from + dir * far)
	var whole: bool = only.is_empty() and _lazy == null
	for n: int in range(src.tri_seg.size() if whole else looked.size()):
		var t: int = n if whole else looked[n]
		var i0: int = src.indices[t * 3]
		var a: Vector3 = posed[i0]
		var v: Vector3 = a - from
		if (v - dir * v.dot(dir)).length_squared() > 0.09 and _far(posed[src.indices[t * 3 + 1]], from, dir) \
				and _far(posed[src.indices[t * 3 + 2]], from, dir):
			continue
		if src.tri_cap[t] >= 0 or ((hidden >> src.tri_seg[t]) & 1) == 1 or _off_target(src, posed, t):
			continue
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		if not backs and (c - a).cross(b - a).dot(-dir) <= 0.0:
			continue
		var hit: Variant = Geometry3D.ray_intersects_triangle(from, dir, a, b, c)
		if hit == null:
			continue
		var at: Vector3 = hit
		var d: float = (at - from).dot(dir)
		if d < best:
			best = d
			best_t = t
	if best_t < 0:
		return null
	var out: Spot = _spot(src, posed, best_t, from + dir * best)
	if out.gear and not _on_body(src, posed, out.posed):
		return null
	return out


## Flesh or cloth lies within gear_reach_m of `at`: the gear there lies on the body.
func _on_body(src: MeshSlicer.Source, posed: PackedVector3Array, at: Vector3) -> bool:
	var reach: float = ExactCuts.tuning().gear_reach_m
	var looked: PackedInt32Array = PackedInt32Array()
	if _lazy != null:
		for b: int in range(_lazy.boxes.size()):
			# (a triangle counts from a little past its own edge)
			if _lazy.near(b, at, reach + ON_BODY_MARGIN_M):
				_lazy.take(b, looked)
	for n: int in range(src.tri_seg.size() if _lazy == null else looked.size()):
		var t: int = n if _lazy == null else looked[n]
		var i0: int = src.indices[t * 3]
		if src.colors[i0].a < 0.5 or src.tri_cap[t] >= 0 or at.distance_squared_to(posed[i0]) > 0.25:
			continue
		var a: Vector3 = posed[i0]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		var normal: Vector3 = (c - a).cross(b - a)
		if normal.length_squared() < 1e-14:
			continue
		var on: Vector3 = Plane(normal.normalized(), a).project(at)
		var share: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, a, b, c)
		if minf(share.x, minf(share.y, share.z)) >= -0.05 and at.distance_to(on) <= reach:
			return true
		if at.distance_to((a + b + c) / 3.0) <= reach:
			return true
	return false


## `way` (posed, skeleton space) as a direction along the skin of triangle `t` in the rest space of the mesh.
static func _rest_dir(src: MeshSlicer.Source, posed: PackedVector3Array, t: int, way: Vector3) -> Vector3:
	var i0: int = src.indices[t * 3]
	var i1: int = src.indices[t * 3 + 1]
	var i2: int = src.indices[t * 3 + 2]
	var e1: Vector3 = posed[i1] - posed[i0]
	var e2: Vector3 = posed[i2] - posed[i0]
	var g11: float = e1.dot(e1)
	var g12: float = e1.dot(e2)
	var g22: float = e2.dot(e2)
	var det: float = g11 * g22 - g12 * g12
	if det < 1e-14:
		return Vector3.ZERO
	var a: float = (g22 * way.dot(e1) - g12 * way.dot(e2)) / det
	var b: float = (g11 * way.dot(e2) - g12 * way.dot(e1)) / det
	var out: Vector3 = (_rest(src, i1) - _rest(src, i0)) * a + (_rest(src, i2) - _rest(src, i0)) * b
	return out.normalized() if out.length() > 0.00001 else Vector3.ZERO


## A thrust or a point of a blade: a narrow slit with pointed ends, as long as the blade is wide, lying as the blade is held.
func _slit(made: ExactWound, src: MeshSlicer.Source, posed: PackedVector3Array, to_skel: Transform3D, blow: BladePlane.Blow) -> void:
	var spot: Spot = _spots[0]
	var flat: Vector3 = blow.flat if not blow.ray else blow.along.cross(Vector3.UP)
	if flat.length() < 0.01:
		flat = blow.up.cross(blow.along)
	var across: Vector3 = _rest_dir(src, posed, spot.tri, to_skel.basis * flat.normalized())
	if across == Vector3.ZERO:
		return
	var at: Vector3 = made.points[0]
	var half: float = blow.wound.slit_m * 0.5 * GoreTuning.current().wound_length
	made.kind = ExactWound.Kind.GASH
	made.shape = ExactWound.Shape.SLIT
	made.points = PackedVector3Array([at - across * half, at, at + across * half])
	made.normals = PackedVector3Array([made.normals[0], made.normals[0], made.normals[0]])
	made.half_width_m = blow.wound.slit_half_m
	made.depth = 1.0
	made.soak_scale = ExactCuts.tuning().thrust_soak
	last_posed = PackedVector3Array([spot.posed])


## An axe's chop: one straight wedge between the gash's ends.
func _wedge(made: ExactWound, src: MeshSlicer.Source, straighten: bool) -> void:
	made.shape = ExactWound.Shape.WEDGE
	if not straighten:
		return
	var from: Vector3 = made.points[0]
	var to: Vector3 = made.points[made.points.size() - 1]
	if from.distance_to(to) < 0.02 or made.points.size() < 3:
		return
	var sizes: ExactWoundClass = ExactCuts.tuning().class_for(ExactCuts.tuning().chop_weapon_ids[0], 0)
	var mid: int = floori(float(made.points.size()) / 2.0)
	var centre: Vector3 = made.points[mid]
	var normal: Vector3 = made.normals[mid]
	# one straight line through its middle, as long as the edge that bit
	var k: float = GoreTuning.current().wound_length
	var half: float = clampf(from.distance_to(to), sizes.length_m.x * k, sizes.length_m.y * k) * 0.5
	var along: Vector3 = (to - from).normalized()
	along = (along - normal * along.dot(normal)).normalized()
	# (a point halfway to each end too: a chord over a curved chest would dip under the skin)
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var near: PackedInt32Array = PackedInt32Array()
	for share: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		points.append(centre if share == 0.0 else _on_skin(src, centre + along * half * share, centre, normal, near))
		normals.append(normal)
	made.points = points
	made.normals = normals
	made.soak_scale = 0.8


## `point` of a wedge's straight line (rest space) brought to the skin along the wedge's `normal` only, so that seen from
## the front the line stays straight. Where there is no skin that way (past the side of a limb) it is drawn in toward `centre`.
func _on_skin(src: MeshSlicer.Source, point: Vector3, centre: Vector3, normal: Vector3, near: PackedInt32Array) -> Vector3:
	# the flesh and cloth round the wedge, listed once
	if near.is_empty():
		var reach: float = point.distance_to(centre) + WEDGE_SKIN_M + WEDGE_EDGE_M
		var looked: PackedInt32Array = PackedInt32Array()
		if src.has_blocks():
			var blocks: MeshSlicer.Blocks = src.blocked()
			for k: int in range(blocks.rest.size()):
				var box: AABB = blocks.rest[k]
				if centre.clamp(box.position, box.end).distance_squared_to(centre) <= reach * reach:
					looked.append_array(blocks.tris[k])
		else:
			looked = PackedInt32Array(range(src.tri_seg.size()))
		for t: int in looked:
			var i0: int = src.indices[t * 3]
			if src.colors[i0].a >= 0.5 and src.tri_cap[t] < 0 and _rest(src, i0).distance_squared_to(centre) <= reach * reach:
				near.append(t)
	var at: Vector3 = point
	for i: int in range(4):
		var a: Vector3 = at + normal * WEDGE_SKIN_M
		var b: Vector3 = at - normal * WEDGE_SKIN_M
		var found: Vector3 = Vector3.INF
		for t: int in near:
			var x: Vector3 = _rest(src, src.indices[t * 3])
			var y: Vector3 = _rest(src, src.indices[t * 3 + 1])
			var z: Vector3 = _rest(src, src.indices[t * 3 + 2])
			if (z - x).cross(y - x).dot(normal) <= 0.0:
				continue
			var hit: Variant = Geometry3D.segment_intersects_triangle(a, b, x, y, z)
			if hit != null:
				var on: Vector3 = hit
				if on.distance_squared_to(at) < found.distance_squared_to(at):
					found = on
		if found != Vector3.INF:
			return found
		at = at.lerp(centre, 0.25)
	return centre


# ------------------------------------------------------------------------------------------------ the club
## The crush's look: how hard, whether the skin splits, and the punctures of the spikes round its middle. True when it
## landed on a spot that was wounded already.
func _crush(made: ExactWound, src: MeshSlicer.Source, posed: PackedVector3Array, to_skel: Transform3D, blow: BladePlane.Blow,
		info: HitInfo, result: HitResult) -> bool:
	var tuning: ExactCuts = ExactCuts.tuning()
	var again: bool = false
	for w: ExactWound in _marks():
		if not w.points.is_empty() and w.points[0].distance_to(made.points[0]) < tuning.crush_again_m:
			again = true
	# by the move, not the damage: the head's multiplier must not make a tap look like a heavy blow
	var force: float = tuning.crush_force.y if info.kind == Enums.MoveKind.HEAVY else tuning.crush_force.x
	if result.killed:
		force = maxf(force, 0.9)
	if again:
		force = minf(force + tuning.crush_again_force, 1.0)
	var segment: int = _spots[0].segment if not _spots.is_empty() else -1
	if result.part == Enums.BodyPart.HEAD:
		segment = DismemberRules.HEAD
	elif segment == DismemberRules.HEAD:
		segment = DismemberRules.TORSO
	var sizes: ExactWoundClass = blow.wound
	made.force = force
	made.mark = force >= tuning.crush_split_force and BONY.has(segment)
	made.depth = lerpf(0.4, 1.0, force)
	made.half_width_m = lerpf(sizes.half_width_m.x, sizes.half_width_m.y, force) * (0.85 if segment == DismemberRules.HEAD else 1.0)
	made.points = PackedVector3Array([made.points[0]])
	made.normals = PackedVector3Array([made.normals[0]])
	last_posed = PackedVector3Array([last_posed[0]])
	if segment == DismemberRules.HEAD:
		ExactSmashLook.place_head(self, made, src, posed, to_skel, blow, result.killed, info.kind == Enums.MoveKind.HEAVY)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(made.points[0])
	var eye: Vector3 = to_skel * blow.eye
	var forward: Vector3 = (last_posed[0] - eye).normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var up: Vector3 = right.cross(forward)
	var want: int = rng.randi_range(tuning.spikes.x, tuning.spikes.y)
	var turn: float = rng.randf() * TAU
	var round_it: PackedInt32Array = _along_ray(src, posed, eye, forward, tuning.spike_spread_m * 2.0 + SPIKE_MARGIN_M)
	for i: int in range(want):
		var angle: float = turn + TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / float(want)
		var out: float = tuning.spike_spread_m * rng.randf_range(0.35, 1.0)
		var at: Vector3 = last_posed[0] + (right * cos(angle) + up * sin(angle)) * out
		var spot: Spot = _meet(src, posed, eye, (at - eye).normalized(), 0.0, round_it) if not round_it.is_empty() else null
		if spot != null and spot.posed.distance_to(last_posed[0]) < tuning.spike_spread_m * 2.0:
			made.points.append(spot.rest)
			made.normals.append(spot.normal)
			last_posed.append(spot.posed)
	return again


## The triangles with a corner within `reach_m` of the line of sight (and the large ones that may cross that band): what
## rays spread a little round that line can meet.
func _along_ray(src: MeshSlicer.Source, posed: PackedVector3Array, from: Vector3, dir: Vector3, reach_m: float) -> PackedInt32Array:
	var far: float = (reach_m + ExactDent.LONGEST_M * 0.5) * (reach_m + ExactDent.LONGEST_M * 0.5)
	var looked: PackedInt32Array = PackedInt32Array()
	if _lazy != null:
		looked = _lazy.along(from, dir, sqrt(far))
	var out: PackedInt32Array = PackedInt32Array()
	for n: int in range(src.tri_seg.size() if _lazy == null else looked.size()):
		var t: int = n if _lazy == null else looked[n]
		for j: int in range(3):
			var to: Vector3 = posed[src.indices[t * 3 + j]] - from
			if to.length_squared() - to.dot(dir) * to.dot(dir) < far:
				out.append(t)
				break
	return out


## The geometry of a club blow: the dent, and a broken limb. None under reduced gore, and none while a slice is on its way.
func _smash(made: ExactWound, info: HitInfo, result: HitResult, segment: int, to_skel: Transform3D) -> void:
	_snap_slicing = _job != null
	var smash: Smash = _plan_smash(MeshSlicer.read(_body.mesh as ArrayMesh), made, info, result, segment, to_skel)
	if smash != null:
		_show_smash(smash)


func _plan_smash(body: MeshSlicer.Source, made: ExactWound, info: HitInfo, result: HitResult, segment: int,
		to_skel: Transform3D) -> Smash:
	if DismemberGuard.reduced_gore or _snap_slicing:
		return null
	var tuning: ExactCuts = ExactCuts.tuning()
	if result.part == Enums.BodyPart.HEAD:
		segment = DismemberRules.HEAD
	elif result.part != Enums.BodyPart.TORSO and not LIMB_SEGMENTS.has(segment):
		segment = DismemberRules.candidates(result.part)[0]
	var head: bool = segment == DismemberRules.HEAD
	var limb: bool = LIMB_SEGMENTS.has(segment)
	var dent: ExactDent.Dent = ExactDent.Dent.new()
	dent.centre = made.points[0]
	dent.out = made.normals[0].normalized()
	dent.radius = tuning.dent_head_radius_m if head else tuning.dent_radius_m
	dent.depth = lerpf(tuning.dent_light_m.x, tuning.dent_light_m.y, made.force * 2.0) if made.force < 0.5 else tuning.dent_heavy_m
	if result.killed and not limb:
		dent.depth = tuning.dent_kill_m
	if limb:
		dent.depth = minf(dent.depth, tuning.dent_limb_max_m)
	ExactSmashLook.dent_skull(made, dent)
	var gore: GoreTuning = GoreTuning.current()
	dent.depth *= gore.dent_depth
	dent.radius *= gore.dent_radius
	var out: Smash = Smash.new()
	out.src = ExactDent.dented(body, dent)
	# (the limb's threshold: the blow that disarms or brings down, or any on a limb past it)
	var gone: int = _cutter.severed_mask if _cutter != null else _snap_gone
	if limb and (result.killed or result.part_disabled or result.wants_sever) and ((gone >> segment) & 1) == 0:
		# (a killing blow's break is one to be seen: the forearm or the shin, clear of mantle and tunic)
		var at_segment: int = tuning.broken_lower(segment) if result.killed else segment
		out.broke = _plan_break(at_segment, made.points[0], to_skel.basis * info.direction, result.killed)
		if out.broke != null:
			out.src = ExactDent.bent(out.src, out.broke.bend)
			if result.killed:           # (after the bend: it splits the coarse mesh round the break)
				out.broke.tear = ExactSmashLook.tear(out.src, out.broke.bend, out.broke.front, out.broke.bone)
	out.map = SegmentMap.of_arrays(out.src.verts, out.src.normals, out.src.uv2, out.src.bones, out.src.weights, _segment_map())
	return out


func _show_smash(smash: Smash) -> void:
	var start: int = Time.get_ticks_usec()
	dents += 1
	if smash.broke != null:
		_add_break(smash.broke)
		wounds.add(smash.broke.tear)          # (null: not torn)
	_wear(smash.src, smash.map)
	record("dent", Time.get_ticks_usec() - start)


## The limb of `segment` breaks at the hit: `src` with its skin bent beyond the break; the joints past it follow.
func _break(src: MeshSlicer.Source, segment: int, hit: Vector3, blow_way: Vector3) -> MeshSlicer.Source:
	var broke: Break = _plan_break(segment, hit, blow_way)
	if broke == null:
		return src
	_add_break(broke)
	return ExactDent.bent(src, broke.bend)


func _plan_break(segment: int, hit: Vector3, blow_way: Vector3, kills: bool = false) -> Break:
	var from_bone: String = BONE_OF[segment][0]
	var to_bone: String = BONE_OF[segment][1]
	var bone: int = _bone_id(from_bone)
	var child: int = _bone_id(to_bone)
	if bone < 0 or child < 0 or _broken_already(segment):
		return null
	var tuning: ExactCuts = ExactCuts.tuning()
	var map: SegmentMap = _segment_map()
	var bend: ExactDent.Bend = ExactDent.Bend.new()
	var bind: int = -1
	var child_bind: int = -1
	for i: int in range(map.bind_names.size()):
		var at: int = _bone_id(map.bind_names[i])
		if at == bone:
			bind = i
		if at == child:
			child_bind = i
		var up: int = at
		while up >= 0 and up != bone and up != child:
			up = _parent_of(up)
		if up == bone:
			bend.binds.append(i)
	if bind < 0 or child_bind < 0:
		return null
	var from: Vector3 = map.bind_pose(bind).affine_inverse().origin
	var to: Vector3 = map.bind_pose(child_bind).affine_inverse().origin
	bend.along = (to - from).normalized()
	var t: float = clampf((hit - from).dot(bend.along) / from.distance_to(to), tuning.broken_along.x, tuning.broken_along.y)
	if kills:
		t = tuning.broken_kill_along
	bend.point = from.lerp(to, t)
	var pose: Basis = (_bone_pose(bone).basis * map.bind_pose(bind).basis).orthonormalized()
	# chosen as the limb hangs now (the arms of the rest pose stick out sideways): mostly sideways and outward, where it
	# shows as wrong from in front, and some the way of the blow
	var break_at: Vector3 = _bone_pose(bone) * (map.bind_pose(bind) * bend.point)
	var outward: float = signf(_bone_pose(bone).origin.x)
	var way: Vector3 = Vector3(outward if outward != 0.0 else signf(break_at.x), 0.0, 0.0) + blow_way.normalized() * 0.45
	var axis: Vector3 = pose.inverse() * (pose * bend.along).cross(way)
	if axis.length() < 0.2:
		axis = bend.along.cross(Vector3.BACK)
	var turns: Vector2 = tuning.broken_kill_deg if kills else tuning.broken_deg
	var angle: float = deg_to_rad(lerpf(turns.x, turns.y, fposmod(float(hash(bend.point)) * 0.001, 1.0)))
	bend.turn = Basis(axis.normalized(), angle)
	var out: Break = Break.new()
	out.segment = segment
	out.bone = bone
	out.child = child
	var own: Basis = map.bind_pose(bind).basis.orthonormalized()
	out.point = map.bind_pose(bind) * bend.point
	out.turn = own * bend.turn * own.inverse()
	out.angle_deg = rad_to_deg(angle)
	out.bend = bend
	# (the side of the limb turned to the eyes, in rest space: the skeleton faces the player as he strikes)
	out.front = pose.inverse() * -blow_way
	return out


## The joints past a break follow it, from now on; a body already falling is told.
func _add_break(broke: Break) -> void:
	var held: Dictionary = _actor.get_meta(BROKEN_META, {})
	var limb: ExactBrokenLimb = ExactBrokenLimb.new()
	limb.name = "ExactBrokenLimb%d" % broke.segment
	limb.bone = broke.bone
	limb.child = broke.child
	limb.point = broke.point
	limb.turn = broke.turn
	limb.set_meta(&"angle_deg", broke.angle_deg)
	_skeleton.add_child(limb)
	broken.append(limb)
	held[broke.segment] = limb
	_actor.set_meta(BROKEN_META, held)
	var foe: CombatActor = _actor as CombatActor
	if foe != null and foe.ragdoll != null:
		foe.ragdoll.add_break(limb)


## Puts the mesh of `src` on the body, with the materials it wears.
func _wear(src: MeshSlicer.Source, map: SegmentMap = null) -> void:
	var skin_material: Material = wounds.material()
	var cut_material: Material = skin_material
	if _body.mesh.get_surface_count() > 1:
		cut_material = _body.get_active_material(1)
	src.follow(MeshSlicer.read(_body.mesh as ArrayMesh))     # (a break's bent copy: a dent's was done on the worker)
	var mesh: ArrayMesh = ExactDent.mesh_of(src, skin_material, cut_material)
	var overridden: bool = _body.material_override != null
	_body.mesh = mesh
	if overridden:
		_body.material_override = skin_material
	for s: int in range(mesh.get_surface_count()):
		_body.set_surface_override_material(s, skin_material if s == 0 else cut_material)
	var was_cut: bool = _cutter.mesh_cut
	var old: SegmentMap = _cutter.segment_map()
	var own: SegmentMap = map if map != null else SegmentMap.of_arrays(src.verts, src.normals, src.uv2, src.bones, src.weights, old)
	own.indices = src.indices
	_cutter.rebind_cut(own)
	_cutter.mesh_cut = was_cut


func _main_bone(src: MeshSlicer.Source, vertex: int) -> int:
	var top: int = 0
	for j: int in range(1, src.stride):
		if src.weights[vertex * src.stride + j] > src.weights[vertex * src.stride + top]:
			top = j
	return _bone_id(_segment_map().bind_names[src.bones[vertex * src.stride + top]])


# ------------------------------------------------------------------------------------------------ under gear
## `made` without what gear (pauldron, shield) hides of it. A gash that shows anywhere stays whole. Punctures that show stay
## where they are and the hidden ones are left out. A wound wholly under gear moves, at most gear_move_max_m, to skin or
## cloth in the clear; null when there is none. A shot's wound stays where the shot sticks: hidden, it is not made.
func _uncovered(made: ExactWound, src: MeshSlicer.Source, posed: PackedVector3Array, line: Plane, struck: Array[int], segment: int,
		to_skel: Transform3D, blow: BladePlane.Blow, info: HitInfo, result: HitResult) -> ExactWound:
	if src.gear().is_empty():
		return made
	var tuning: ExactCuts = ExactCuts.tuning()
	var mid: Vector3 = last_posed[floori(float(last_posed.size()) / 2.0)]
	# a shot is looked at from where it came
	var eye: Vector3 = mid - (to_skel.basis * blow.along).normalized() * RAY_BACK_M if blow.ray else to_skel * blow.eye
	var spread: float = 0.0
	for p: Vector3 in last_posed:
		spread = maxf(spread, p.distance_to(mid))
	var groups: Groups = Groups.new()
	var gear: PackedVector3Array = _near(src, posed, src.gear(), mid, spread + tuning.gear_cover_m, groups)
	if blow.ray:
		return _bare_of_shot(made, gear, eye, groups)
	var axes: Array[PackedVector3Array] = []
	for s: int in struck:
		var bone: PackedVector3Array = _bone_line(s)
		if not bone.is_empty():
			axes.append(bone)
	if made.kind == ExactWound.Kind.GASH:
		if not _covered(gear, last_posed, axes, eye, groups):
			return made
	else:
		var seen: PackedInt32Array = PackedInt32Array()
		for i: int in range(last_posed.size()):
			if not _covered(gear, PackedVector3Array([last_posed[i]]), axes, eye, groups):
				seen.append(i)
		if not seen.is_empty():
			return _only(made, seen)
	under_gear += 1
	var spot: Spot = _clear_spot(src, posed, struck, axes, mid, eye)
	if spot == null:
		return null
	if made.kind == ExactWound.Kind.GASH:
		# the one full gash: round the chosen place, on the flesh near the blow
		made = _gash(src, posed, Plane(line.normal, spot.posed), struck, spot.posed, segment, to_skel, blow, info, result, mid,
				tuning.gear_move_max_m * 0.85 + tuning.gear_sight_m)
		if made == null:
			return null
		groups = Groups.new()
		gear = _near(src, posed, src.gear(), spot.posed, GASH_REACH_M + tuning.gear_cover_m, groups)
		if _covered(gear, last_posed, axes, eye, groups):
			return null
	else:
		made.points = PackedVector3Array([spot.rest])
		made.normals = PackedVector3Array([spot.normal])
		made.bone = _main_bone(src, spot.vertex)
		last_posed = PackedVector3Array([spot.posed])
	moved_m = last_posed[floori(float(last_posed.size()) / 2.0)].distance_to(mid)
	return made if moved_m <= tuning.gear_move_max_m else null


## `made` with only the punctures `keep`.
func _only(made: ExactWound, keep: PackedInt32Array) -> ExactWound:
	if keep.size() == last_posed.size():
		return made
	var points: PackedVector3Array = PackedVector3Array()
	var normals: PackedVector3Array = PackedVector3Array()
	var at: PackedVector3Array = PackedVector3Array()
	for i: int in keep:
		points.append(made.points[i])
		normals.append(made.normals[i])
		at.append(last_posed[i])
	made.points = points
	made.normals = normals
	last_posed = at
	return made


## A shot's wound stays where the shot sticks: a puncture with gear close in front of it (toward where the shot came from, as
## far as a shot reaches through gear) is left out, and with none left there is no wound.
func _bare_of_shot(made: ExactWound, gear: PackedVector3Array, eye: Vector3, groups: Groups = null) -> ExactWound:
	var reach: float = ExactCuts.tuning().gear_reach_m
	var seen: PackedInt32Array = PackedInt32Array()
	for i: int in range(last_posed.size()):
		var toward: Vector3 = (eye - last_posed[i]).normalized()
		if not _crosses(gear, last_posed[i] + toward * 0.002, last_posed[i] + toward * reach, groups):
			seen.append(i)
	if seen.is_empty():
		under_gear += 1
		return null
	return _only(made, seen)


## The boxes round every COVER_GROUP triangles of a list of corners, so that a ray is tried only against what it can meet.
class Groups extends RefCounted:
	var boxes: Array[AABB] = []
	var _count: int = 0
	var _lo: Vector3 = Vector3.ZERO
	var _hi: Vector3 = Vector3.ZERO

	func add(a: Vector3, b: Vector3, c: Vector3) -> void:
		var lo: Vector3 = a.min(b).min(c)
		var hi: Vector3 = a.max(b).max(c)
		if _count % COVER_GROUP == 0:
			_lo = lo
			_hi = hi
			boxes.append(AABB())
		else:
			_lo = _lo.min(lo)
			_hi = _hi.max(hi)
		_count += 1
		# (a little wider: a flat group has no depth)
		boxes[boxes.size() - 1] = AABB(_lo, _hi - _lo).grow(0.001)


## The corners (posed, three per triangle) of those of `tris` that come within `reach_m` of `centre`, and their `groups`.
## (`tris` is the gear of `src`: a lazy pose looks it up block by block.)
func _near(src: MeshSlicer.Source, posed: PackedVector3Array, tris: PackedInt32Array, centre: Vector3, reach_m: float,
		groups: Groups = null) -> PackedVector3Array:
	var looked: PackedInt32Array = tris
	if _lazy != null:
		looked = PackedInt32Array()
		for k: int in range(_lazy.boxes.size()):
			if not _lazy.blocks.gear[k].is_empty() and _lazy.near(k, centre, reach_m):
				_lazy.need(k)
				looked.append_array(_lazy.blocks.gear[k])
	var out: PackedVector3Array = PackedVector3Array()
	var limit: float = reach_m * reach_m
	for t: int in looked:
		var a: Vector3 = posed[src.indices[t * 3]]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		if centre.clamp(a.min(b).min(c), a.max(b).max(c)).distance_squared_to(centre) <= limit:
			out.append(a)
			out.append(b)
			out.append(c)
			if groups != null:
				groups.add(a, b, c)
	return out


## The place on the struck part's skin or cloth nearest `mid`, facing the eye, with neither gear nor flesh over it.
func _clear_spot(src: MeshSlicer.Source, posed: PackedVector3Array, struck: Array[int], axes: Array[PackedVector3Array], mid: Vector3,
		eye: Vector3) -> Spot:
	var tuning: ExactCuts = ExactCuts.tuning()
	var hidden: int = _hidden()
	# a place may be this far off: a little short of the most, as the gash round it need not be centred on it
	var reach: float = tuning.gear_move_max_m * 0.85
	var sight: float = tuning.gear_sight_m
	var found: Array[Vector2] = []                        # (distance squared to mid, triangle)
	var looked: PackedInt32Array = PackedInt32Array()
	if _lazy != null:
		for k: int in range(_lazy.boxes.size()):
			if _lazy.near(k, mid, reach):
				_lazy.take(k, looked)
	for n: int in range(src.tri_seg.size() if _lazy == null else looked.size()):
		var t: int = n if _lazy == null else looked[n]
		if not struck.has(src.tri_seg[t]) or not _flesh_at(src, posed, t, hidden, mid, reach + sight) or _off_target(src, posed, t):
			continue
		var a: Vector3 = posed[src.indices[t * 3]]
		var b: Vector3 = posed[src.indices[t * 3 + 1]]
		var c: Vector3 = posed[src.indices[t * 3 + 2]]
		var centre: Vector3 = (a + b + c) / 3.0
		var far: float = centre.distance_squared_to(mid)
		if far <= reach * reach and (c - a).cross(b - a).dot(eye - centre) > 0.0:
			found.append(Vector2(far, t))
	found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	var groups: Groups = Groups.new()
	var gear: PackedVector3Array = _near(src, posed, src.gear(), mid, reach + tuning.gear_cover_m, groups)
	var tried: PackedVector3Array = PackedVector3Array()
	var apart: float = tuning.gear_move_apart_m * tuning.gear_move_apart_m
	for f: Vector2 in found:
		if tried.size() >= tuning.gear_move_tries:
			break
		var t: int = int(f.y)
		var centre: Vector3 = (posed[src.indices[t * 3]] + posed[src.indices[t * 3 + 1]] + posed[src.indices[t * 3 + 2]]) / 3.0
		var close: bool = false
		for other: Vector3 in tried:
			close = close or other.distance_squared_to(centre) < apart
		if close:
			continue
		tried.append(centre)
		var toward: Vector3 = (eye - centre).normalized()
		if not _covered(gear, PackedVector3Array([centre]), axes, eye, groups) \
				and not _behind_flesh(src, posed, centre + toward * 0.01, centre + toward * sight, hidden, mid, reach + sight):
			return _spot(src, posed, t, centre)
	return null


## Triangle `t` is skin or cloth still on the body, its first corner within `reach_m` of `mid`.
func _flesh_at(src: MeshSlicer.Source, posed: PackedVector3Array, t: int, hidden: int, mid: Vector3, reach_m: float) -> bool:
	var i0: int = src.indices[t * 3]
	return posed[i0].distance_squared_to(mid) <= reach_m * reach_m and src.tri_cap[t] < 0 and src.colors[i0].a >= 0.5 \
			and ((hidden >> src.tri_seg[t]) & 1) == 0


## Whether the segment a..b meets skin or cloth (as `_flesh_at` has it).
func _behind_flesh(src: MeshSlicer.Source, posed: PackedVector3Array, a: Vector3, b: Vector3, hidden: int, mid: Vector3,
		reach_m: float) -> bool:
	var looked: PackedInt32Array = PackedInt32Array() if _lazy == null else _lazy.across(a, b)
	for n: int in range(src.tri_seg.size() if _lazy == null else looked.size()):
		var t: int = n if _lazy == null else looked[n]
		# (the bounds first: far cheaper than the ray, and they leave few to try)
		var x: Vector3 = posed[src.indices[t * 3]]
		var y: Vector3 = posed[src.indices[t * 3 + 1]]
		var z: Vector3 = posed[src.indices[t * 3 + 2]]
		var lo: Vector3 = x.min(y).min(z)
		var hi: Vector3 = x.max(y).max(z)
		if AABB(lo, hi - lo).grow(0.001).intersects_segment(a, b) == null or not _flesh_at(src, posed, t, hidden, mid, reach_m):
			continue
		cover_tests += 1
		if Geometry3D.segment_intersects_triangle(a, b, x, y, z) != null:
			return true
	return false


## Every one of `points` (skeleton space) has gear close over it: straight out from its bone, or toward the eye.
func _covered(gear: PackedVector3Array, points: PackedVector3Array, axes: Array[PackedVector3Array], eye: Vector3,
		groups: Groups = null) -> bool:
	var cover: float = ExactCuts.tuning().gear_cover_m
	for p: Vector3 in points:
		var axis: Vector3 = p
		var near: float = INF
		for bone: PackedVector3Array in axes:
			var q: Vector3 = Geometry3D.get_closest_point_to_segment(p, bone[0], bone[1])
			if p.distance_squared_to(q) < near:
				near = p.distance_squared_to(q)
				axis = q
		var out: Vector3 = (p - axis).normalized()
		var toward: Vector3 = (eye - p).normalized()
		if not (_crosses(gear, p + out * 0.002, p + out * cover, groups) or _crosses(gear, p + toward * 0.002, p + toward * cover, groups)):
			return false
	return not points.is_empty()


## Whether the segment a..b meets one of the triangles (three corners each). `groups`: those of the same corners.
func _crosses(corners: PackedVector3Array, a: Vector3, b: Vector3, groups: Groups = null) -> bool:
	var size: int = corners.size() if groups == null else COVER_GROUP * 3
	for g: int in range(1 if groups == null else groups.boxes.size()):
		if groups != null and groups.boxes[g].intersects_segment(a, b) == null:
			continue
		for k: int in range(g * size, mini((g + 1) * size, corners.size()), 3):
			cover_tests += 1
			if Geometry3D.segment_intersects_triangle(a, b, corners[k], corners[k + 1], corners[k + 2]) != null:
				return true
	return false


## Whether all of `wound` lies under gear as the body stands now.
func is_covered(wound: ExactWound, segments: Array[int], eye: Vector3) -> bool:
	var src: MeshSlicer.Source = MeshSlicer.read(_body.mesh as ArrayMesh)
	# only what is looked at is skinned: a detailed body has too many triangles to go through them all at a blow
	var held: MeshSlicer.Posed = _lazy
	var pose: Array[Transform3D] = _pose()
	var posed: PackedVector3Array = _skinned(src, pose)
	var lazy: MeshSlicer.Posed = _lazy
	_lazy = held
	var rest_boxes: Array[AABB] = []
	var lots: Array[PackedInt32Array] = []                   # the triangles in each of those boxes
	if lazy != null:
		rest_boxes = lazy.blocks.rest
		lots = lazy.blocks.tris
	else:
		rest_boxes = [AABB(Vector3.ONE * -100.0, Vector3.ONE * 200.0)]
		lots = [PackedInt32Array(range(src.tri_seg.size()))]
	var at: PackedVector3Array = PackedVector3Array()
	var off: PackedFloat32Array = PackedFloat32Array()       # per block: how far (squared) its box at rest is from the point
	off.resize(rest_boxes.size())
	for rest: Vector3 in wound.points:
		# the point of the rest mesh's skin and cloth nearest it, and the same place in the pose
		var best: float = INF
		var nearest: int = -1
		var shares: Vector3 = Vector3.ZERO
		for k: int in range(off.size()):
			var box: AABB = rest_boxes[k].grow(RUN_SLACK_M * 2.0)
			off[k] = rest.clamp(box.position, box.end).distance_squared_to(rest)
		# the blocks round the point first: what is found in them rules out nearly all the others
		for pass_: int in range(2):
			for k: int in range(off.size()):
				if (off[k] > 0.0) != (pass_ == 1) or off[k] > best:
					continue
				for t: int in lots[k]:
					var i0: int = src.indices[t * 3]
					var a: Vector3 = _rest(src, i0)
					if src.colors[i0].a < 0.5 or a.distance_squared_to(rest) > 0.25:
						continue
					var b: Vector3 = _rest(src, src.indices[t * 3 + 1])
					var c: Vector3 = _rest(src, src.indices[t * 3 + 2])
					var normal: Vector3 = (c - a).cross(b - a)
					if normal.length_squared() < 1e-14:
						continue
					var on: Vector3 = Plane(normal.normalized(), a).project(rest)
					var share: Vector3 = Geometry3D.get_triangle_barycentric_coords(on, a, b, c)
					var d: float = rest.distance_squared_to(on)
					# (of triangles equally near, the first of the mesh)
					if minf(share.x, minf(share.y, share.z)) >= -0.001 and (d < best or (d == best and t < nearest)):
						best = d
						nearest = t
						shares = share
		var place: Vector3 = Vector3.ZERO
		if nearest >= 0:
			var corners: PackedInt32Array = src.indices.slice(nearest * 3, nearest * 3 + 3)
			if lazy != null:
				MeshSlicer.skin_some(src, pose, corners, posed)
			place = posed[corners[0]] * shares.x + posed[corners[1]] * shares.y + posed[corners[2]] * shares.z
		at.append(place)
	# only gear within the cover's reach of the points can hide them
	var middle: Vector3 = Vector3.ZERO
	for p: Vector3 in at:
		middle += p / float(at.size())
	var spread: float = 0.0
	for p: Vector3 in at:
		spread = maxf(spread, p.distance_to(middle))
	var groups: Groups = Groups.new()
	_lazy = lazy
	var gear: PackedVector3Array = _near(src, posed, src.gear(), middle, spread + ExactCuts.tuning().gear_cover_m, groups)
	_lazy = held
	var axes: Array[PackedVector3Array] = []
	for s: int in segments:
		var bone: PackedVector3Array = _bone_line(s)
		if not bone.is_empty():
			axes.append(bone)
	var spent: int = cover_tests
	var out: bool = _covered(gear, at, axes, _skeleton.global_transform.affine_inverse() * eye, groups)
	cover_tests = spent
	return out


# ------------------------------------------------------------------------------------------------ the gash
## The line where the plane meets the struck part's skin facing the eye, round the blow: 2..8 points, with their rest
## positions. Skin means body and cloth: gear (rigid: hat, shield, pauldron) takes no flesh wound.
func _gash(src: MeshSlicer.Source, posed: PackedVector3Array, plane: Plane, struck: Array[int], centre: Vector3,
		segment: int, to_skel: Transform3D, blow: BladePlane.Blow, info: HitInfo, result: HitResult,
		from: Vector3 = Vector3.ZERO, within_m: float = INF, lowered: int = 0) -> ExactWound:
	var tuning: ExactCuts = ExactCuts.tuning()
	var eye: Vector3 = to_skel * blow.eye
	var along: Vector3 = to_skel.basis * (blow.sweep if blow.sweep != Vector3.ZERO and not blow.stab else blow.along)
	along = (along - plane.normal * along.dot(plane.normal)).normalized()
	var weight: float = clampf(info.damage / tuning.gash_damage_full, 0.0, 1.0)
	var sizes: ExactWoundClass = blow.wound
	var head: bool = segment == DismemberRules.HEAD and result.part == Enums.BodyPart.HEAD
	var length: float = sizes.length_m.y if result.killed else lerpf(sizes.length_m.x, sizes.length_m.y, weight)
	if head:
		length *= tuning.head_length
	length *= GoreTuning.current().wound_length
	var allowed: int = 0
	for s: int in struck:
		allowed |= 1 << s
	# a torso blow stays below the neck
	var trunk: PackedVector3Array = _trunk()
	var hips: Vector3 = Vector3.ZERO
	var upward: Vector3 = Vector3.ZERO
	if (allowed & (1 << DismemberRules.TORSO)) != 0 and not trunk.is_empty():
		hips = trunk[0]
		upward = (trunk[1] - trunk[0]) / (trunk[1] - trunk[0]).length_squared()
	var hidden: int = _hidden()
	# cut lines of the triangles facing the eye: (s0, depth0, s1, depth1) and their end points
	var marks: Array[Vector4] = []
	var ids: PackedInt32Array = PackedInt32Array()       # per mark: a, b (end 0), c, d (end 1)
	var blend: PackedFloat32Array = PackedFloat32Array()   # per mark: the share along each of those edges
	var heights: PackedVector2Array = PackedVector2Array()  # per mark: its ends' share of hips to neck
	var half: float = length * 0.5
	# the whole mesh: only the runs of the struck parts (and the head, for what drapes from it) need looking at
	var looked: PackedInt32Array = PackedInt32Array()
	var whole: bool = _lazy == null
	if _lazy != null:
		var wanted: int = allowed | ((1 << DismemberRules.HEAD) if upward != Vector3.ZERO else 0)
		for k: int in range(_lazy.boxes.size()):
			if (_lazy.blocks.segments[k] & wanted & ~hidden) != 0 and _box_meets(_lazy.boxes[k], plane, along, centre, half):
				_lazy.take(k, looked)
		looked.sort()
	var tris: int = src.tri_seg.size() if whole else looked.size()
	for n: int in range(tris):
		var t: int = n if whole else looked[n]
		var seg: int = src.tri_seg[t]
		# (a robe or veil hung from the head lies over the chest: below the neck it takes the chest's wound)
		var drape: bool = seg == DismemberRules.HEAD and upward != Vector3.ZERO
		if (((allowed >> seg) & 1) == 0 and not drape) or ((hidden >> seg) & 1) == 1 or src.tri_cap[t] >= 0 \
				or src.colors[src.indices[t * 3]].a < 0.5 or posed[src.indices[t * 3]].distance_squared_to(from) > within_m * within_m \
				or _off_target(src, posed, t):
			continue
		var i0: int = src.indices[t * 3]
		var i1: int = src.indices[t * 3 + 1]
		var i2: int = src.indices[t * 3 + 2]
		var d0: float = plane.distance_to(posed[i0])
		var d1: float = plane.distance_to(posed[i1])
		var d2: float = plane.distance_to(posed[i2])
		if (d0 > 0.0) == (d1 > 0.0) and (d1 > 0.0) == (d2 > 0.0):
			continue
		# front faces are clockwise: (c - a) x (b - a) points out of the body
		if (posed[i2] - posed[i0]).cross(posed[i1] - posed[i0]).dot(eye - posed[i0]) <= 0.0:
			continue
		var edges: PackedInt32Array = PackedInt32Array()
		var shares: PackedFloat32Array = PackedFloat32Array()
		var points: PackedVector3Array = PackedVector3Array()
		for pair: Vector2i in [Vector2i(i0, i1), Vector2i(i1, i2), Vector2i(i2, i0)]:
			var da: float = plane.distance_to(posed[pair.x])
			var db: float = plane.distance_to(posed[pair.y])
			if (da > 0.0) == (db > 0.0) or points.size() >= 2:
				continue
			var k: float = da / (da - db)
			edges.append_array([pair.x, pair.y])
			shares.append(k)
			points.append(posed[pair.x].lerp(posed[pair.y], k))
		# judged on the cut line itself: a cloth panel's triangles are large, their corners far from the blow
		if points.size() < 2 or Geometry3D.get_closest_point_to_segment(centre, points[0], points[1]).distance_squared_to(centre) \
				> GASH_REACH_M * GASH_REACH_M:
			continue
		var s0: float = (points[0] - centre).dot(along)
		var s1: float = (points[1] - centre).dot(along)
		if maxf(s0, s1) < -half or minf(s0, s1) > half:
			continue
		marks.append(Vector4(s0, points[0].distance_to(eye), s1, points[1].distance_to(eye)))
		heights.append(Vector2((points[0] - hips).dot(upward), (points[1] - hips).dot(upward)))
		ids.append_array(edges)
		blend.append_array(shares)
	if marks.is_empty():
		return null
	# sample along the line, the nearest skin at each place
	var lo: float = INF
	var hi: float = -INF
	for m: Vector4 in marks:
		lo = minf(lo, minf(m.x, m.z))
		hi = maxf(hi, maxf(m.x, m.z))
	lo = maxf(lo + 0.002, -half)
	hi = minf(hi - 0.002, half)
	if hi <= lo:
		return null
	var count: int = clampi(ceili((hi - lo) / GASH_STEP_M) + 1, 2, 8)
	var picks: PackedVector3Array = PackedVector3Array()    # (mark, share along it, depth)
	var too_high: bool = false                             # skin was passed over for lying above the chest's top
	for i: int in range(count):
		var s: float = lerpf(lo, hi, float(i) / float(count - 1))
		var found: Vector3 = Vector3(-1.0, 0.0, INF)
		for m: int in range(marks.size()):
			var span: Vector4 = marks[m]
			if s < minf(span.x, span.z) or s > maxf(span.x, span.z) or absf(span.z - span.x) < 0.000001:
				continue
			var k: float = (s - span.x) / (span.z - span.x)
			var depth: float = lerpf(span.y, span.w, k)
			if depth >= found.z:
				continue
			if lerpf(heights[m].x, heights[m].y, k) <= tuning.gash_torso_top:
				found = Vector3(m, k, depth)
			else:
				too_high = true
		if found.x >= 0.0:
			picks.append(found)
	# the longest run without a jump in depth, nearest the blow
	var run_from: int = 0
	var best_from: int = 0
	var best_count: int = 0
	for i: int in range(picks.size() + 1):
		if i == picks.size() or (i > run_from and absf(picks[i].z - picks[i - 1].z) > GASH_JUMP_M):
			if i - run_from > best_count:
				best_from = run_from
				best_count = i - run_from
			run_from = i
	if best_count < 2:
		# a blow high on the chest still marks it: the same line, a little lower down the trunk
		if not too_high or upward == Vector3.ZERO or lowered >= GASH_LOWER_TRIES:
			return null
		var down: Vector3 = (trunk[0] - trunk[1]).normalized() * GASH_LOWER_M
		return _gash(src, posed, Plane(plane.normal, plane.project(centre) + down), struck, centre + down, segment, to_skel, blow,
				info, result, from, within_m, lowered + 1)
	var wound: ExactWound = ExactWound.new()
	last_posed = PackedVector3Array()
	last_plane = plane
	for i: int in range(best_from, best_from + best_count):
		var m: int = int(picks[i].x)
		var k: float = picks[i].y
		var rest: Array[Vector3] = []
		var normals: Array[Vector3] = []
		var at: Array[Vector3] = []
		for e: int in range(2):
			var a: int = ids[m * 4 + e * 2]
			var b: int = ids[m * 4 + e * 2 + 1]
			var share: float = blend[m * 2 + e]
			rest.append(_rest(src, a).lerp(_rest(src, b), share))
			normals.append(src.normals[a].lerp(src.normals[b], share))
			at.append(posed[a].lerp(posed[b], share))
		wound.points.append(rest[0].lerp(rest[1], k))
		wound.normals.append(normals[0].lerp(normals[1], k).normalized())
		last_posed.append(at[0].lerp(at[1], k))
	wound.bone = _main_bone(src, ids[int(picks[best_from + floori(best_count / 2.0)].x) * 4])
	wound.half_width_m = lerpf(sizes.half_width_m.x, sizes.half_width_m.y, weight)
	wound.depth = sizes.depth.y if result.killed else clampf(weight, sizes.depth.x, sizes.depth.y)
	if head:
		wound.half_width_m *= tuning.head_width
		wound.depth = minf(wound.depth, tuning.head_depth)
		wound.soak_scale = tuning.head_soak
	return wound


## Whether the triangles in `box` (posed) can hold a piece of the gash: it meets the plane, the stretch of the gash's
## length and the reach round the blow. Only saves time on a detailed body: no triangle outside can leave a mark.
static func _box_meets(box: AABB, plane: Plane, along: Vector3, centre: Vector3, half: float) -> bool:
	var middle: Vector3 = box.get_center()
	var extent: Vector3 = box.size * 0.5
	return absf(plane.distance_to(middle)) <= plane.normal.abs().dot(extent) \
			and absf((middle - centre).dot(along)) <= half + along.abs().dot(extent) \
			and centre.clamp(box.position, box.end).distance_squared_to(centre) <= GASH_REACH_M * GASH_REACH_M


static func _rest(src: MeshSlicer.Source, v: int) -> Vector3:
	return Vector3(src.rest[v * 3], src.rest[v * 3 + 1], src.rest[v * 3 + 2])


# ------------------------------------------------------------------------------------------------ the cut
func _pose() -> Array[Transform3D]:
	return pose_of(_skeleton, _cutter.segment_map())


## The pose the blow is seen to meet: the clip's, with the arms that the torch and weapon grips move (their change is gone
## from the bones outside the skeleton's update).
func _seen_pose() -> Array[Transform3D]:
	var out: Array[Transform3D] = _pose()
	var foe: CombatActor = _actor as CombatActor
	if foe == null:
		return out
	var names: PackedStringArray = _cutter.segment_map().bind_names
	for limb: ExactBrokenLimb in broken:
		var turned: Transform3D = limb.moved(_skeleton.get_bone_global_pose(limb.bone))
		for i: int in range(out.size()):
			if limb.turns(_skeleton.find_bone(names[i])):
				out[i] = turned * out[i]
	for grip: ActorGrip in [foe.torch_grip, foe.weapon_grip]:
		if grip == null or not is_instance_valid(grip):
			continue
		for i: int in range(out.size()):
			if grip.moves(_skeleton.find_bone(names[i])):
				out[i] = grip.moved * out[i]
	return out


static func pose_of(skeleton: Skeleton3D, map: SegmentMap) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i: int in range(map.bind_names.size()):
		var bone: int = skeleton.find_bone(map.bind_names[i])
		out.append(skeleton.get_bone_global_pose(bone) * map.bind_pose(i) if bone >= 0 else Transform3D.IDENTITY)
	return out


## `src` posed for a blow: block by block where the mesh has its blocks (`_lazy` then skins what is looked at), else whole.
func _skinned(src: MeshSlicer.Source, pose: Array[Transform3D]) -> PackedVector3Array:
	if not src.has_blocks():
		_lazy = null
		return MeshSlicer.skin(src, pose)
	_lazy = MeshSlicer.Posed.of(src, pose)
	return _lazy.verts


## The whole of a lazy pose, for what looks all over the body.
func _all_posed() -> void:
	if _lazy != null:
		_lazy.all()


func _bone_line(segment: int) -> PackedVector3Array:
	var from_bone: String = BONE_OF[segment][0]
	var to_bone: String = BONE_OF[segment][1]
	var a: int = _bone_id(from_bone)
	var b: int = _bone_id(to_bone)
	if a < 0 or b < 0:
		return PackedVector3Array()
	return _line(segment, _bone_pose(a).origin, _bone_pose(b).origin)


static func _line(segment: int, from: Vector3, to: Vector3) -> PackedVector3Array:
	if segment == DismemberRules.HEAD:
		to += (to - from).normalized() * SKULL_M
	return PackedVector3Array([from, to])


## The joint a segment hangs from and where it ends, in the skeleton's space (empty when the rig lacks it).
static func bone_line(skeleton: Skeleton3D, segment: int) -> PackedVector3Array:
	var from_bone: String = BONE_OF[segment][0]
	var to_bone: String = BONE_OF[segment][1]
	var a: int = skeleton.find_bone(from_bone)
	var b: int = skeleton.find_bone(to_bone)
	if a < 0 or b < 0:
		return PackedVector3Array()
	return _line(segment, skeleton.get_bone_global_pose(a).origin, skeleton.get_bone_global_pose(b).origin)


## How far the plane passes from a bone (0 when it crosses it).
static func _miss(plane: Plane, ends: PackedVector3Array) -> float:
	var a: float = plane.distance_to(ends[0])
	var b: float = plane.distance_to(ends[1])
	return 0.0 if a * b <= 0.0 else minf(absf(a), absf(b))


## The MeshSlicer.Cut for severing at `segment` (0 or 2: the torso) along `plane` (skeleton space), near `contact`: the
## plane is moved to cross the bone clear of its joints, turned toward square across it if it runs nearly along it, and
## faces the part that comes off.
static func plan_cut(skeleton: Skeleton3D, pose: Array[Transform3D], plane: Plane, segment: int, contact: Vector3,
		hidden_mask: int) -> MeshSlicer.Cut:
	var tuning: ExactCuts = ExactCuts.tuning()
	var cut: MeshSlicer.Cut = MeshSlicer.Cut.new()
	cut.pose = pose
	cut.hidden_mask = hidden_mask
	cut.region.fill(1)
	var torso: bool = segment == DismemberRules.TORSO or segment == DismemberRules.PELVIS
	var normal: Vector3 = plane.normal
	var centre: Vector3
	if torso:
		var spine: PackedVector3Array = bone_line(skeleton, DismemberRules.TORSO)
		var pelvis: Vector3 = bone_line(skeleton, DismemberRules.PELVIS)[0]
		var up: Vector3 = (spine[1] - pelvis).normalized()
		if normal.dot(up) < 0.0:
			normal = -normal
		var tilt: float = rad_to_deg(up.angle_to(normal))
		var want: float = clampf(tilt, tuning.torso_tilt_min_deg, tuning.torso_tilt_max_deg)
		var axis: Vector3 = up.cross(normal)
		if axis.length() < 0.01:
			axis = up.cross(Vector3.RIGHT)
		normal = up.rotated(axis.normalized(), deg_to_rad(want))
		var t: float = clampf((contact - pelvis).dot(spine[1] - pelvis) / (spine[1] - pelvis).length_squared(), 0.25, 0.65)
		centre = pelvis.lerp(spine[1], t)
		cut.split[DismemberRules.TORSO] = 1
		cut.split[DismemberRules.PELVIS] = 1
		cut.reach_m = 0.35
		for root: int in [DismemberRules.HEAD, DismemberRules.ARM_UP_L, DismemberRules.ARM_UP_R, DismemberRules.LEG_UP_L,
				DismemberRules.LEG_UP_R]:
			var joint: Vector3 = bone_line(skeleton, root)[0]
			var off: int = 1 if Plane(normal, centre).distance_to(joint) > 0.0 else 0
			var chain: int = DismemberRules.chain_mask(root)
			for s: int in range(DismemberRules.SEGMENTS):
				if (chain >> s) & 1 == 1:
					cut.side[s] = off
			cut.near[root] = joint
			cut.near_m[root] = tuning.joint_radius_m
	else:
		var ends: PackedVector3Array = bone_line(skeleton, segment)
		var bone: Vector3 = ends[1] - ends[0]
		var axis: Vector3 = bone.normalized()
		if normal.dot(axis) < 0.0:
			normal = -normal
		var tilt: float = axis.angle_to(normal)
		if tilt > deg_to_rad(tuning.max_tilt_deg):
			normal = axis.rotated(axis.cross(normal).normalized(), deg_to_rad(tuning.max_tilt_deg))
		var along_n: float = normal.dot(bone)
		var t: float = normal.dot(plane.project(contact) - ends[0]) / along_n if absf(along_n) > 0.00001 else 0.5
		t = clampf(t, tuning.cut_along_min[segment], tuning.cut_along_max[segment])
		centre = ends[0].lerp(ends[1], t)
		var radius: float = tuning.neck_radius_m if segment == DismemberRules.HEAD else tuning.joint_radius_m
		cut.split[segment] = 1
		var chain: int = DismemberRules.chain_mask(segment)
		# only the struck segment, what hangs below it and the near part of what it hangs from can be cut
		cut.chain = chain
		cut.struck = segment
		cut.axis = axis
		cut.region.fill(0)
		for s: int in range(DismemberRules.SEGMENTS):
			if (chain >> s) & 1 == 1 or s == DismemberRules.PARENT[segment]:
				cut.region[s] = 1
		for s: int in range(DismemberRules.SEGMENTS):
			var below: bool = (chain >> s) & 1 == 1 and s != segment
			if below or s == DismemberRules.PARENT[segment]:
				cut.side[s] = 1 if below else 0
				cut.near[s] = centre
				cut.near_m[s] = radius
	cut.plane = Plane(normal, centre)
	cut.centre = centre
	return cut
