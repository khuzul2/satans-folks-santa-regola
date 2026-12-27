class_name DreamPlace
extends Node3D
## What every place of the Dream does to the game while the player is in it, and undoes when they leave: the Dream's
## Environment pushed over the world's (WorldEnvironmentController), the post-process (DreamPost), the water's mirror
## (DreamReflection), slower steps, the world's sun and moon kept off the Dream's layers, the overworld hidden, and the
## subtitle that Satan's and the sleepers' lines are said on (DreamSpeech). DreamWorld (the church) and DreamTown (the
## drowned village) are built on it.

## All the Dream's meshes sit on this render layer (20); the world's sun and moon do not light it.
const RENDER_LAYER: int = 1 << 19
## The water is on its own render layer (19) so the mirror camera can leave it out.
const WATER_LAYER: int = 1 << 18
## The village overhead is on its own layer (18), which the Dream's moon does not light.
const VILLAGE_LAYER: int = 1 << 17
## Subtitle size in the 1920x1080 reference (about 33 px at 900p; the theme's body text is 22 px at 900p).
const SUBTITLE_SIZE: int = 40
## With reduced motion everything that moves by itself goes at this share of its pace.
const CALM: float = 0.3
## Footstep cadence and sway while dreaming: slower and heavier.
## (a longer stride is a slower cadence; the head motion itself is left as the walk-camera task made it)
const DREAM_STRIDE_MUL: float = 1.6

var player: Player = null
var subtitle: Label
var speech: DreamSpeech = null
var water: DreamWater = null
var water_material: ShaderMaterial = null
var post: DreamPost = null
var reflection: DreamReflection = null
var dream_environment: Environment = null

var _saved_scripted: bool = false
var _saved_masks: Dictionary[DirectionalLight3D, int] = {}
var _hidden_world: Node3D = null
var _calm: float = 1.0
var _env_pushed: bool = false
var _saved_tuning: PlayerTuning = null
var _whisper_t: float = 0.0


func _exit_tree() -> void:
	_end_look()
	_restore_lights()
	_show_world()


func _process(delta: float) -> void:
	# the whisper: a slow shimmer on the subtitle while it is up
	if subtitle != null and subtitle.modulate.a > 0.0:
		_whisper_t += delta
		subtitle.self_modulate.a = 0.86 + 0.14 * sin(_whisper_t * 1.7) * sin(_whisper_t * 0.63 + 1.0)


## The layers the world's sun and moon are taken off while the place is up.
func _dream_layers() -> int:
	return RENDER_LAYER | VILLAGE_LAYER


## What a place lights or starts with the look, and takes away with it.
func _look_began() -> void:
	pass


func _look_ended() -> void:
	pass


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
	if reflection != null:
		reflection.source = player.camera
		reflection.water_y = global_position.y
	_calm = CALM if DreamPost.reduced_motion() else 1.0
	water.set_calm(_calm)
	_look_began()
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
	_look_ended()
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
	for world_light: DirectionalLight3D in [ctrl.sun, ctrl.moon]:
		if world_light != null and not _saved_masks.has(world_light):
			_saved_masks[world_light] = world_light.light_cull_mask
			world_light.light_cull_mask = world_light.light_cull_mask & ~_dream_layers()


func _restore_lights() -> void:
	for world_light: DirectionalLight3D in _saved_masks:
		if is_instance_valid(world_light):
			world_light.light_cull_mask = _saved_masks[world_light]
	_saved_masks.clear()


## The subtitle and the voice that says lines on it.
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
