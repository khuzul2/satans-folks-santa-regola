class_name DreamReflection
extends SubViewport
## Planar reflection for the Dream's water (PM1-D1): a second camera, the player's mirrored in the water plane,
## renders the Dream (everything but the water itself) into this viewport at reduced resolution; the water shader
## samples it. The church, the village, the candle flames and the sky are all doubled for the cost of one more cheap
## view (no volumetric fog, ambient occlusion or glow in it).

## The mirror camera draws the Dream's layers only: the water (DreamWorld.WATER_LAYER) is left out.
const CULL_MASK: int = DreamWorld.RENDER_LAYER | DreamWorld.VILLAGE_LAYER

var camera: Camera3D = null
var source: Camera3D = null
var water_y: float = 0.0
var scale_factor: float = 0.5
var enabled: bool = true


func setup(reflection_env: Environment, p_scale: float) -> void:
	name = "Reflection"
	scale_factor = p_scale
	size = Vector2i(800, 450)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	msaa_3d = Viewport.MSAA_DISABLED
	screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	positional_shadow_atlas_size = 0
	handle_input_locally = false
	gui_disable_input = true
	camera = Camera3D.new()
	camera.name = "MirrorCamera"
	camera.cull_mask = CULL_MASK
	camera.environment = reflection_env
	add_child(camera)
	camera.current = true


func _process(_delta: float) -> void:
	if source == null or not is_instance_valid(source) or not source.is_inside_tree():
		return
	var main_size: Vector2 = source.get_viewport().get_visible_rect().size
	var want: Vector2i = Vector2i(maxi(int(main_size.x * scale_factor), 64), maxi(int(main_size.y * scale_factor), 64))
	if want != size:
		size = want
	var xf: Transform3D = source.global_transform
	var pos: Vector3 = xf.origin
	pos.y = 2.0 * water_y - pos.y
	var fwd: Vector3 = -xf.basis.z
	fwd.y = -fwd.y
	var up: Vector3 = Vector3.UP if absf(fwd.y) < 0.98 else Vector3.FORWARD
	camera.fov = source.fov
	camera.keep_aspect = source.keep_aspect
	camera.near = source.near
	camera.far = minf(source.far, 400.0)
	camera.global_transform = Transform3D(Basis.looking_at(fwd, up), pos)
