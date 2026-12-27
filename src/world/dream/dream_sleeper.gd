class_name DreamSleeper
extends Node3D
## One who sleeps in the drowned village (DreamTown): a villager's body standing ankle deep in the water with eyes
## shut, at the slow work of their day, a candle in the left hand. A look only: no brain, nothing to hit, nothing to
## kill. Used, they say their lines. Mestema sits instead, on the rim of the well, awake: eyes open, hands free, with
## clips of his own (Act.SIT). One who is dead in the waking world stands awake: no work, no candle, nothing to use.

const LIBRARY: String = "res://assets/forged/characters/humanoid_animations.res"
const SHADER: String = "res://shaders/dream_sleeper.gdshader"
const SEATED_LIBRARY: String = "res://assets/forged/characters/clips/mestema_clips.res"
const SEATED_IDLE: StringName = &"mestema_sit_idle"
const SEATED_TALK: StringName = &"mestema_sit_talk"
const SEATED_BLEND_S: float = 0.8
const BODY_DIR: String = "res://assets/forged/characters/%s/%s.glb"
const CLIP_PACE: float = 0.3
const NOTICE_M: float = 5.0
const TURN_PER_S: float = 0.7
const EYE_UV: Vector2 = Vector2(0.935, 0.055)
## The candle in the hand: its wick's foot from the hand bone, and the wax.
const HELD_UP_M: float = 0.11
const WAX_H: float = 0.09
const WAX_R: float = 0.019

static var _lids: Dictionary[String, ShaderMaterial] = {}      # one skin with shut eyes for all who wear a body
static var _wax: CylinderMesh = null
static var _wax_mat: StandardMaterial3D = null
static var _reach: CapsuleShape3D = null        # what the eye finds...
static var _solid: CapsuleShape3D = null        # ...and what the feet bump into

var id: StringName = &""
var actor_id: StringName = &""
var lines: int = 0
var interactable: Interactable = null
var pose: DreamSleeperPose = null
var skeleton: Skeleton3D = null
var body_path: String = ""
var candle_index: int = -1             # its flame in DreamTown's candles
var awake: bool = false
var notice_m: float = NOTICE_M
var _clips: AnimationPlayer = null
var _candle_wax: Node3D = null
var _tool: Node3D = null
var _candles: DreamCandles = null


## The first of `bodies` (folder names under assets/forged/characters) that exists.
static func body_of(bodies: Array[String]) -> String:
	for name_: String in bodies:
		var path: String = BODY_DIR % [name_, name_]
		if ResourceLoader.exists(path):
			return path
	return ""


func build(p_id: StringName, p_actor: StringName, bodies: Array[String], act: DreamSleeperPose.Act, p_lines: int,
		prompt: StringName, p_awake: bool = false) -> void:
	awake = p_awake
	if awake:
		notice_m = DreamTown.LOOK_M
	var seated: bool = act == DreamSleeperPose.Act.SIT and not awake
	id = p_id
	actor_id = p_actor
	lines = p_lines
	name = String(p_actor)
	body_path = body_of(bodies)
	var model: Node3D = (load(body_path) as PackedScene).instantiate() as Node3D
	add_child(model)
	for found: Node in model.find_children("*", "Skeleton3D", true, false):
		skeleton = found as Skeleton3D
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		mi.layers = DreamPlace.RENDER_LAYER
		if not seated and not awake:
			_shut_eyes(mi)
	var player_: AnimationPlayer = AnimationPlayer.new()
	model.add_child(player_)
	_clips = player_
	# moved by hand (advance), clip and modifiers together, as seldom as DreamCrowd says
	player_.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	if seated:
		player_.add_animation_library(&"", load(SEATED_LIBRARY) as AnimationLibrary)
		player_.play(SEATED_IDLE)
	else:
		player_.add_animation_library(&"", load(LIBRARY) as AnimationLibrary)
		player_.play(&"Idle", -1.0, CLIP_PACE)
	player_.seek(float(absi(hash(p_actor)) % 100) / 40.0, true)      # no two breathe in step
	pose = DreamSleeperPose.new()
	pose.act = act
	pose.time = float(absi(hash(p_actor)) % 100) / 17.0
	skeleton.add_child(pose)
	pose.modification_processed.connect(_hold)      # the hands are only there while the modifiers run
	SkirtBend.mount(self, model)
	BodyDistance.mount(self, model)
	if not seated and not awake:
		_build_candle()
	_build_tool(act)
	_build_body()
	if awake:
		return
	interactable = Interactable.new()
	interactable.name = "Interactable"
	interactable.prompt_key = prompt
	var shape: CollisionShape3D = CollisionShape3D.new()
	if _reach == null:
		_reach = CapsuleShape3D.new()
		_reach.radius = 0.55
		_reach.height = 1.9
	shape.shape = _reach
	shape.position.y = 0.95
	interactable.add_child(shape)
	add_child(interactable)


func line_keys() -> Array[StringName]:
	return DreamSpeech.line_keys(id, lines)


## The head follows `player_at` when near or looked at; `looked` is whether the player is looking.
func watch(player_at: Vector3, looked: bool, delta: float) -> void:
	var to: Vector3 = to_local(player_at)
	var near: bool = Vector2(to.x, to.z).length() < notice_m or looked
	var want: float = clampf(atan2(to.x, to.z), -DreamSleeperPose.TURN_MAX, DreamSleeperPose.TURN_MAX) if near else 0.0
	pose.turn = move_toward(pose.turn, want, delta * TURN_PER_S)
	pose.lift = move_toward(pose.lift, 1.0 if near else 0.0, delta * TURN_PER_S)


## Mestema's hands go with his words.
func set_talking(value: bool) -> void:
	var want: StringName = SEATED_TALK if value else SEATED_IDLE
	if pose.act == DreamSleeperPose.Act.SIT and _clips.current_animation != want:
		_clips.play(want, SEATED_BLEND_S)


## The work goes on by `delta`. Clip and modifiers always together, or the bare idle pose would show.
func advance(delta: float, calm: float, candles: DreamCandles) -> void:
	_candles = candles
	pose.time += delta * calm
	_clips.advance(delta)
	skeleton.advance(delta)


## The candle and the tool follow the hands.
func _hold() -> void:
	if not is_inside_tree() or _candle_wax == null:
		return
	var frame: Transform3D = skeleton.global_transform
	var left: Vector3 = frame * pose.hand_l
	if pose.act == DreamSleeperPose.Act.PRAY:
		left = left.lerp(frame * pose.hand_r, 0.5)
	var foot: Vector3 = left + global_basis * Vector3(0.0, HELD_UP_M - WAX_H, 0.05)
	_candle_wax.global_position = foot
	if candle_index >= 0 and _candles != null:
		_candles.move(candle_index, _candles.to_local(foot + Vector3(0.0, WAX_H, 0.0)))
	if _tool != null:
		var right: Vector3 = frame * pose.hand_r
		var fore: Vector3 = (right - frame * pose.elbow_r).normalized()
		if pose.act == DreamSleeperPose.Act.SWEEP:
			var head_at: Vector3 = global_position + global_basis * Vector3(0.45 * sin(pose.time * 0.9), 0.12, 0.62)
			_tool.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, (right - head_at).normalized())), head_at)
		else:
			_tool.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, fore.cross(global_basis.x).normalized())), right)


func _build_candle() -> void:
	if _wax == null:
		_wax = CylinderMesh.new()
		_wax.top_radius = WAX_R * 0.9
		_wax.bottom_radius = WAX_R
		_wax.height = WAX_H
		_wax.radial_segments = 10
		_wax_mat = StandardMaterial3D.new()
		_wax_mat.albedo_color = Color(0.55, 0.44, 0.28)
		_wax_mat.emission_enabled = true
		_wax_mat.emission = Color(0.5, 0.25, 0.08)
		_wax_mat.emission_energy_multiplier = 0.25
	_candle_wax = Node3D.new()
	_candle_wax.name = "CandleWax"
	add_child(_candle_wax)
	_part(_candle_wax, _wax, _wax_mat, Vector3(0.0, WAX_H * 0.5, 0.0))
	var light: OmniLight3D = OmniLight3D.new()
	light.light_color = Color(1.0, 0.55, 0.22)
	light.light_energy = 0.55
	light.omni_range = 2.6
	light.omni_attenuation = 1.5
	light.position.y = WAX_H + 0.1
	light.light_cull_mask = DreamPlace.RENDER_LAYER | DreamTown.FAR_LAYER
	var t: DreamCrowdTuning = DreamCrowdTuning.load_default()
	light.distance_fade_enabled = true
	light.distance_fade_begin = t.candle_fade_from_m
	light.distance_fade_length = t.candle_fade_m
	_candle_wax.add_child(light)


func _build_tool(act: DreamSleeperPose.Act) -> void:
	var wood: Material = load("res://assets/forged/materials/mat_timber.tres") as Material
	var iron: Material = load("res://assets/forged/materials/mat_iron.tres") as Material
	if act == DreamSleeperPose.Act.HAMMER:
		_tool = Node3D.new()
		add_child(_tool)
		_part(_tool, _box(Vector3(0.035, 0.34, 0.035)), wood, Vector3(0.0, 0.11, 0.0))
		_part(_tool, _box(Vector3(0.07, 0.08, 0.17)), iron, Vector3(0.0, 0.29, 0.0))
		_part(self, _box(Vector3(0.36, 0.55, 0.3)), wood, Vector3(-0.1, 0.27, 0.62))
		_part(self, _box(Vector3(0.4, 0.13, 0.2)), iron, Vector3(-0.06, 0.62, 0.62))
		var horn: CylinderMesh = CylinderMesh.new()
		horn.top_radius = 0.005
		horn.bottom_radius = 0.065
		horn.height = 0.26
		_part(self, horn, iron, Vector3(-0.39, 0.62, 0.62))
		(get_child(get_child_count() - 1) as Node3D).rotation.z = PI * 0.5
	elif act == DreamSleeperPose.Act.SWEEP:
		_tool = Node3D.new()
		add_child(_tool)
		_part(_tool, _box(Vector3(0.035, 1.25, 0.035)), wood, Vector3(0.0, 0.62, 0.0))
		var straw: CylinderMesh = CylinderMesh.new()
		straw.top_radius = 0.035
		straw.bottom_radius = 0.13
		straw.height = 0.34
		_part(_tool, straw, load("res://assets/forged/materials/mat_hay.tres") as Material, Vector3(0.0, 0.06, 0.0))
	elif act == DreamSleeperPose.Act.KNEAD:
		_part(self, _box(Vector3(0.85, 0.2, 0.42)), wood, Vector3(-0.1, 0.78, 0.55))
		for x: float in [-0.45, 0.25]:
			_part(self, _box(Vector3(0.07, 0.75, 0.3)), wood, Vector3(x, 0.34, 0.55))
		var dough: SphereMesh = SphereMesh.new()
		dough.radius = 0.16
		dough.height = 0.15
		_part(self, dough, load("res://assets/forged/materials/mat_plaster.tres") as Material, Vector3(-0.12, 0.9, 0.55))


func _box(size: Vector3) -> BoxMesh:
	var mesh: BoxMesh = BoxMesh.new()
	mesh.size = size
	return mesh


func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> void:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.layers = DreamPlace.RENDER_LAYER
	parent.add_child(mi)


func _build_body() -> void:
	var body: StaticBody3D = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var shape: CollisionShape3D = CollisionShape3D.new()
	if _solid == null:
		_solid = CapsuleShape3D.new()
		_solid.radius = 0.3
		_solid.height = 1.7
	shape.shape = _solid
	shape.position.y = 0.85
	body.add_child(shape)
	add_child(body)


## A film villager's body gets the sleeper's skin (eyes shut); any other keeps its own and only bows its head.
func _shut_eyes(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s: int in range(mi.mesh.get_surface_count()):
		var own: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
		if own == null or own.shader.resource_path != "res://shaders/film_skin.gdshader":
			continue
		var key: String = "%s:%d" % [body_path, s]
		if _lids.has(key):
			mi.set_surface_override_material(s, _lids[key])
			continue
		var mat: ShaderMaterial = ShaderMaterial.new()
		mat.shader = load(SHADER) as Shader
		for param: StringName in [&"albedo_tex", &"normal_tex", &"roughness_tex", &"ao_tex", &"cloth_a", &"cloth_b"]:
			var value: Variant = own.get_shader_parameter(param)
			if value != null:
				mat.set_shader_parameter(param, value)
		var albedo: Texture2D = null
		if own.get_shader_parameter(&"albedo_tex") is Texture2D:
			albedo = own.get_shader_parameter(&"albedo_tex")
		mat.set_shader_parameter(&"lid_color", _lid_color(mi.mesh, s, albedo))
		mi.set_surface_override_material(s, mat)
		_lids[key] = mat


## The skin just under an eye, read from the body's own albedo: the colour of its lids.
func _lid_color(mesh: Mesh, surface: int, albedo: Texture2D) -> Color:
	var color: Color = Color(0.45, 0.3, 0.24)
	var arrays: Array = mesh.surface_get_arrays(surface)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var eye: Vector3 = Vector3.ZERO
	var n: int = 0
	for i: int in range(verts.size()):
		if uvs[i].distance_to(EYE_UV) < 0.015 and verts[i].x > 0.0:
			eye += verts[i]
			n += 1
	var image: Image = albedo.get_image() if albedo != null else null
	if n > 0 and image != null:
		if image.is_compressed():
			image.decompress()
		var want: Vector3 = eye / n + Vector3(0.012, -0.03, 0.0)
		var best: float = INF
		for i: int in range(verts.size()):
			if uvs[i].y > 0.13 and verts[i].distance_squared_to(want) < best:
				best = verts[i].distance_squared_to(want)
				color = image.get_pixel(clampi(int(uvs[i].x * image.get_width()), 0, image.get_width() - 1),
						clampi(int(uvs[i].y * image.get_height()), 0, image.get_height() - 1))
	return color
