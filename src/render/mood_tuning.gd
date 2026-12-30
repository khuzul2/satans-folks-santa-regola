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
## Outdoors (MOOD-21): the grey takes a film tone by its brightness, and the picture's own warm, green and blue parts keep a
## share of their colour (hue held between the two degrees, saturation times gain, at most the cap).
@export_range(0.0, 1.0) var film_share: float = 0.65              # how much of all this is seen, OutdoorPaint and the green air too; 0: plain grey
@export var film_shadow: Color = Color(0.925, 1.018, 0.985)       # day: mud and shade stay slate ...
@export var film_mid: Color = Color(0.947, 1.019, 0.970)          # ... mist and walls lean to olive ...
@export var film_light: Color = Color(0.975, 1.012, 0.962)        # ... and the sky to a pale cream
@export var film_day_levels: Vector4 = Vector4(0.16, 0.36, 0.45, 0.75)   # shadow to mid, mid to light
@export var film_night_shadow: Color = Color(0.87, 0.965, 1.14)   # night: indigo in the dark ...
@export var film_night_mist: Color = Color(0.77, 1.025, 1.08)     # ... and teal where the mist is lit
@export var film_night_pale: Color = Color(0.93, 1.012, 1.03)     # linen and the whites of eyes stay hardly blue
@export var film_night_levels: Vector4 = Vector4(0.05, 0.30, 0.30, 0.40)   # dark to mist, mist to pale
@export var film_fade: Vector2 = Vector2(0.02, 0.10)              # below the first value nothing keeps a colour of its own
@export var warm_hold: Vector4 = Vector4(28.0, 56.0, 1.30, 0.165)  # hue from, hue to, gain, cap: thatch, wood, stone, soil
@export var warm_pale: Vector3 = Vector3(0.30, 0.50, 0.70)        # from the first brightness to the second it falls to this share: faces stay pale
@export var warm_untone: float = 0.7                              # a clearly warm part loses this share of the film tone, or skin turns olive
@export var green_hold: Vector4 = Vector4(84.0, 125.0, 0.70, 0.12)
@export var blue_hold: Vector4 = Vector4(212.0, 212.0, 0.30, 0.12)
@export var night_hold: Vector2 = Vector2(0.45, 0.5)              # the warm and the green share left at night
@export var table_size: int = 40                   # at 32 the dim texels were 1/32 apart and beams interpolated with pure red
@export var night_steps: int = 12                  # tables between day and night (built once)
@export var night_in_hour: float = 18.5            # the night tint comes in from here ...
@export var night_full_hour: float = 20.5
@export var day_in_hour: float = 5.0               # ... and leaves from here
@export var day_full_hour: float = 7.0

@export_group("Outdoor paint")
## Material path -> tint (x, y, z) and saturation (w) while the camera is outdoors (OutdoorPaint): the greys these were painted
## in for the rooms turn to brown wood and straw under the open sky. Indoors they wear what their .tres says.
@export var outdoor_paint: Dictionary[String, Vector4] = {
	"res://assets/forged/materials/mat_thatch.tres": Vector4(1.0, 0.90, 0.74, 1.15),
	"res://assets/forged/materials/mat_village_props.tres": Vector4(0.66, 0.575, 0.47, 1.05),
}

@export_group("Film texture")
# One entry per preset of Settings.film_grain: Off, Fine, Strong. Custom sliders give shares of Strong (VIS-28).
@export var grain_amplitude: PackedFloat32Array = PackedFloat32Array([0.0, 0.014, 0.030])
@export var corner_dark: PackedFloat32Array = PackedFloat32Array([0.0, 0.28, 0.50])
@export var edge_soft_px: PackedFloat32Array = PackedFloat32Array([0.0, 1.0, 2.0])      # at 720 lines
@export var glow: PackedFloat32Array = PackedFloat32Array([0.0, 0.3, 1.8])      # share of the halo screened on
@export var grain_size_px: float = 1.5             # at 1080 lines
@export var grain_fps: float = 24.0
@export var grain_floor: float = 0.3               # grain in black and white, as a share of the mid-grey grain
@export var corner_start: float = 0.35             # share of the way from the centre to a corner
@export_range(0.0, 1.0) var glow_lo: float = 0.4  # a blurred area dimmer than this gives no halo ...
@export_range(0.0, 1.0) var glow_hi: float = 0.9   # ... and from here up all of itself
@export var film_layer: int = 4                    # under the Dream (5), the wound flash (6) and the interface (10)

@export_group("Green air")
## MOOD-21: by day the air of the churchyard and the woods is a touch green, the square's is not.
@export var green_air: Color = Color(0.94, 1.02, 1.01)
@export var green_yard: Vector4 = Vector4(0.0, -42.0, 18.0, 30.0)    # middle x, z; all of it within, none beyond (m)
@export var green_woods: Vector3 = Vector3(95.0, 125.0, 0.6)         # from the well: none within, the full share beyond (m); the share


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
