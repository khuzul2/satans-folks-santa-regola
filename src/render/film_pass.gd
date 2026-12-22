class_name FilmPass
extends CanvasLayer
## Film texture (MOOD-4, shaders/film.gdshader): moving grey grain, dark corners, soft edges and a faint glow, one
## full-screen pass under the Dream's look, the wound flash and the interface. The WorldEnvironmentController adds it in the
## running game. Settings.film_grain picks Off, Fine or Strong. The grain changes MoodTuning.grain_fps times a second of
## game time whatever the frame rate, and stands still while the tree is paused. Ire's red edge takes the place of the dark
## corners while it is up. Off while an environment override (the Dream) is shown: the Dream keeps its own look.

const SHADER: String = "res://shaders/film.gdshader"
const GROUP: StringName = &"film_pass"
const NOISE_SIZE: int = 256                        # shaders/film.gdshader reads it by this size
const NOISE_SEED: int = 1924

var controller: WorldEnvironmentController
var tuning: MoodTuning
var material: ShaderMaterial = null
var rect: ColorRect = null
var _clock_s: float = 0.0


func _init() -> void:
	name = "FilmPass"
	process_mode = Node.PROCESS_MODE_ALWAYS        # the setting applies from the pause menu; the grain checks `paused` itself
	add_to_group(GROUP)


func _ready() -> void:
	if tuning == null:
		tuning = load(MoodTuning.PATH) as MoodTuning
	layer = tuning.film_layer
	material = ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	material.set_shader_parameter(&"noise_tex", noise_texture())
	rect = ColorRect.new()
	rect.name = "Pass"
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	add_child(rect)
	advance(0.0, false)


func _process(delta: float) -> void:
	advance(delta, get_tree().paused)


## The grain's random values: one byte a cell, the same every run.
static func noise_texture() -> ImageTexture:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = NOISE_SEED
	var bytes: PackedByteArray = PackedByteArray()
	bytes.resize(NOISE_SIZE * NOISE_SIZE)
	for i: int in range(bytes.size()):
		bytes[i] = rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(NOISE_SIZE, NOISE_SIZE, false, Image.FORMAT_R8, bytes))


## Settings.film_grain (0 Off, 1 Fine, 2 Strong).
func level() -> int:
	return clampi(Settings.film_grain, 0, tuning.grain_amplitude.size() - 1)


## The number of the grain picture now shown.
func grain_frame() -> int:
	return floori(_clock_s * tuning.grain_fps + 0.0001)


## 0-1: how much of the dark corners is left (Ire's red edge replaces them; they never add up).
func corner_share() -> float:
	if not is_inside_tree():
		return 1.0
	for n: Node in get_tree().get_nodes_in_group(IreVignette.GROUP):
		var ire: IreVignette = n as IreVignette
		if ire != null and ire.red_showing() and ire.is_visible_in_tree():
			return 1.0 - clampf(ire.modulate.a / IreVignette.MAX_ALPHA, 0.0, 1.0)
	return 1.0


func advance(delta: float, paused: bool) -> void:
	if not paused:
		_clock_s += delta
	var lv: int = level()
	visible = lv > 0 and (controller == null or controller.override_depth() == 0)
	if not visible:
		return
	material.set_shader_parameter(&"grain_amp", tuning.grain_amplitude[lv])
	material.set_shader_parameter(&"grain_px", tuning.grain_size_px)
	material.set_shader_parameter(&"grain_floor", tuning.grain_floor)
	material.set_shader_parameter(&"grain_frame", grain_frame() % 4096)
	material.set_shader_parameter(&"corner", tuning.corner_dark[lv] * corner_share())
	material.set_shader_parameter(&"corner_start", tuning.corner_start)
	material.set_shader_parameter(&"soft_px", tuning.edge_soft_px[lv])
	material.set_shader_parameter(&"glow", tuning.glow[lv])
	material.set_shader_parameter(&"glow_threshold", tuning.glow_threshold)
