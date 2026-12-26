class_name DreamWorld
extends Node3D
## The Dream World (game-design.md 3, 16; art-direction.md 7): a church hung upside down over black water,
## one amber light, 300 m below the village. PM1-D1: it is a vision, not a void. Two looks (DreamLook): "drowned
## mirror" (planar-mirror water, the village upside down where the sky should be) and "smoke and ember" (layered
## smoke, floating church fragments, embers, far candles), both under the same Dream-only post-process (DreamPost). Seven places (DreamPlaces.specs: a pew,
## a sickbed, the font, a coffin, the parish book, a chained door, the altar under the inverted tower) each
## start a speech of Satan's (DreamSpeech), and an arrival speech starts by itself.
##
## Contract with OpeningDirector (src/meta/opening.gd): a node with `finished`, and `enter(player)`, which
## moves the player in and gives the controls back. The same scene serves Satan's final command (the
## `dream` console command): `leave()` puts the player back where they stood.
## The altar is the way out: the first use speaks and turns its prompt to "Wake up", the second wakes.
## `finished` is emitted once: after waking at the altar (and a short pause), after `idle_timeout_s` of
## standing still while nobody speaks, or by `skip()` (console command `dream_skip`).
##
## There is one WorldEnvironment in the game: the Dream shows its own Environment over it with the controller's
## push_override / pop_override (sky, fog, glow, tone mapping of the look), and takes the sun and the moon off
## its own render layer while it is up. Everything the look adds (environment override, post-process, mirror
## viewport, player bob) is undone in `leave()` and in `_exit_tree`.
##
## Cost (PM1-F5): the overworld (`GameMain.world`) is hidden while the Dream is up and shown again when it
## leaves or is freed, so nothing of the village (or its sun shadow cascades) is drawn 300 m above. All the
## static church kit is merged once into one ArrayMesh (one surface per material) and shared by every Dream
## instance; `prewarm()` builds it and compiles the shaders during loading, so entering has no hitch.

signal finished
signal station_used(index: int)

const SCENE_PATH: String = "res://scenes/world/poi/dream.tscn"
const GROUP: StringName = &"dream_world"
const DEPTH_M: float = -300.0
## All the Dream's meshes sit on this render layer (20); the world's sun and moon do not light it.
const RENDER_LAYER: int = 1 << 19
const DRONE_CUE: StringName = &"cue_drone_rumble"
const WATER_SHADER: String = "res://shaders/dream_water.gdshader"
const KIT: String = "res://assets/library/quaternius-modular-ruins/models/structures/quaternius-modular-ruins/lowpoly_structure_quaternius-modular-ruins_%s_unrigged.glb"
const PROP: String = "res://assets/library/%s/models/props/%s/lowpoly_prop_%s_%s_unrigged.glb"
const TOWER: String = "res://assets/library/quaternius-medieval-village-megakit/models/structures/quaternius-medieval-village-megakit/lowpoly_structure_quaternius-medieval-village-megakit_roof-tower-round-tiles_unrigged.glb"
const MAT_STONE: String = "res://assets/forged/materials/mat_church_stone.tres"
const MAT_PLANKS: String = "res://assets/forged/materials/mat_planks.tres"
## Subtitle size in the 1920x1080 reference (about 33 px at 900p; the theme's body text is 22 px at 900p).
const SUBTITLE_SIZE: int = 40
const AMBER: Color = Color(1.0, 0.62, 0.26)
## The water is on its own render layer (19) so the mirror camera can leave it out.
const WATER_LAYER: int = 1 << 18
## Footstep cadence and sway while dreaming: slower and heavier.
## (a longer stride is a slower cadence; the head motion itself is left as the walk-camera task made it)
const DREAM_STRIDE_MUL: float = 1.6
const REFLECTION_SCALE: float = 0.4
## The merged church kit, built once (see `_bake`) and shared by every Dream.
static var _baked: ArrayMesh = null
static var _prewarmed: Dictionary[int, bool] = {}

## Geometry, in metres, local to the scene root. The player enters at +Z and walks to -Z.
const CEILING_Y: float = 8.0
const NAVE_HALF_WIDTH: float = 7.0
const NAVE_Z_FRONT: float = 6.0
const NAVE_Z_BACK: float = -44.0
const COLUMN_X: float = 4.0
const SPAWN: Vector3 = Vector3(0.0, 0.2, 4.0)
const LANTERN: Vector3 = Vector3(0.0, 3.4, -16.0)
const TOWER_Z: float = -34.0
const FONT_Z: float = -20.0
const PEW_Z: float = -8.0

## The arrival speech starts this long after entering.
const ARRIVAL_DELAY_S: float = 2.5
const ARRIVAL_LINES: int = 3
## A second press on the altar is ignored for this long, against a double press.
const WAKE_GUARD_S: float = 0.8

@export var idle_hint_s: float = 40.0
@export var idle_timeout_s: float = 150.0
@export var outro_delay_s: float = 3.0

var player: Player = null
var stations: Array[DreamStation] = []
var used: int = 0
var is_finished: bool = false
var inside: bool = false              # from enter() to leave() (the music)
var idle_s: float = 0.0
var subtitle: Label
var speech: DreamSpeech = null
var waking: bool = false
var places: DreamPlaces = null
var lantern: OmniLight3D
var water_material: ShaderMaterial = null
## Which look this Dream has (set before it is added to the tree to choose; default is `DreamLook.kind_from_args()`).
var look: DreamLook.Kind = DreamLook.kind_from_args()
var post: DreamPost = null
var reflection: DreamReflection = null
var dressing: DreamDressing = null
var dream_environment: Environment = null

var _saved_position: Vector3 = Vector3.ZERO
var _saved_yaw: float = 0.0
var _saved_pitch: float = 0.0
var _saved_scripted: bool = false
var _saved_masks: Dictionary[DirectionalLight3D, int] = {}
var _last_position: Vector3 = Vector3.ZERO
var _last_yaw: float = 0.0
var _arrival_in: float = -1.0
var _altar_age: float = -1.0       # seconds since the altar's first use; -1 before it
var _wake_left: float = 0.0
var _idle_hinted: bool = false
var _all_heard_said: bool = false
var _entered: bool = false
var _static_root: Node3D = null
var _hidden_world: Node3D = null
var _wake: float = 0.0
var _env_pushed: bool = false
var _saved_tuning: PlayerTuning = null
var _whisper_t: float = 0.0


func _ready() -> void:
	add_to_group(GROUP)
	top_level = true
	global_position = Vector3(0.0, DEPTH_M, 0.0)
	_build()


func _exit_tree() -> void:
	_end_look()
	_restore_lights()
	_show_world()


## Moves the player into the Dream and gives them the controls. The Dream is placed 300 m below the player
## (same x and z, so the streamer has nothing new to load).
func enter(p_player: Player) -> void:
	player = p_player
	_entered = true
	inside = true
	_saved_position = player.global_position
	_saved_yaw = player.rotation.y
	_saved_pitch = player.head.rotation.x if player.head != null else 0.0
	_saved_scripted = player.scripted
	global_position = Vector3(player.global_position.x, DEPTH_M, player.global_position.z)
	if water_material != null:
		water_material.set_shader_parameter(&"lantern_pos", global_position + LANTERN)
	player.velocity = Vector3.ZERO
	player.global_position = global_position + SPAWN
	player.set_look(0.0, 0.0)
	player.scripted = false
	_last_position = player.global_position
	_last_yaw = player.rotation.y
	_dim_world_lights()
	_hide_world()
	_begin_look()
	_arrival_in = ARRIVAL_DELAY_S
	Audio.play_at(DRONE_CUE, player.global_position)
	Log.info(&"world", &"dream_enter", {})


## Puts the player back where they stood (the console command; the opening places the player itself).
func leave() -> void:
	inside = false
	if player != null and is_instance_valid(player):
		player.velocity = Vector3.ZERO
		player.global_position = _saved_position
		player.set_look(_saved_yaw, _saved_pitch)
		player.scripted = _saved_scripted
	_end_look()
	_restore_lights()
	_show_world()


## `dream_skip`: ends the Dream now.
func skip() -> void:
	_finish()


func station_count() -> int:
	return stations.size()


func _process(delta: float) -> void:
	# the whisper: a slow shimmer on the subtitle while it is up
	if subtitle != null and subtitle.modulate.a > 0.0:
		_whisper_t += delta
		subtitle.self_modulate.a = 0.86 + 0.14 * sin(_whisper_t * 1.7) * sin(_whisper_t * 0.63 + 1.0)


func _physics_process(delta: float) -> void:
	if not _entered or player == null:
		return
	_update_water(delta)
	if is_finished:
		return
	var moved: bool = player.global_position.distance_to(_last_position) > 0.02 \
			or absf(player.rotation.y - _last_yaw) > 0.002
	_last_position = player.global_position
	_last_yaw = player.rotation.y
	_tick_speeches(delta)
	_tick_idle(moved, delta)


func _tick_speeches(delta: float) -> void:
	if _arrival_in >= 0.0:
		_arrival_in -= delta
		if _arrival_in < 0.0:
			speech.say(&"ARRIVAL", DreamSpeech.line_keys(&"ARRIVAL", ARRIVAL_LINES))
	if _altar_age >= 0.0:
		_altar_age += delta
	if waking:
		_wake_left -= delta
		if _wake_left <= 0.0:
			_finish()


## The idle clock runs only while nobody speaks: a hint first, then the Dream ends.
func _tick_idle(moved: bool, delta: float) -> void:
	if moved:
		idle_s = 0.0
		_idle_hinted = false
		return
	if waking or is_finished or speech.is_speaking():
		return
	idle_s += delta
	if idle_s >= idle_timeout_s:
		Log.info(&"world", &"dream_idle_exit", {})
		_finish()
	elif idle_s >= idle_hint_s and not _idle_hinted:
		_idle_hinted = true
		speech.say(&"IDLE", [&"DREAM_IDLE"] as Array[StringName])


## The place with speech id `id`, or null.
func station(id: StringName) -> DreamStation:
	for s: DreamStation in stations:
		if s.id == id:
			return s
	return null


func _on_station(s: DreamStation) -> void:
	if is_finished or waking:
		return
	var first: bool = not s.done
	if first:
		s.done = true
		used += 1
	_arrival_in = -1.0
	idle_s = 0.0
	_idle_hinted = false
	if s.id == &"ALTAR":
		if _altar_age < 0.0:
			_altar_age = 0.0
			s.interactable.prompt_key = &"PROMPT_DREAM_WAKE"
			speech.say(s.id, s.line_keys())
		elif _altar_age >= WAKE_GUARD_S:
			_wake_up()
	elif speech.speaking_id() == s.id:
		speech.advance()
	else:
		speech.say(s.id, s.line_keys())
	if first:
		station_used.emit(stations.find(s))


func _wake_up() -> void:
	waking = true
	_wake_left = outro_delay_s
	for s: DreamStation in stations:
		s.interactable.enabled = false
	speech.say(&"WAKE", [&"DREAM_WAKE"] as Array[StringName])


## Every place heard does not end the Dream: it is said once, after the last one's speech, where the way out is.
func _on_speech_ended(id: StringName) -> void:
	if _all_heard_said or waking or is_finished or used < stations.size() or station(id) == null:
		return
	_all_heard_said = true
	speech.say(&"ALL_HEARD", [&"DREAM_ALL_HEARD"] as Array[StringName])


func _finish() -> void:
	if is_finished:
		return
	is_finished = true
	finished.emit()


## The ripples follow the player: they spread from where they stand, stronger while they walk.
func _update_water(delta: float) -> void:
	if water_material == null:
		return
	var speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	_wake = lerpf(_wake, clampf(speed / 3.0, 0.0, 1.0), clampf(delta * 4.0, 0.0, 1.0))
	water_material.set_shader_parameter(&"player_pos", player.global_position)
	water_material.set_shader_parameter(&"wake", _wake)


# --- the look: environment, post-process, mirror, slowed steps -----------------------------------------------

func _begin_look() -> void:
	if _env_pushed:
		return
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	if ctrl != null and dream_environment != null:
		ctrl.push_override(dream_environment)
		_env_pushed = true
	if post == null:
		post = DreamPost.new()
		add_child(post)
		if look == DreamLook.Kind.SMOKE:
			post.material.set_shader_parameter(&"desat", 0.9)
	if reflection != null:
		reflection.source = player.camera
		reflection.water_y = global_position.y
	if dressing != null and DreamPost.reduced_motion():
		dressing.set_calm(0.3)
	if player.tuning != null and _saved_tuning == null:
		_saved_tuning = player.tuning
		var slow: PlayerTuning = player.tuning.duplicate() as PlayerTuning
		slow.stride_crouch *= DREAM_STRIDE_MUL
		slow.stride_walk *= DREAM_STRIDE_MUL
		slow.stride_sprint *= DREAM_STRIDE_MUL
		player.tuning = slow


## Takes everything the look put on the game away again (idempotent).
func _end_look() -> void:
	if _env_pushed:
		var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
		if ctrl != null:
			ctrl.pop_override()
		_env_pushed = false
	if post != null and is_instance_valid(post):
		post.queue_free()
		post.visible = false
		post = null
	if reflection != null and is_instance_valid(reflection):
		reflection.source = null
		reflection.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _saved_tuning != null:
		if player != null and is_instance_valid(player):
			player.tuning = _saved_tuning
		_saved_tuning = null


# --- the overworld is not drawn while the Dream is up ---------------------------------------------------

func _hide_world() -> void:
	if _hidden_world != null:
		return
	var main: GameMain = player.get_parent() as GameMain
	if main == null or main.world == null:
		return
	_hidden_world = main.world
	_hidden_world.visible = false


func _show_world() -> void:
	if _hidden_world != null and is_instance_valid(_hidden_world):
		_hidden_world.visible = true
	_hidden_world = null


## True while the overworld is hidden by the Dream.
func world_hidden() -> bool:
	return _hidden_world != null


# --- the sun and the moon stay out ----------------------------------------------------------------

func _dim_world_lights() -> void:
	var ctrl: WorldEnvironmentController = WorldEnvironmentController.current()
	if ctrl == null:
		return
	for light: DirectionalLight3D in [ctrl.sun, ctrl.moon]:
		if light != null and not _saved_masks.has(light):
			_saved_masks[light] = light.light_cull_mask
			light.light_cull_mask = light.light_cull_mask & ~RENDER_LAYER


func _restore_lights() -> void:
	for light: DirectionalLight3D in _saved_masks:
		if is_instance_valid(light):
			light.light_cull_mask = _saved_masks[light]
	_saved_masks.clear()


# --- building ---------------------------------------------------------------------------------------

func _build() -> void:
	dream_environment = DreamLook.environment(look)
	_build_water()
	_build_collision()
	_build_statics()
	_build_stations()
	_build_light()
	_build_dressing()
	_build_ui()


## The church, the tower, the altar, the pews and the font's stem: merged into one mesh the first time, and
## the same mesh every time after.
func _build_statics() -> void:
	if _baked == null:
		_static_root = Node3D.new()
		_build_nave()
		_build_tower_and_altar()
		_build_pews()
		_build_font()
		_baked = bake(_static_root)
		_static_root.free()
		_static_root = null
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "Church"
	node.mesh = _baked
	node.layers = RENDER_LAYER
	add_child(node)


## Merges every mesh under `root` into one ArrayMesh with one surface per material (also used for the fragments).
static func bake(root: Node3D) -> ArrayMesh:
	var tools: Dictionary[Material, SurfaceTool] = {}
	_collect(root, Transform3D.IDENTITY, tools)
	var mesh: ArrayMesh = ArrayMesh.new()
	for mat: Material in tools:
		tools[mat].commit(mesh)
	return mesh


static func _collect(node: Node, parent_xf: Transform3D, tools: Dictionary[Material, SurfaceTool]) -> void:
	for child: Node in node.get_children():
		var n3: Node3D = child as Node3D
		if n3 == null:
			continue
		var xf: Transform3D = parent_xf * n3.transform
		var mi: MeshInstance3D = n3 as MeshInstance3D
		if mi != null and mi.mesh != null:
			for surf: int in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.material_override
				if mat == null:
					mat = mi.get_surface_override_material(surf)
				if mat == null:
					mat = mi.mesh.surface_get_material(surf)
				if mat == null:
					mat = StandardMaterial3D.new()
				if not tools.has(mat):
					var st: SurfaceTool = SurfaceTool.new()
					st.begin(Mesh.PRIMITIVE_TRIANGLES)
					st.set_material(mat)
					tools[mat] = st
				tools[mat].append_from(mi.mesh, surf, xf)
		_collect(n3, xf, tools)


## Builds the merged church and compiles the Dream's shaders in a tiny off-screen viewport, so that
## entering it later costs nothing. Call it while the game is loading; it is safe to call twice.
static func prewarm(host: Node) -> void:
	if host == null or not host.is_inside_tree():
		return
	for kind: DreamLook.Kind in [DreamLook.default_kind, DreamLook.Kind.SMOKE if DreamLook.default_kind == DreamLook.Kind.MIRROR else DreamLook.Kind.MIRROR]:
		if _prewarmed.has(kind):
			continue
		_prewarmed[kind] = true
		var port: SubViewport = SubViewport.new()
		port.own_world_3d = true
		port.size = Vector2i(96, 64)
		GraphicsQuality.match_view(port, host.get_tree().root)
		port.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		host.add_child(port)
		var dream: DreamWorld = (load(SCENE_PATH) as PackedScene).instantiate() as DreamWorld
		dream.look = kind
		port.add_child(dream)
		var cam: Camera3D = Camera3D.new()
		cam.position = Vector3(0.0, 1.6, 4.0)
		cam.rotation.y = 0.0
		cam.far = 200.0
		cam.environment = dream.dream_environment
		port.add_child(cam)
		cam.global_position = dream.global_position + Vector3(0.0, 1.6, 4.0)
		cam.current = true
		if dream.reflection != null:
			dream.reflection.source = cam
			dream.reflection.water_y = dream.global_position.y
		var post_warm: DreamPost = DreamPost.new()
		port.add_child(post_warm)
		var tree: SceneTree = host.get_tree()
		for i: int in range(4):
			await tree.process_frame
		port.queue_free()


func _build_water() -> void:
	var smoke: bool = look == DreamLook.Kind.SMOKE
	var mat: ShaderMaterial = ShaderMaterial.new()
	mat.shader = load(WATER_SHADER) as Shader
	mat.set_shader_parameter(&"lantern_pos", global_position + LANTERN)
	mat.set_shader_parameter(&"horizon_color", DreamLook.horizon_color(look))
	mat.set_shader_parameter(&"murk", 0.55 if smoke else 0.0)
	mat.set_shader_parameter(&"reflect_strength", 0.7 if smoke else 0.95)
	mat.set_shader_parameter(&"fade_near", 40.0 if smoke else 90.0)
	mat.set_shader_parameter(&"fade_far", 150.0 if smoke else 340.0)
	water_material = mat
	reflection = DreamReflection.new()
	reflection.setup(DreamLook.reflection_environment(dream_environment), REFLECTION_SCALE * (0.6 if smoke else 1.0))
	add_child(reflection)
	mat.set_shader_parameter(&"reflection_tex", reflection.get_texture())
	var plane: PlaneMesh = PlaneMesh.new()
	plane.size = Vector2(700.0, 700.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	var water: MeshInstance3D = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = mat
	water.layers = WATER_LAYER
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.extra_cull_margin = 4000.0
	water.position = Vector3(0.0, 0.0, -20.0)
	add_child(water)


func _build_collision() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	add_child(body)
	# The floor: a few centimetres under the water, so the player walks on it.
	_box_shape(body, Vector3(0.0, -0.53, -20.0), Vector3(40.0, 1.0, 70.0))
	var wall_x: float = NAVE_HALF_WIDTH + 2.0
	_box_shape(body, Vector3(wall_x + 0.5, 5.0, -20.0), Vector3(1.0, 12.0, 70.0))
	_box_shape(body, Vector3(-wall_x - 0.5, 5.0, -20.0), Vector3(1.0, 12.0, 70.0))
	_box_shape(body, Vector3(0.0, 5.0, NAVE_Z_FRONT + 2.5), Vector3(40.0, 12.0, 1.0))
	_box_shape(body, Vector3(0.0, 5.0, NAVE_Z_BACK - 1.5), Vector3(40.0, 12.0, 1.0))


func _box_shape(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	body.add_child(shape)


## The church kit, turned over: floor tiles become the ceiling, columns and arches hang from it.
func _build_nave() -> void:
	var hung: Basis = Basis(Vector3.RIGHT, PI)               # upside down: the kit's top faces the water
	var side: Basis = Basis(Vector3.UP, PI * 0.5) * hung      # same, turned to run along Z
	var x: float = -NAVE_HALF_WIDTH + 1.0
	while x <= NAVE_HALF_WIDTH - 0.5:
		var z: float = NAVE_Z_FRONT - 1.0
		while z >= NAVE_Z_BACK + 0.5:
			if _ceiling_tile_present(x, z):
				_kit("floor-standard", Transform3D(hung, Vector3(x, CEILING_Y, z)))
			z -= 2.0
		x += 2.0
	var z_col: float = 2.0
	while z_col >= NAVE_Z_BACK + 4.0:
		for sx: float in [-1.0, 1.0]:
			_kit("column-round", Transform3D(hung, Vector3(sx * COLUMN_X, CEILING_Y, z_col)))
			_kit("column-round", Transform3D(hung, Vector3(sx * COLUMN_X, CEILING_Y - 4.0, z_col)))
			_kit("arch-gothic", Transform3D(side, Vector3(sx * COLUMN_X, CEILING_Y, z_col - 2.0)))
		z_col -= 4.0
	# The end wall: three pointed arches over the dark.
	for ex: float in [-4.0, 0.0, 4.0]:
		_kit("wall-arch-gothic", Transform3D(hung, Vector3(ex, CEILING_Y, NAVE_Z_BACK + 0.4)))
	_kit("window-open-double", Transform3D(hung, Vector3(-6.0, CEILING_Y, NAVE_Z_BACK + 0.4)))
	_kit("window-open-double", Transform3D(hung, Vector3(6.0, CEILING_Y, NAVE_Z_BACK + 0.4)))


## The ceiling is broken: about a third of its tiles are gone (never around the tower), so the Dream's sky or
## smoke shows through and the roof stops being a lid.
static func _ceiling_tile_present(x: float, z: float) -> bool:
	if absf(z - TOWER_Z) < 5.0 or z > NAVE_Z_FRONT - 2.5:
		return true
	var h: int = (int(x * 3.0) * 73856093) ^ (int(z * 2.0) * 19349663)
	return absi(h) % 100 >= 32


func _build_tower_and_altar() -> void:
	var hung: Basis = Basis(Vector3.RIGHT, PI)
	var tower: Node3D = _place(TOWER, Transform3D(hung, Vector3(0.0, CEILING_Y + 0.4, TOWER_Z)))
	tower.name = "InvertedTower"
	var altar: Node3D = _place(PROP % ["kenney-graveyard-kit", "kenney-graveyard-kit", "kenney-graveyard-kit", "altar-stone"],
			Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 2.2), Vector3(0.0, 0.0, TOWER_Z)))
	altar.name = "Altar"
	_candles(Vector3(-0.6, 1.07, TOWER_Z))
	_candles(Vector3(0.6, 1.07, TOWER_Z))


func _candles(at: Vector3) -> void:
	_place(PROP % ["quaternius-modular-ruins", "quaternius-modular-ruins", "quaternius-modular-ruins", "candles-1"],
			Transform3D(Basis.IDENTITY, at))


func _build_pews() -> void:
	var z: float = -2.0
	while z >= -16.0:
		for sx: float in [-1.0, 1.0]:
			_pew(Vector3(sx * 2.6, 0.0, z))
		z -= 3.0


## A bench of planks, standing in the water.
func _pew(at: Vector3) -> void:
	var mat: Material = load(MAT_PLANKS) as Material
	var pew: Node3D = Node3D.new()
	pew.name = "Pew"
	pew.position = at
	_static_root.add_child(pew)
	_mesh_box(pew, Vector3(2.2, 0.08, 0.5), Vector3(0.0, 0.45, 0.0), mat)
	_mesh_box(pew, Vector3(2.2, 0.55, 0.07), Vector3(0.0, 0.8, 0.28), mat)
	_mesh_box(pew, Vector3(0.08, 0.45, 0.5), Vector3(-1.05, 0.22, 0.0), mat)
	_mesh_box(pew, Vector3(0.08, 0.45, 0.5), Vector3(1.05, 0.22, 0.0), mat)


func _build_font() -> void:
	var stone: Material = load(MAT_STONE) as Material
	var pedestal: Node3D = _place(KIT % "column-round-short", Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, FONT_Z)))
	pedestal.name = "FontPedestal"
	var bowl: CylinderMesh = CylinderMesh.new()
	bowl.top_radius = 0.6
	bowl.bottom_radius = 0.45
	bowl.height = 0.22
	var bowl_node: MeshInstance3D = MeshInstance3D.new()
	bowl_node.name = "FontBowl"
	bowl_node.mesh = bowl
	bowl_node.material_override = stone
	bowl_node.layers = RENDER_LAYER
	bowl_node.position = Vector3(0.0, 1.85, FONT_Z)
	_static_root.add_child(bowl_node)
	var pool: CylinderMesh = CylinderMesh.new()
	pool.top_radius = 0.5
	pool.bottom_radius = 0.5
	pool.height = 0.02
	var pool_mat: StandardMaterial3D = StandardMaterial3D.new()
	pool_mat.albedo_color = Color.BLACK
	pool_mat.roughness = 0.02
	pool_mat.metallic = 0.0
	pool_mat.emission_enabled = true
	pool_mat.emission = AMBER
	pool_mat.emission_energy_multiplier = 0.25
	var pool_node: MeshInstance3D = MeshInstance3D.new()
	pool_node.name = "FontWater"
	pool_node.mesh = pool
	pool_node.material_override = pool_mat
	pool_node.layers = RENDER_LAYER
	pool_node.position = Vector3(0.0, 1.97, FONT_Z)
	_static_root.add_child(pool_node)


## The places that speak (DreamPlaces), and what is built for the new ones.
func _build_stations() -> void:
	places = DreamPlaces.new()
	add_child(places)
	places.build()
	for spec: DreamPlaces.Spec in DreamPlaces.specs():
		_station(spec)


func _build_light() -> void:
	lantern = OmniLight3D.new()
	lantern.name = "Lantern"
	lantern.light_color = AMBER
	lantern.light_energy = 16.0
	lantern.omni_range = 46.0
	lantern.omni_attenuation = 1.1
	lantern.shadow_enabled = true
	lantern.position = LANTERN
	add_child(lantern)
	var bulb: SphereMesh = SphereMesh.new()
	bulb.radius = 0.16
	bulb.height = 0.32
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = AMBER
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = AMBER
	mat.emission_energy_multiplier = 3.0
	var node: MeshInstance3D = MeshInstance3D.new()
	node.name = "LanternBulb"
	node.mesh = bulb
	node.material_override = mat
	node.layers = RENDER_LAYER
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = LANTERN
	add_child(node)
	DreamLook.build_fog_volumes(self, look)


## Flames, motes or embers, and (smoke look) the floating fragments and far candles.
func _build_dressing() -> void:
	dressing = DreamDressing.new()
	add_child(dressing)
	dressing.build(look, Vector3(0.0, 0.0, TOWER_Z))
	if look == DreamLook.Kind.MIRROR:
		var village: DreamVillage = DreamVillage.new()
		add_child(village)
		village.build()


func _build_ui() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.name = "Subtitles"
	layer.layer = 105          # above the fade overlay (100), below the dream placeholder (110) and the pause menu
	add_child(layer)
	var ui: Control = Control.new()
	UiTheme.fill(ui)
	layer.add_child(ui)
	subtitle = Label.new()
	subtitle.anchor_left = 0.0
	subtitle.anchor_right = 1.0
	subtitle.anchor_top = 1.0
	subtitle.anchor_bottom = 1.0
	subtitle.offset_left = 320.0
	subtitle.offset_right = -320.0
	subtitle.offset_top = -420.0        # room for three lines; the bottom edge stays put
	subtitle.offset_bottom = -230.0
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override(&"font_size", SUBTITLE_SIZE)
	subtitle.add_theme_color_override(&"font_color", Color(1.0, 0.86, 0.66))
	subtitle.add_theme_color_override(&"font_outline_color", Color.BLACK)
	subtitle.add_theme_constant_override(&"outline_size", 10)
	subtitle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	subtitle.modulate.a = 0.0
	ui.add_child(subtitle)
	speech = DreamSpeech.new()
	speech.name = "Speech"
	add_child(speech)
	speech.setup(subtitle)
	speech.ended.connect(_on_speech_ended)


func _station(spec: DreamPlaces.Spec) -> void:
	var s: DreamStation = DreamStation.new()
	s.name = "Station%d" % (stations.size() + 1)
	s.id = spec.id
	s.lines = spec.lines
	s.position = spec.at
	s.rotation.y = spec.yaw
	var area: Interactable = Interactable.new()
	area.name = "Interactable"
	area.prompt_key = spec.prompt
	var shape: CollisionShape3D = CollisionShape3D.new()
	if spec.radius > 0.0:
		var sphere: SphereShape3D = SphereShape3D.new()
		sphere.radius = spec.radius
		shape.shape = sphere
	else:
		var box: BoxShape3D = BoxShape3D.new()
		box.size = spec.box
		shape.shape = box
	area.add_child(shape)
	s.add_child(area)
	s.interactable = area
	add_child(s)
	area.interacted.connect(func(_actor: Node) -> void: _on_station(s))
	stations.append(s)


func _kit(piece: String, at: Transform3D) -> Node3D:
	return _place(KIT % piece, at)


func _place(path: String, at: Transform3D) -> Node3D:
	var node: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	node.transform = at
	_static_root.add_child(node)
	return node


func _mesh_box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> void:
	var box: BoxMesh = BoxMesh.new()
	box.size = size
	var node: MeshInstance3D = MeshInstance3D.new()
	node.mesh = box
	node.material_override = mat
	node.layers = RENDER_LAYER
	node.position = at
	parent.add_child(node)


# --- console commands (DebugCommands calls these) -----------------------------------------------------

static func active(tree: SceneTree) -> DreamWorld:
	return tree.get_first_node_in_group(GROUP) as DreamWorld


## `dream`: enters the Dream for testing; leaves when it is finished. Returns the console line.
static func debug_enter(tree: SceneTree) -> String:
	if active(tree) != null:
		return "error: the dream is already running"
	var p: Player = tree.get_first_node_in_group(GroupNames.PLAYER) as Player
	if p == null:
		return "error: no player"
	var dream: DreamWorld = (load(SCENE_PATH) as PackedScene).instantiate() as DreamWorld
	p.get_parent().add_child(dream)
	dream.enter(p)
	dream.finished.connect(func() -> void:
		dream.leave()
		dream.queue_free(), CONNECT_ONE_SHOT)
	return "dream: entered (dream_skip leaves)"


## `dream_skip`: ends the running Dream.
static func debug_skip(tree: SceneTree) -> String:
	var dream: DreamWorld = active(tree)
	if dream == null:
		return "error: no dream is running"
	dream.skip()
	return "dream: skipped"
