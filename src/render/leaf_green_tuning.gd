class_name LeafGreenTuning
extends Resource
## Numbers of the green in the vegetation (content/light/leaf_green_tuning.tres, LeafGreen). The vegetation shaders take
## the leaf hue and the day weight as globals (their own green_amount says how much); the engine materials (spruces,
## their billboards, garden leaves, moss) are blended from their .tres colour to the day colour below.

const PATH: String = "res://content/light/leaf_green_tuning.tres"

@export var leaf_hue: Vector3 = Vector3(0.03, 1.0, 0.14)   # linear direction
## Hours: the green comes in from dawn_from to dawn_full and is gone again at dusk_gone. Outside: exactly none.
@export var dawn_from: float = 5.5
@export var dawn_full: float = 7.5
@export var dusk_from: float = 18.0
@export var dusk_gone: float = 19.25
@export var wet_fade: float = 0.0                 # share of the green that full wetness takes away
## Material path -> day colour (albedo_color of a BaseMaterial3D, tint of a master-material ShaderMaterial).
@export var day_colors: Dictionary = {}
## These materials also lose most of their white sheen by day: it outshone the dark leaf, so no albedo colour could be
## seen. The brighter day colour makes up the light the sheen gave.
@export var matte_materials: PackedStringArray = PackedStringArray()
@export var day_specular: float = 0.38             # metallic_specular by day (engine default 0.5)
## VIS-31: the shade of the near spruces stayed grey (ambient light on a dark leaf, under the sky's sheen). Material path
## -> emission colour by day (times the leaf texture, so it keeps the needles), and the albedo to use beneath it (lower,
## so that a sunlit crown keeps its brightness and green). Both only for materials that are also in day_colors.
@export var shade_glow: Dictionary = {}
@export var glow_albedo: Dictionary = {}
## The glow follows the weather's light: this share of the sun's factor, the rest the ambient's. A crown is partly in the
## sun and partly in the shade, and at 0.4 both keep their brightness beside the scene in rain, fog and storm.
@export var glow_sun_share: float = 0.4
## Hours: the glow is gone by glow_evening_gone. It does not dim with the sun, and the evening's exposure would blow it up.
@export var glow_evening_from: float = 16.5
@export var glow_evening_gone: float = 18.0
