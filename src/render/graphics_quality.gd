class_name GraphicsQuality
extends Node
## Puts the player's Graphics level (Settings.graphics_level, GraphicsTuning) on the game view, the renderer and the
## world's environment: at once when it enters the tree, which is before the prewarms, and on every change.

const FSR2_RENDERER: String = "forward_plus"


func _ready() -> void:
	apply()
	Settings.graphics_changed.connect(apply)


func apply() -> void:
	var t: GraphicsTuning = tuning()
	var level: int = Settings.graphics_level
	apply_viewport(get_tree().root, t, level)
	apply_server(t, level)
	for ground: ShaderMaterial in GroundMaterials.all():
		ground.set_shader_parameter(&"relief_reach", t.ground_relief_m[level])
	var controller: WorldEnvironmentController = WorldEnvironmentController.current()
	if controller != null:
		controller.quality_high = t.ssil[level]
		controller.ssr_steps = t.ssr_steps[level]


static func tuning() -> GraphicsTuning:
	return load(GraphicsTuning.PATH) as GraphicsTuning


## The level's scaling mode, or plain scaling under a renderer without FSR 2.
static func scaling_mode(t: GraphicsTuning, level: int, renderer: String) -> Viewport.Scaling3DMode:
	var mode: Viewport.Scaling3DMode = t.scaling_3d_mode[level] as Viewport.Scaling3DMode
	if mode == Viewport.SCALING_3D_MODE_FSR2 and renderer != FSR2_RENDERER:
		return Viewport.SCALING_3D_MODE_BILINEAR
	return mode


static func apply_viewport(view: Viewport, t: GraphicsTuning, level: int) -> void:
	var mode: Viewport.Scaling3DMode = scaling_mode(t, level, RenderingServer.get_current_rendering_method())
	view.use_taa = t.use_taa[level] and mode != Viewport.SCALING_3D_MODE_FSR2     # first: the two never meet
	view.scaling_3d_mode = mode
	view.scaling_3d_scale = t.scaling_3d_scale[level]
	view.fsr_sharpness = t.fsr_sharpness[level]
	view.msaa_3d = t.msaa_3d[level] as Viewport.MSAA
	view.screen_space_aa = t.screen_space_aa[level] as Viewport.ScreenSpaceAA
	view.texture_mipmap_bias = t.texture_mipmap_bias[level]
	view.positional_shadow_atlas_size = t.positional_shadow_size[level]


## What belongs to the renderer as a whole and can be changed while the game runs.
static func apply_server(t: GraphicsTuning, level: int) -> void:
	RenderingServer.directional_shadow_atlas_set_size(t.directional_shadow_size[level], t.directional_shadow_16_bits)
	RenderingServer.directional_soft_shadow_filter_set_quality(t.directional_shadow_filter[level] as RenderingServer.ShadowQuality)
	RenderingServer.positional_soft_shadow_filter_set_quality(t.positional_shadow_filter[level] as RenderingServer.ShadowQuality)
	RenderingServer.environment_set_volumetric_fog_volume_size(t.fog_volume_size[level], t.fog_volume_depth[level])


## For the prewarms' off-screen viewports: takes over every setting of `from` that a compiled pipeline depends on. FSR 2
## fails in viewports as small as theirs; TAA stands in for it, because both draw the same pass, the one with motion vectors.
static func match_view(port: SubViewport, from: Viewport) -> void:
	var fsr2: bool = from.scaling_3d_mode == Viewport.SCALING_3D_MODE_FSR2
	port.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if fsr2 else from.scaling_3d_mode
	port.scaling_3d_scale = 1.0 if fsr2 else from.scaling_3d_scale
	port.use_taa = from.use_taa or fsr2
	port.msaa_3d = from.msaa_3d
	port.screen_space_aa = from.screen_space_aa
	port.texture_mipmap_bias = from.texture_mipmap_bias
	port.use_hdr_2d = from.use_hdr_2d
	port.use_debanding = from.use_debanding
	port.positional_shadow_atlas_size = from.positional_shadow_atlas_size
