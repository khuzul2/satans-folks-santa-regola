class_name AmbushWarmup
extends Node
## P3-Z3: everything a wave's bodies load on first use, asked for on a background thread while the ambush is announced, and held from then
## on (a body scene nobody holds was loaded again at every spawn). Then each body stands a few frames in a small viewport of its own, never
## shown, so that its meshes and materials have been drawn once before the burst. Last, the exact-wound data of the bodies that are cut
## exactly (ExactBody.Warm, one step a frame). A burst that comes early only waits for what is not in yet.

const VIEW: Vector2i = Vector2i(64, 36)
const DRAWN_FRAMES: int = 3

static var _held: Dictionary[String, Resource] = {}

var reads_max: int = TerrainConsts.reads_at_once()

var _paths: Array[String] = []
var _asked: Dictionary[String, bool] = {}   # path -> true, being read: a few at a time (TerrainConsts.reads_at_once)
var _to_draw: Array[String] = []          # body scenes still to be shown to the little viewport
var _exact: Array[String] = []            # of those: worn by somebody who is cut exactly
var _wounds: Array[ExactBody.Warm] = []   # their meshes, read ahead one after the other
var _worn: Array[Array] = []              # [mesh, skin, map only] of the body an actor scene comes in (see `_plan`)
var _view: SubViewport
var _frames_left: int = 0
var _wisp: bool = false                   # the Sisters' light is still to be drawn once, in the next little viewport


## `extra`: further resources to load and hold (the reveal's rim shader).
static func make(parent: Node, actor_ids: Array[StringName], extra: Array[String] = []) -> AmbushWarmup:
	var w: AmbushWarmup = AmbushWarmup.new()
	w.name = "AmbushWarmup"
	for id: StringName in actor_ids:
		w._plan(id)
	for path: String in extra:
		w._want(path)
	var director: WaveDirector = parent as WaveDirector
	if director != null and director.type != null:
		for path: String in TellKit.resources(director.type):
			w._want_drawn(path)
	parent.add_child(w)
	return w


static func held(path: String) -> bool:
	return _held.has(path)


func paths() -> Array[String]:
	return _paths


func is_done() -> bool:
	return _paths.all(func(p: String) -> bool: return _held.has(p)) and _to_draw.is_empty() and _view == null and _wounds.is_empty() and _worn.is_empty()


func _plan(actor_id: StringName) -> void:
	var def: ActorDef = Content.actor(EnemySpawner.ALIASES[actor_id] if EnemySpawner.ALIASES.has(actor_id) else actor_id)
	if def == null or def.scene == null:
		return
	var body: CombatActor = def.scene.instantiate() as CombatActor          # never enters the tree: only read
	var archetype: ArchetypeDef = body.archetype if body.archetype != null else Content.get_def(body.archetype_id) as ArchetypeDef
	var exact: bool = CombatActor.reads_exact(def)
	var worn: MeshInstance3D = Dismemberment.skinned_body(body) if exact else null
	var bodies: Array[String] = []
	if archetype != null:
		bodies.assign(archetype.model_candidates.filter(func(p: String) -> bool: return ResourceLoader.exists(p)))
		if bodies.is_empty() and exact and archetype.models.size() > 1:      # (CombatActor._pick_variant)
			bodies.assign(archetype.models.map(func(m: PackedScene) -> String: return m.resource_path))
	if worn != null:
		# with another body put on, the one the scene comes in is only bound to for a moment: its map is all it needs
		_worn.append([worn.mesh, worn.skin, not bodies.is_empty()])
	body.free()
	if archetype == null:
		return
	for path: String in bodies:
		_want(path)
		if not _to_draw.has(path):
			_to_draw.append(path)
		if exact:
			_exact.append(path)
			var light: String = ExactBody.light_file(path)
			if light != "":
				_want(light)
	_want(ActorAnimator.LIBRARY_PATH)
	if archetype.clip_library != "" and ResourceLoader.exists(archetype.clip_library):
		_want(archetype.clip_library)
	if archetype.eye_glow.a > 0.0:
		_want(CombatActor.EYE_SHADER)
	if archetype.carries_torch:
		_want(PlayerLantern.TORCH_SCENE)


## A resource of the tell; a scene is also shown once to the little viewport.
func _want_drawn(path: String) -> void:
	_want(path)
	if path.ends_with(".glb") or path.ends_with(".tscn"):
		if not _to_draw.has(path):
			_to_draw.append(path)
	elif path == TellKit.WISP_SHADER:
		_wisp = true


func _want(path: String) -> void:
	if _paths.has(path):
		return
	_paths.append(path)


func _process(_delta: float) -> void:
	var reading: int = 0
	for path: String in _paths:
		if _held.has(path):
			continue
		if not _asked.has(path):
			if reading >= reads_max:
				break
			ResourceLoader.load_threaded_request(path)
			_asked[path] = true
		var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			_held[path] = ResourceLoader.load_threaded_get(path)
			return                                  # one a frame
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			reading += 1
	if _view != null:
		_frames_left -= 1
		if _frames_left <= 0:
			_view.queue_free()
			_view = null
		return
	if not _to_draw.is_empty() and _held.has(_to_draw[0]):
		var path: String = _to_draw.pop_front()
		_draw_once(_held[path] as PackedScene, _exact.has(path))
	elif _to_draw.is_empty() and _paths.all(func(p: String) -> bool: return _held.has(p)):
		if not _worn.is_empty():                     # asked last: a mesh that is also a body has its job by now
			var worn: Array = _worn.pop_back()
			var mesh: Mesh = worn[0]
			var skin: Skin = worn[1]
			var map_only: bool = worn[2]
			_queue(ExactBody.warm(mesh, skin, map_only))
		elif _wounds.is_empty():
			set_process(false)
		elif _wounds[0].step():
			_wounds.pop_front()


func _draw_wisp() -> void:
	if not _wisp or not AmbushWarmup.held(TellKit.WISP_SHADER):
		return
	_wisp = false
	var card: MeshInstance3D = MeshInstance3D.new()
	var quad: QuadMesh = QuadMesh.new()
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = _held[TellKit.WISP_SHADER] as Shader
	quad.material = mat
	card.mesh = quad
	_view.add_child(card)


## Left or quit while still reading: no task is left running.
func _exit_tree() -> void:
	for job: ExactBody.Warm in _wounds:
		job.drop()
	_wounds.clear()


func _queue(job: ExactBody.Warm) -> void:
	if job != null:
		_wounds.append(job)


func _draw_once(scene: PackedScene, exact: bool) -> void:
	_view = SubViewport.new()
	_view.size = VIEW
	_view.own_world_3d = true
	GraphicsQuality.match_view(_view, get_tree().root)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_view)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 1.0, 3.0)
	_view.add_child(camera)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.shadow_enabled = true
	_view.add_child(sun)
	var model: Node = scene.instantiate()
	_view.add_child(model)
	_draw_wisp()
	var body: MeshInstance3D = Dismemberment.skinned_body(model) if exact else null
	if body != null:
		_queue(ExactBody.warm(body.mesh, body.skin))
	camera.make_current()
	_frames_left = DRAWN_FRAMES
