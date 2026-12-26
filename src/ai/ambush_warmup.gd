class_name AmbushWarmup
extends Node
## P3-Z3: everything a wave's bodies load on first use, asked for on a background thread while the ambush is announced, and held from then
## on (a body scene nobody holds was loaded again at every spawn). Then each body stands a few frames in a small viewport of its own, never
## shown, so that its meshes and materials have been drawn once before the burst. A burst that comes early only waits for what is not in yet.

const VIEW: Vector2i = Vector2i(64, 36)
const DRAWN_FRAMES: int = 3

static var _held: Dictionary[String, Resource] = {}

var _paths: Array[String] = []
var _to_draw: Array[String] = []          # body scenes still to be shown to the little viewport
var _view: SubViewport
var _frames_left: int = 0


## `extra`: further resources to load and hold (the reveal's rim shader).
static func make(parent: Node, actor_ids: Array[StringName], extra: Array[String] = []) -> AmbushWarmup:
	var w: AmbushWarmup = AmbushWarmup.new()
	w.name = "AmbushWarmup"
	for id: StringName in actor_ids:
		w._plan(id)
	for path: String in extra:
		w._want(path)
	parent.add_child(w)
	return w


static func held(path: String) -> bool:
	return _held.has(path)


func paths() -> Array[String]:
	return _paths


func is_done() -> bool:
	return _paths.all(func(p: String) -> bool: return _held.has(p)) and _to_draw.is_empty() and _view == null


func _plan(actor_id: StringName) -> void:
	var def: ActorDef = Content.actor(EnemySpawner.ALIASES[actor_id] if EnemySpawner.ALIASES.has(actor_id) else actor_id)
	if def == null or def.scene == null:
		return
	var body: CombatActor = def.scene.instantiate() as CombatActor          # never enters the tree: only read
	var archetype: ArchetypeDef = body.archetype if body.archetype != null else Content.get_def(body.archetype_id) as ArchetypeDef
	body.free()
	if archetype == null:
		return
	for path: String in archetype.model_candidates:
		if ResourceLoader.exists(path):
			_want(path)
			if not _to_draw.has(path):
				_to_draw.append(path)
	_want(ActorAnimator.LIBRARY_PATH)
	if archetype.clip_library != "" and ResourceLoader.exists(archetype.clip_library):
		_want(archetype.clip_library)
	if archetype.eye_glow.a > 0.0:
		_want(CombatActor.EYE_SHADER)
	if archetype.carries_torch:
		_want(PlayerLantern.TORCH_SCENE)


func _want(path: String) -> void:
	if _paths.has(path):
		return
	_paths.append(path)
	if not _held.has(path):
		ResourceLoader.load_threaded_request(path)


func _process(_delta: float) -> void:
	for path: String in _paths:
		if not _held.has(path) and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_held[path] = ResourceLoader.load_threaded_get(path)
			return                                  # one a frame
	if _view != null:
		_frames_left -= 1
		if _frames_left <= 0:
			_view.queue_free()
			_view = null
		return
	if not _to_draw.is_empty() and _held.has(_to_draw[0]):
		_draw_once(_held[_to_draw.pop_front()] as PackedScene)
	elif _to_draw.is_empty() and _paths.all(func(p: String) -> bool: return _held.has(p)):
		set_process(false)


func _draw_once(scene: PackedScene) -> void:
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
	_view.add_child(scene.instantiate())
	camera.make_current()
	_frames_left = DRAWN_FRAMES
