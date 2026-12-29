class_name MotionBlurTuning
extends Resource
## Numbers of the motion blur (content/light/motion_blur.tres): MotionBlur decides, shaders/motion_blur.gdshader draws.

const PATH: String = "res://content/light/motion_blur.tres"

@export_group("Picture")
@export var shutter_s: float = 0.0208333          # 1/48: 24 pictures a second through a 180 degree shutter
@export var rest_share: float = 0.004             # a smear shorter than this share of the width stays sharp (calm walking and looking)
@export var cap_share: float = 0.02               # the longest smear, share of the picture's width
@export var cap_knee: float = 0.6                 # share of the cap from which the length bends towards it
@export var min_px: float = 1.0                   # shorter than this: not drawn
@export var taps: int = 8
@export var depth_soft_m: float = 0.1             # over this much depth a tap passes from "in front" to "behind"
@export var layer: int = 2                        # under gamma (3), the film texture (4) and the interface

@export_group("No blur")
@export var warm_frames: int = 3                  # after the start, a cut or another camera
@export var cut_move_m: float = 2.0               # within one frame
@export var cut_turn_deg: float = 40.0
