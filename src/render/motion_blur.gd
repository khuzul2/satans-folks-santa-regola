class_name MotionBlur
extends Node
## A film camera's shutter: fast turns and fast things smear a little, outline and all, calm walking and looking stay
## sharp. The velocity copy and its tiles (MotionBlurVelocity) ride on the current camera only while the blur is allowed; the drawing is one full-screen
## pass under the film texture, so grain, dark corners and the interface stay sharp. Off on Graphics Low, with the
## setting off, while the tree is paused, over the Dream (as FilmPass is) and without the Forward+ renderer.
## The WorldEnvironmentController adds it in the running game.

const SHADER: String = "res://shaders/motion_blur.gdshader"
const GROUP: StringName = &"motion_blur"
const RENDERER: String = "forward_plus"
const LAST: int = 1000                             # process priority: after whatever moves or changes the camera

var controller: WorldEnvironmentController
var tuning: MotionBlurTuning
var material: ShaderMaterial = null
var canvas: CanvasLayer = null
var rect: ColorRect = null
var effect: MotionBlurVelocity = null              # null until first wanted, and always without a RenderingDevice
var compositor: Compositor = null
var _camera: Camera3D = null
var _frames: int = 0


func _init() -> void:
	name = "MotionBlur"
	process_mode = Node.PROCESS_MODE_ALWAYS        # to let go the moment the pause menu comes
	process_priority = LAST
	add_to_group(GROUP)


func _ready() -> void:
	if tuning == null:
		tuning = load(MotionBlurTuning.PATH) as MotionBlurTuning
	canvas = CanvasLayer.new()
	canvas.layer = tuning.layer
	add_child(canvas)
	material = ShaderMaterial.new()
	material.shader = load(SHADER) as Shader
	rect = ColorRect.new()
	rect.name = "Pass"
	rect.material = material
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.anchor_right = 1.0
	rect.anchor_bottom = 1.0
	rect.visible = false
	canvas.add_child(rect)


func _exit_tree() -> void:
	_let_go()


func _process(delta: float) -> void:
	advance(delta)


## Blur length over the frame's own motion: the same smear at any frame rate.
static func shutter_ratio(delta: float, t: MotionBlurTuning) -> float:
	return t.shutter_s / delta if delta > 0.0 else 0.0


## The smear drawn, in px, for `moved_px` of motion in one frame of `delta` seconds on a picture `width_px` wide.
## shaders/motion_blur.gdshader does the same sum.
static func length_px(moved_px: float, delta: float, width_px: float, t: MotionBlurTuning) -> float:
	var long: float = moved_px * shutter_ratio(delta, t)
	var rest: float = t.rest_share * width_px
	long *= smoothstep(rest, 2.0 * rest, long)
	var cap: float = t.cap_share * width_px
	var knee: float = t.cap_knee * cap
	if long > knee:
		long = knee + (cap - knee) * (1.0 - exp((knee - long) / maxf(cap - knee, 0.001)))
	return long if long >= t.min_px else 0.0


## The camera jumped between two frames: the two pictures have nothing to do with each other.
static func is_cut(before: Transform3D, now: Transform3D, t: MotionBlurTuning) -> bool:
	if before.origin.distance_to(now.origin) > t.cut_move_m:
		return true
	var turn: float = before.basis.get_rotation_quaternion().angle_to(now.basis.get_rotation_quaternion())
	return turn > deg_to_rad(t.cut_turn_deg)


static func supported() -> bool:
	return RenderingServer.get_current_rendering_method() == RENDERER and RenderingServer.get_rendering_device() != null


## Whether the player's settings and the moment allow a blur (the renderer apart).
func wanted() -> bool:
	if not Settings.motion_blur or not GraphicsQuality.tuning().motion_blur[Settings.graphics_level]:
		return false
	if is_inside_tree() and get_tree().paused:
		return false
	return controller == null or controller.override_depth() == 0


func advance(delta: float) -> void:
	var camera: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or not wanted() or not supported() \
			or (camera.compositor != null and camera.compositor != compositor):
		_let_go()
		return
	if camera != _camera:
		_let_go()
		_take(camera)
	_frames += 1
	rect.visible = _frames > tuning.warm_frames and effect.has_result() and delta > 0.0
	if not rect.visible:
		return
	material.set_shader_parameter(&"velocity_tex", effect.texture)
	material.set_shader_parameter(&"tiles_tex", effect.tiles)
	material.set_shader_parameter(&"tile_texels", float(effect.tile_k))
	material.set_shader_parameter(&"shutter_ratio", shutter_ratio(delta, tuning))
	material.set_shader_parameter(&"rest_share", tuning.rest_share)
	material.set_shader_parameter(&"cap_share", tuning.cap_share)
	material.set_shader_parameter(&"cap_knee", tuning.cap_knee)
	material.set_shader_parameter(&"min_px", tuning.min_px)
	material.set_shader_parameter(&"taps", tuning.taps)
	material.set_shader_parameter(&"depth_soft_m", tuning.depth_soft_m)


func _take(camera: Camera3D) -> void:
	if effect == null:
		effect = MotionBlurVelocity.new()
		effect.tuning = tuning
		compositor = Compositor.new()
		var effects: Array[CompositorEffect] = [effect]
		compositor.compositor_effects = effects
	effect.restart()
	effect.enabled = true
	camera.compositor = compositor
	_camera = camera
	_frames = 0


## Nothing of it is left on the camera: no motion vectors are asked for and nothing is drawn.
func _let_go() -> void:
	if rect != null:
		rect.visible = false
	if effect != null:
		effect.enabled = false
	if _camera != null and is_instance_valid(_camera) and _camera.compositor == compositor:
		_camera.compositor = null
	_camera = null
