class_name DreamSleeper
extends Node3D
## One who sleeps in the drowned village (DreamTown): a villager's body standing ankle deep in the water with eyes
## shut, at the slow work of their day, a candle in the left hand. A look only: no brain, nothing to hit, nothing to
## kill. Used, they say their lines. Mestema sits instead, on the rim of the well, awake: eyes open, hands free, with
## clips of his own (Act.SIT). One who is dead in the waking world stands awake: no work, no candle, nothing to use.

const LIBRARY: String = "res://assets/forged/characters/humanoid_animations.res"
const SHADER: String = "res://shaders/dream_sleeper.gdshader"
const SKIN_SHADER: String = "res://shaders/film_skin.gdshader"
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

static var _lids: Dictionary[String, ShaderMaterial] = {}      # one skin with shut eyes for all in one look
static var _lid_colors: Dictionary[String, Color] = {}         # by body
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
# set before `build`, where the Shadow changes them (DreamTownShadow)
var eyes_open: bool = false
var bare_handed: bool = false            # no work in the hands: the right arm hangs
var follows: bool = true                 # the head turns after the visitor
var cloth: Color = Color(0.0, 0.0, 0.0, 0.0)      # a dye of its own for the clothes; no alpha: none
var opening: Array[StringName] = []      # said before the own lines
var _clips: AnimationPlayer = null
var _candle_wax: Node3D = null
var _tools: DreamSleeperTools = null
var _candles: DreamCandles = null


func build(p_id: StringName, p_actor: StringName, wear: VillageLooks.Look, act: DreamSleeperPose.Act, p_lines: int,
		prompt: StringName, p_awake: bool = false) -> void:
	awake = p_awake
	if awake:
		notice_m = DreamTown.LOOK_M
	var seated: bool = act == DreamSleeperPose.Act.SIT and not awake
	id = p_id
	actor_id = p_actor
	lines = p_lines
	name = String(p_actor)
	body_path = BODY_DIR % [wear.body, wear.body]
	var model: Node3D = (load(body_path) as PackedScene).instantiate() as Node3D
	add_child(model)
	VillageLooks.dye(model, wear.material())
	if cloth.a > 0.0:
		_dye_cloth(model)
	for found: Node in model.find_children("*", "Skeleton3D", true, false):
		skeleton = found as Skeleton3D
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		mi.layers = DreamPlace.RENDER_LAYER
		if not seated and not awake and not eyes_open:
			_shut_eyes(mi, wear.key() if cloth.a <= 0.0 else StringName("%s%s" % [wear.key(), cloth.to_html()]))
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
	pose.bare = bare_handed
	pose.time = float(absi(hash(p_actor)) % 100) / 17.0
	skeleton.add_child(pose)
	pose.modification_processed.connect(_hold)      # the hands are only there while the modifiers run
	SkirtBend.mount(self, model)
	ClothSway.mount(self, model)
	BodyDistance.mount(self, model)
	if not seated and not awake:
		_build_candle()
	_tools = DreamSleeperTools.equip(self)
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
	return opening + DreamSpeech.line_keys(id, lines)


## The head follows `player_at` when near or looked at; `looked` is whether the player is looking.
func watch(player_at: Vector3, looked: bool, delta: float) -> void:
	if not follows:
		return
	var to: Vector3 = to_local(player_at)
	var near: bool = Vector2(to.x, to.z).length() < notice_m or looked
	var most: float = DreamSleeperPose.turn_max(pose.act)
	var want: float = clampf(atan2(to.x, to.z), -most, most) if near else 0.0
	pose.turn = move_toward(pose.turn, want, delta * TURN_PER_S)
	pose.lift = move_toward(pose.lift, 1.0 if near else 0.0, delta * TURN_PER_S)


## Mestema's hands go with his words (DreamMestemaTalk).
func set_talking(value: bool) -> void:
	var want: StringName = SEATED_TALK if value else SEATED_IDLE
	if pose.act == DreamSleeperPose.Act.SIT and _clips.current_animation != want:
		_clips.play(want, SEATED_BLEND_S)


## The work goes on by `delta`. Clip and modifiers always together, or the bare idle pose would show.
func advance(delta: float, calm: float, candles: DreamCandles) -> void:
	_candles = candles
	pose.time += delta * calm
	if _clips.active:              # a work that poses the whole body has put the clip away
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
	_tools.follow()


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
	_candle_wax.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF     # it goes with the pose, not with the ticks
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


func _dye_cloth(model: Node3D) -> void:
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		var own: ShaderMaterial = mi.get_active_material(0) as ShaderMaterial if mi.mesh != null else null
		if own == null:
			continue
		var mat: ShaderMaterial = own.duplicate() as ShaderMaterial
		mat.set_shader_parameter(&"cloth_a", cloth)
		mat.set_shader_parameter(&"cloth_b", cloth)
		mi.set_surface_override_material(0, mat)


## A film villager's body gets the sleeper's skin (eyes shut); any other keeps its own and only bows its head.
func _shut_eyes(mi: MeshInstance3D, look: StringName) -> void:
	if mi.mesh == null:
		return
	for s: int in range(mi.mesh.get_surface_count()):
		var own: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
		if own == null or own.shader.resource_path != SKIN_SHADER:
			continue
		var key: String = "%s:%d" % [look, s]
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


## The colour of a body's lids: from the table (DreamLidColors), or for a body not in it read here and now.
func _lid_color(mesh: Mesh, surface: int, albedo: Texture2D) -> Color:
	if _lid_colors.has(body_path):
		return _lid_colors[body_path]
	var table: DreamLidColors = load(DreamLidColors.PATH) as DreamLidColors \
			if ResourceLoader.exists(DreamLidColors.PATH) else null
	var body: StringName = StringName(body_path.get_file().get_basename())
	var color: Color = table.colors[body] if table != null and table.colors.has(body) \
			else read_lid_color(mesh, surface, albedo)
	_lid_colors[body_path] = color
	return color


## The lid colour of a body as `_shut_eyes` would read it, from its model; no alpha: it has no film skin to shut.
static func body_lid_color(body: StringName) -> Color:
	var model: Node = (load(BODY_DIR % [body, body]) as PackedScene).instantiate()
	var color: Color = Color(0.0, 0.0, 0.0, 0.0)
	for found: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = found as MeshInstance3D
		for s: int in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var own: ShaderMaterial = mi.get_active_material(s) as ShaderMaterial
			if color.a <= 0.0 and own != null and own.shader.resource_path == SKIN_SHADER:
				var albedo: Texture2D = null
				if own.get_shader_parameter(&"albedo_tex") is Texture2D:
					albedo = own.get_shader_parameter(&"albedo_tex")
				color = read_lid_color(mi.mesh, s, albedo)
	model.free()
	return color


## The skin just under an eye, read from the body's own albedo.
static func read_lid_color(mesh: Mesh, surface: int, albedo: Texture2D) -> Color:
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
