class_name MoodTuning
extends Resource
## Numbers of the film look (content/light/mood_tuning.tres): the black-and-white grade that keeps blood red and fire amber
## (MoodGrade, one 3D table in the Environment's colour correction, after the tonemap) and the film texture (FilmPass).

const PATH: String = "res://content/light/mood_tuning.tres"

@export_group("Grade")
@export var strength: float = 0.8                  # 0 = the colour picture, 1 = no colour left outside the masks
@export var grey_weights: Vector3 = Vector3(0.04, 0.56, 0.40)   # of the LINEAR colour: almost blind to red
@export var tint_day: Color = Color(0.94, 1.02, 1.00)
@export var tint_night: Color = Color(0.80, 0.98, 1.10)
@export var grey_gain_day: float = 1.0
@export var grey_gain_night: float = 1.15          # makes up what the dark corners take at night; the night stays darker than before
## Blood red: hue in degrees (wraps through 0), saturation and value fading in between the two numbers.
@export var red_hue_from: float = 340.0
@export var red_hue_to: float = 10.0                # 17 let reddish wood in
@export var red_saturation: Vector2 = Vector2(0.18, 0.34)   # blood on cobbles under a grey sky is only 0.26 to 0.39 saturated
@export var red_value: Vector2 = Vector2(0.03, 0.09)
@export var red_deepen: float = 1.6                 # what is kept red is made this much richer, so dull blood still reads
## Fire amber.
@export var fire_hue_from: float = 14.0
@export var fire_hue_to: float = 55.0
@export var fire_saturation: Vector2 = Vector2(0.40, 0.68)   # above skin and most wood
@export var fire_value: Vector2 = Vector2(0.10, 0.42)        # flames and lit pools: with 0.05-0.20 the whole dusk stayed brown
@export var fire_bright_saturation: Vector2 = Vector2(0.34, 0.46)   # lit windows: without these the brightest turned white
@export var fire_bright_value: Vector2 = Vector2(0.62, 0.80)
@export var hue_soft_deg: float = 4.0              # a hue band fades out over this many degrees outside its limits
@export var table_size: int = 32                   # texels per axis of the colour table (48 took three times as long to build)
@export var night_steps: int = 12                  # tables between day and night (built once)
@export var night_in_hour: float = 18.5            # the night tint comes in from here ...
@export var night_full_hour: float = 20.5
@export var day_in_hour: float = 5.0               # ... and leaves from here
@export var day_full_hour: float = 7.0

@export_group("Film texture")
# One entry per setting of Settings.film_grain: Off, Fine, Strong.
@export var grain_amplitude: PackedFloat32Array = PackedFloat32Array([0.0, 0.014, 0.030])
@export var corner_dark: PackedFloat32Array = PackedFloat32Array([0.0, 0.28, 0.50])
@export var edge_soft_px: PackedFloat32Array = PackedFloat32Array([0.0, 1.0, 2.0])      # at 720 lines
@export var glow: PackedFloat32Array = PackedFloat32Array([0.0, 0.05, 0.12])
@export var grain_size_px: float = 1.5             # at 1080 lines
@export var grain_fps: float = 24.0
@export var grain_floor: float = 0.3               # grain in black and white, as a share of the mid-grey grain
@export var corner_start: float = 0.35             # share of the way from the centre to a corner
@export var glow_threshold: float = 0.55
@export var film_layer: int = 4                    # under the Dream (5), the wound flash (6) and the interface (10)
