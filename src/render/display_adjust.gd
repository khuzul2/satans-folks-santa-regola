class_name DisplayAdjust
extends CanvasLayer
## The player's gamma and contrast over the game's picture (shaders/display_adjust_screen.gdshader). Its layer is under
## the film texture (4), so the grain is not amplified, and under the Dream's look (5) and the interface, so the Dream is
## adjusted too and menus and text are not. Draws nothing while both settings are at 1. The pause menu adds it.

const SCREEN_SHADER: String = "res://shaders/display_adjust_screen.gdshader"
const PREVIEW_SHADER: String = "res://shaders/display_adjust_preview.gdshader"
const LAYER_PICTURE: int = 3

var material: ShaderMaterial = null
var rect: ColorRect = null


func _init() -> void:
	name = "DisplayAdjust"
	layer = LAYER_PICTURE
	process_mode = Node.PROCESS_MODE_ALWAYS        # the sliders apply from the pause menu


func _ready() -> void:
	material = new_material(SCREEN_SHADER)
	rect = ColorRect.new()
	rect.name = "Pass"
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	add_child(rect)
	apply()


func _process(_delta: float) -> void:
	apply()


## The rectangle is hidden, not the layer: a tool that hides the interface layers keeps them hidden.
func apply() -> void:
	rect.visible = not (is_equal_approx(Settings.gamma, 1.0) and is_equal_approx(Settings.contrast, 1.0))
	write(material)


static func new_material(shader_path: String) -> ShaderMaterial:
	var m: ShaderMaterial = ShaderMaterial.new()
	m.shader = load(shader_path) as Shader
	return m


static func write(m: ShaderMaterial) -> void:
	m.set_shader_parameter(&"gamma_value", Settings.gamma)
	m.set_shader_parameter(&"contrast_value", Settings.contrast)
