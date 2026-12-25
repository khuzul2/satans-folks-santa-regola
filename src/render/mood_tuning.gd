class_name MoodTuning
extends Resource
## Numbers of the film look (content/light/mood_tuning.tres): the black-and-white grade that keeps blood red and fire amber
## (MoodGrade, one 3D table in the Environment's colour correction, after the tonemap) and the film texture (FilmPass).

const PATH: String = "res://content/light/mood_tuning.tres"
const STRONG_PRESET: int = 2                       # the preset the Custom sliders are measured against

@export_group("Grade")
@export var strength: float = 0.8                  # 0 = the colour picture, 1 = no colour left outside the masks
@export var grey_weights: Vector3 = Vector3(0.04, 0.56, 0.40)   # of the LINEAR colour: almost blind to red
@export var tint_day: Color = Color(0.94, 1.02, 1.00)
@export var tint_night: Color = Color(0.80, 0.98, 1.10)
@export var grey_gain_day: float = 1.0
@export var grey_gain_night: float = 1.15          # makes up what the dark corners take at night; the night stays darker than before
@export var night_pale: Vector2 = Vector2(0.16, 0.42)     # greys from here up count as pale at night ...
@export var night_pale_gain: float = 0.82                 # ... take this gain instead of the night one ...
@export var night_pale_untint: float = 0.8                # ... and lose this share of the blue
@export var dark_value: Vector2 = Vector2(0.10, 0.32)     # below the first value nothing outside the masks keeps any colour
## Blood red: hue in degrees (wraps through 0), saturation and value fading in between the two numbers.
@export var red_hue_from: float = 340.0
@export var red_hue_to: float = 6.0                 # with the soft edge 10; brown beams and brick start at 12, the blood materials lean to the cold side
@export var red_saturation: Vector2 = Vector2(0.36, 0.54)   # plan 0.50-0.68; lower so that dried blood on pale stone by day stays red
@export var red_value: Vector2 = Vector2(0.055, 0.10)    # lower and dim brown beams took red from the table's pure red texels
@export var red_deepen: float = 1.6                 # what is kept red is made this much richer, so dull blood still reads
## Fire amber.
@export var fire_hue_from: float = 14.0
@export var fire_hue_to: float = 55.0
@export var fire_saturation: Vector2 = Vector2(0.30, 0.72)   # a long ramp: a face beside a flame goes from slate to amber with no edge (MOOD-3)
@export var fire_value: Vector2 = Vector2(0.16, 0.40)        # flames and lit pools; dim brown beams and hearth bricks (value 0.06 to 0.15) go grey
@export var fire_bright_saturation: Vector2 = Vector2(0.20, 0.42)   # lit windows: without these the brightest turned white
@export var fire_bright_value: Vector2 = Vector2(0.62, 0.80)
@export var hue_soft_deg: float = 4.0              # a hue band fades out over this many degrees outside its limits
@export var table_size: int = 40                   # at 32 the dim texels were 1/32 apart and beams interpolated with pure red
@export var night_steps: int = 12                  # tables between day and night (built once)
@export var night_in_hour: float = 18.5            # the night tint comes in from here ...
@export var night_full_hour: float = 20.5
@export var day_in_hour: float = 5.0               # ... and leaves from here
@export var day_full_hour: float = 7.0

@export_group("Film texture")
# One entry per preset of Settings.film_grain: Off, Fine, Strong. Custom sliders give shares of Strong (VIS-28).
@export var grain_amplitude: PackedFloat32Array = PackedFloat32Array([0.0, 0.014, 0.030])
@export var corner_dark: PackedFloat32Array = PackedFloat32Array([0.0, 0.28, 0.50])
@export var edge_soft_px: PackedFloat32Array = PackedFloat32Array([0.0, 1.0, 2.0])      # at 720 lines
@export var glow: PackedFloat32Array = PackedFloat32Array([0.0, 0.3, 1.5])      # share of the halo screened on
@export var grain_size_px: float = 1.5             # at 1080 lines
@export var grain_fps: float = 24.0
@export var grain_floor: float = 0.3               # grain in black and white, as a share of the mid-grey grain
@export var corner_start: float = 0.35             # share of the way from the centre to a corner
@export_range(0.0, 1.0) var glow_lo: float = 0.15  # a blurred area dimmer than this gives no halo ...
@export_range(0.0, 1.0) var glow_hi: float = 0.6   # ... and from here up all of itself
@export var film_layer: int = 4                    # under the Dream (5), the wound flash (6) and the interface (10)


## The values of one preset (0 Off, 1 Fine, 2 Strong); a number outside is clamped.
func film_preset(level: int) -> FilmValues:
	var lv: int = clampi(level, 0, STRONG_PRESET)
	var v: FilmValues = FilmValues.new()
	v.grain_amp = grain_amplitude[lv]
	v.grain_px = grain_size_px
	v.corner = corner_dark[lv]
	v.soft_px = edge_soft_px[lv]
	v.glow = glow[lv]
	return v
