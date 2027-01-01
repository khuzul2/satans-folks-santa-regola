class_name AmbushWarmup
extends Node
## P3-Z3: everything a wave's bodies load on first use, asked for on a background thread while the ambush is announced, and held from then
## on (a body scene nobody holds was loaded again at every spawn). Then each body stands a few frames in a small viewport of its own, never
## shown, so that its meshes and materials have been drawn once before the burst. Last, the exact-wound data of the bodies that are cut
## exactly (ExactBody.Warm, one step a frame). A burst that comes early only waits for what is not in yet.
## Then one of each kind is put together whole in that viewport, hidden at first: a hidden body's pipelines are compiled in the background,
## those of its wounds too, while one shown a few ticks after it is made stops the picture until they are there (0.6 s on the PC). Then it
## is drawn, for what a driver leaves until the first draw.

const VIEW: Vector2i = Vector2i(64, 36)
const DRAWN_FRAMES: int = 3
const FIGURE_STEP_FRAMES: int = 3         # between two parts of the hidden body
const FIGURE_HOLD_S: float = 2.5          # it stands hidden this long before it is drawn
const PREWARM_ACTOR: StringName = &"en_elite_brigand"     # one body, cut exactly

static var _held: Dictionary[String, Resource] = {}

static var _prewarmed: bool = false

var hold_s: float = FIGURE_HOLD_S
var reads_max: int = TerrainConsts.reads_at_once()

var _paths: Array[String] = []
var _asked: Dictionary[String, bool] = {}   # path -> true, being read: a few at a time (TerrainConsts.reads_at_once)
var _to_draw: Array[String] = []          # body scenes still to be shown to the little viewport
var _exact: Array[String] = []            # of those: worn by somebody who is cut exactly
var _mapped: Array[String] = []           # worn by somebody who is not cut exactly: only the map of the segments is read
var _wounds: Array[ExactBody.Warm] = []   # their meshes, read ahead one after the other
var _worn: Array[Array] = []              # [mesh, skin, map only] of the body an actor scene comes in (see `_plan`)
var _view: SubViewport
var _frames_left: int = 0
var _kinds: Array[StringName] = []        # actors of whom one is still to stand hidden
var _figure: CombatActor
var _figure_wait: float = 0.0             # seconds to its next part, or to its end
var _figure_whole: bool = false
var _figure_frames: int = 0               # drawn frames left
var _figure_parts: Array[GeometryInstance3D] = []          # its meshes that are not drawn yet
var _stage: SubViewport                   # its own little viewport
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


## What every exactly cut body brings along (wound skin, cut faces, clots, flesh) is compiled behind the loading screen, with one of them as its
## wearer: the first of a start stopped the picture for 0.8 to 1.1 s, in an ambush or as it was read ahead. His files are read here on
## the main thread: read on the pool while shaders are compiled they can hang a first start.
static func prewarm(host: Node) -> void:
	if _prewarmed or host == null or not host.is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_prewarmed = true
	var w: AmbushWarmup = make(host, [PREWARM_ACTOR] as Array[StringName])
	w.hold_s = 0.0
	w.process_mode = Node.PROCESS_MODE_ALWAYS      # the loading waits for it, paused or not
	w.set_process(false)
	for path: String in w.paths():
		if not _held.has(path):
			_held[path] = load(path)
			await host.get_tree().process_frame
	w.set_process(true)
	while is_instance_valid(w) and not w.is_done():
		await host.get_tree().process_frame
	if is_instance_valid(w):
		w.queue_free()


static func held(path: String) -> bool:
	return _held.has(path)


func paths() -> Array[String]:
	return _paths


func is_done() -> bool:
	return _paths.all(func(p: String) -> bool: return _held.has(p)) and _to_draw.is_empty() and _view == null and _wounds.is_empty() and _worn.is_empty() \
			and _kinds.is_empty() and _figure == null


func _plan(actor_id: StringName) -> void:
	var def: ActorDef = Content.actor(EnemySpawner.ALIASES[actor_id] if EnemySpawner.ALIASES.has(actor_id) else actor_id)
	if def == null or def.scene == null:
		return
	var body: CombatActor = def.scene.instantiate() as CombatActor          # never enters the tree: only read
	var archetype: ArchetypeDef = body.archetype if body.archetype != null else Content.get_def(body.archetype_id) as ArchetypeDef
	var exact: bool = CombatActor.reads_exact(def)
	var worn: MeshInstance3D = Dismemberment.skinned_body(body)
	if not _kinds.has(actor_id):
		_kinds.append(actor_id)
	var bodies: Array[String] = []
	if archetype != null:
		bodies.assign(archetype.model_candidates.filter(func(p: String) -> bool: return ResourceLoader.exists(p)))
		if bodies.is_empty() and worn != null and archetype.models.size() > 1:      # (CombatActor._pick_variant)
			bodies.assign(archetype.models.map(func(m: PackedScene) -> String: return m.resource_path))
	if worn != null:
		# with another body put on, the one the scene comes in is only bound to for a moment: its map is all it needs
		_worn.append([worn.mesh, worn.skin, not exact or not bodies.is_empty()])
	body.free()
	if exact:
		for shader: String in [ExactWounds.SHADER_PATH, ExactWounds.FILM_SHADER_PATH, ExactWounds.CAP_SHADER_PATH, ExactWounds.INSIDE_SHADER_PATH]:
			_want(shader)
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
		else:
			_mapped.append(path)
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


func _process(delta: float) -> void:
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
		_draw_once(_held[path] as PackedScene, _exact.has(path), _mapped.has(path))
	elif _to_draw.is_empty() and _paths.all(func(p: String) -> bool: return _held.has(p)):
		if not _worn.is_empty():                     # asked last: a mesh that is also a body has its job by now
			var worn: Array = _worn.pop_back()
			var mesh: Mesh = worn[0]
			var skin: Skin = worn[1]
			var map_only: bool = worn[2]
			_queue(ExactBody.warm(mesh, skin, map_only))
		elif not _wounds.is_empty():
			if _wounds[0].step():
				_wounds.pop_front()
		elif not _kinds.is_empty() or _figure != null:
			_tick_figure(delta)
		else:
			set_process(false)


func _tick_figure(delta: float) -> void:
	if _figure != null and _figure.visible:
		_figure_frames -= 1
		if _figure_frames > 0:
			return
		if not _figure_parts.is_empty():                 # one part after the other: several short waits instead of a long one
			_figure_parts.pop_back().visible = true
			_figure_frames = DRAWN_FRAMES
		else:
			_stage.free()                                # and the figure with it
			_stage = null
			_figure = null
		return
	_figure_wait -= delta
	if _figure_wait > 0.0:
		return
	_figure_wait = FIGURE_STEP_FRAMES / 60.0
	if _figure == null:
		_figure_whole = false
		_stage = _little_view()
		var kind: StringName = _kinds.pop_front()
		_figure = EnemySpawner.prepare(_stage, kind)
		if _figure == null:
			_stage.free()
			_stage = null
	elif _figure_whole:
		for node: Node in _figure.find_children("*", "GeometryInstance3D", true, false):
			var part: GeometryInstance3D = node as GeometryInstance3D
			if part.visible:
				part.visible = false
				_figure_parts.append(part)
		_figure.visible = true
		_figure_frames = 1
	elif not _figure.build_step():
		_figure_whole = true
		_figure_wait = hold_s if DisplayServer.get_name() != "headless" else 0.0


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


func _draw_once(scene: PackedScene, exact: bool, mapped: bool) -> void:
	_view = _little_view()
	var model: Node = scene.instantiate()
	for light: Node in model.find_children("*", "Light3D", true, false) + [model]:
		light.remove_from_group(GroupNames.LAMP)       # no lamp of the world: the torch burnt at its origin, and a whole yard counted as lit
	_view.add_child(model)
	_draw_wisp()
	var body: MeshInstance3D = Dismemberment.skinned_body(model) if exact or mapped else null
	if body != null:
		_queue(ExactBody.warm(body.mesh, body.skin, not exact))
	_frames_left = DRAWN_FRAMES


func _little_view() -> SubViewport:
	var view: SubViewport = SubViewport.new()
	view.size = VIEW
	view.own_world_3d = true
	GraphicsQuality.match_view(view, get_tree().root)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)
	var camera: Camera3D = Camera3D.new()
	camera.position = Vector3(0.0, 1.0, 3.0)
	view.add_child(camera)
	var sun: DirectionalLight3D = DirectionalLight3D.new()
	sun.shadow_enabled = true
	view.add_child(sun)
	camera.make_current()
	return view
