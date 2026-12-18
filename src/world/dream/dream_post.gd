class_name DreamPost
extends CanvasLayer
## The Dream's screen-space look (PM1-D1): breathing warp, edge blur and fringing, ghosted lights,
## desaturation except the amber, vignette, grain (shaders/dream_post.gdshader). Dream only: the Dream owns it and
## frees it when it ends. It sits under the HUD (layer 10) and the subtitles. Reduced motion (`Settings.reduce_motion`
## if the setting exists) turns the warp and the breathing off and keeps the rest.

const SHADER: String = "res://shaders/dream_post.gdshader"
const GROUP: StringName = &"dream_post"

var material: ShaderMaterial = null
var _rect: ColorRect = null
var _fade_s: float = 3.0
var _t: float = 0.0


func _init() -> void:
	name = "DreamPost"
	layer = 5
	add_to_group(GROUP)
	material = ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	material.set_shader_parameter(&"motion", 0.0 if reduced_motion() else 1.0)
	material.set_shader_parameter(&"intensity", 0.0)
	_rect = ColorRect.new()
	_rect.name = "Pass"
	_rect.material = material
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.anchor_right = 1.0
	_rect.anchor_bottom = 1.0
	add_child(_rect)


## True when the player asked for less motion (Settings has no such field yet: read it if it appears).
static func reduced_motion() -> bool:
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var settings: Node = tree.root.get_node_or_null("Settings") if tree != null else null
	if settings != null and "reduce_motion" in settings:
		return settings.get("reduce_motion") == true
	return false


func _process(delta: float) -> void:
	_t = minf(_t + delta, _fade_s)
	var k: float = _t / _fade_s
	material.set_shader_parameter(&"intensity", k * k * (3.0 - 2.0 * k))
