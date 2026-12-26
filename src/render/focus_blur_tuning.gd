class_name FocusBlurTuning
extends Resource
## Numbers of the close-moment focus (content/light/focus_blur.tres): FocusRules decides, FocusBlur draws.

const PATH: String = "res://content/light/focus_blur.tres"

@export_group("Picture")
@export var amount: float = 0.07               # CameraAttributesPractical.dof_blur_amount when fully on
@export var transition_m: float = 4.0          # from sharp to fully soft, behind the focus distance
@export var ease_in_s: float = 0.6
@export var ease_out_s: float = 0.4
@export var ease_danger_s: float = 0.15
@export var pull_in_mps: float = 4.0           # the focus distance comes nearer this fast; it moves away at once

@export_group("Quiet actions")
@export var state_delay_s: float = 0.3         # an instant interaction never flickers
@export var state_focus_m: float = 2.2

@export_group("Looking at a person")
@export var person_range_m: float = 2.4        # flat distance from the eye
@export var person_keep_range_m: float = 2.7   # ...and once taken, held this far
@export var person_view_deg: float = 12.0      # off the middle of the view
@export var person_keep_view_deg: float = 17.0
@export var person_dwell_s: float = 0.6
@export var person_margin_m: float = 0.8       # sharp this far behind the person: their width, what they carry
@export var head_above_eye_m: float = 0.15

@export_group("Cost")
@export var danger_scan_s: float = 0.1
@export var person_scan_s: float = 0.2
