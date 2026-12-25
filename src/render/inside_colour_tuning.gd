class_name InsideColourTuning
extends Resource
## MOOD-16: the colour rules inside a building (content/light/inside_colours.tres). By day the window's light stays cold
## and things keep a muted colour of their own; by night all the flame reaches is amber and the shadows tend toward blue.
## Outside is MoodGrade's.
## Hues in degrees, saturations of the final sRGB picture.

const PATH: String = "res://content/light/inside_colours.tres"

@export_group("Table")
## Entries a side of the fully indoor tables (the outside ones and the door's blends have MoodTuning.table_size). At 40 the
## green of dim candle-lit plaster fell between pure red and the next entry, and the read took 60 % red (MOOD-18).
@export var table_size: int = 64

@export_group("Door")
@export var before_m: float = 0.0          # the weight starts this far outside the inner face of the walls: a step before a door is outdoors ...
@export var depth_m: float = 0.3           # ... and is whole this much farther in, the player's radius: indoors every place weighs 1
@export var blend_s: float = 0.5

@export_group("Day")
## Three points over the picture's value: the shadows, the middle tones, the window's own light.
@export var day_values: Vector3 = Vector3(0.05, 0.32, 0.75)
@export var day_hues: Vector3 = Vector3(165.0, 150.0, 205.0)
@export var day_saturations: Vector3 = Vector3(0.24, 0.05, 0.07)
@export var day_own: Vector2 = Vector2(0.35, 0.80)   # share of a thing's own colour kept in the shadows and in the middle tones
@export var day_own_fade: Vector2 = Vector2(0.55, 0.90)   # ... and lost again towards the light at the window
## Warm colours by day (straw, wood, skin, what the fire reaches): hue held, saturation capped. The ramp starts above
## blood's hues (MoodTuning.red_hue_to and its soft edge end at 10), so blood stays the only red.
@export var day_warm_in: Vector2 = Vector2(10.0, 15.0)
@export var day_warm_out: Vector2 = Vector2(55.0, 70.0)  # above the first of these the hold fades out: olive and green are left alone
@export var day_warm_hold: Vector2 = Vector2(26.0, 35.0)
@export var day_warm_sat_cap: float = 0.55
@export var day_flame_value: Vector2 = Vector2(0.70, 0.90)   # warm, saturated and this bright is a flame, not a lit surface
## A fire colour this saturated after the outside grade is fire's own light and keeps the outside colour (ramp from, to) ...
@export var day_fire_saturation: Vector2 = Vector2(0.50, 0.70)
## Its own fade-in over hue: on the fire colour's edge alone (hue 10 to 14) the takeover stepped more than the outdoor grade.
@export var day_fire_hue_in: Vector2 = Vector2(12.0, 18.0)
@export var day_fire_hue_fade: Vector2 = Vector2(40.0, 55.0)  # ... unless it is this yellow

@export_group("Night")
@export var night_hues: Vector2 = Vector2(27.0, 35.0)        # warm sources are held to these; the rest takes their middle
@export var night_values: Vector3 = Vector3(0.05, 0.30, 0.80)
@export var night_saturations: Vector3 = Vector3(0.60, 0.70, 0.55)
@export var night_bright_keep: Vector2 = Vector2(0.62, 0.82)  # flames and what stands right beside them stay as they are
@export var night_keep_saturation: Vector2 = Vector2(0.82, 0.90)   # amber up to the first stays as it is
## A source counts as warm (and keeps its hue inside `night_hues`) over these hues, from this saturation.
@export var warm_hues: Vector2 = Vector2(340.0, 60.0)
@export var warm_saturation: Vector2 = Vector2(0.10, 0.25)
## What is bright keeps its colour only as a flame (saturated, up to this hue) or as cold light (this pale, or `moon_hues`).
@export var flame_hue_to: float = 55.0
@export var flame_saturation: Vector2 = Vector2(0.45, 0.70)
@export var cold_saturation: Vector2 = Vector2(0.03, 0.10)
@export var night_fire_ramp: float = 0.20                     # fire keeps its outdoor colour: the ramp under the amber's saturation
@export var night_level: float = 0.98                         # of the outside night's brightness: never brighter
@export var moon_hues: Vector2 = Vector2(150.0, 260.0)        # cold light from outside ...
@export var moon_values: Vector2 = Vector2(0.24, 0.40)        # ... stays cold from here up
## The shadows: what the flame hardly reaches tends toward this cool colour, at the same brightness.
@export var shadow_hue: float = 215.0
@export var shadow_saturation: float = 0.28
@export var shadow_values: Vector2 = Vector2(0.04, 0.42)      # of the picture: wholly up to the first, gone at the second
## A red-to-yellow colour saturated past this ramp is the glow beside coals and flames and stays warm; paler is a surface.
@export var shadow_fire_saturation: Vector2 = Vector2(0.62, 0.78)
