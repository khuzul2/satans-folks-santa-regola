class_name GraphicsTuning
extends Resource
## What each Graphics level sets (content/light/graphics_tuning.tres), one entry per level: 0 Low, 1 High, 2 Cinematic.
## High's shadow and fog numbers are the project's own (project.godot and the engine defaults).

const PATH: String = "res://content/light/graphics_tuning.tres"

@export_group("Picture")
@export var scaling_3d_mode: PackedInt32Array              # Viewport.Scaling3DMode
@export var scaling_3d_scale: PackedFloat32Array           # share of the window's width; FSR 2 at 1 only smooths the edges
@export var fsr_sharpness: PackedFloat32Array              # 0 sharpest, 2 softest
@export var use_taa: Array[bool] = []                      # never beside FSR 2, which smooths over time itself
@export var msaa_3d: PackedInt32Array                      # Viewport.MSAA
@export var screen_space_aa: PackedInt32Array              # Viewport.ScreenSpaceAA
@export var texture_mipmap_bias: PackedFloat32Array        # on top of the one the engine adds when it upscales

@export_group("Effects")
@export var ssil: Array[bool] = []                         # WorldEnvironmentController.quality_high
@export var ssr_steps: PackedInt32Array                    # screen-space reflections, 0 off (WorldEnvironmentController.ssr_steps)
@export var directional_shadow_size: PackedInt32Array
@export var directional_shadow_16_bits: bool = true
@export var positional_shadow_size: PackedInt32Array
@export var directional_shadow_filter: PackedInt32Array    # RenderingServer.ShadowQuality
@export var positional_shadow_filter: PackedInt32Array
@export var fog_volume_size: PackedInt32Array
@export var fog_volume_depth: PackedInt32Array
@export var focus_blur: Array[bool] = []                   # the close-moment focus (FocusBlur)
@export var motion_blur: Array[bool] = []                  # the shutter's smear (MotionBlur), if Settings.motion_blur too
@export var lamp_shadows: PackedInt32Array                 # lamps that cast shadows at once (LampRegistry)
@export var tree_range: PackedFloat32Array                 # factor on the trees' level distances, not the billboard's far end (VegetationField)
@export var litter_reach_m: PackedFloat32Array             # how far stones, straw and twigs lie on the ground (GroundLitter)
@export var forest_reach_m: PackedFloat32Array             # the same for the forest's floor: roots, leaves, boughs, brushwood (ForestFloor)
@export var litter_shadows: Array[bool] = []               # and whether the solid ones cast shadows
@export var ground_relief_m: PackedFloat32Array            # how far mud and paving show real depth (master_world's relief_reach), 0 off

@export_group("The Dream")
@export var dream_mirror_scale: PackedFloat32Array         # the water's mirror, as a share of the window's width
@export var dream_moon_shadow: Array[bool] = []            # the moon behind the altar casts shadows: the shafts
@export var dream_mist: Array[bool] = []                   # the volumetric mist inside the church
@export var dream_ssao: Array[bool] = []
