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
@export var dusk_from: float = 18.25
@export var dusk_gone: float = 19.5
@export var wet_fade: float = 0.15                 # share of the green that full wetness takes away
## Material path -> day colour (albedo_color of a BaseMaterial3D, tint of a master-material ShaderMaterial).
@export var day_colors: Dictionary = {}
## These materials also lose most of their white sheen by day: it outshone the dark leaf, so no albedo colour could be
## seen. The brighter day colour makes up the light the sheen gave.
@export var matte_materials: PackedStringArray = PackedStringArray()
@export var day_specular: float = 0.41             # metallic_specular by day (engine default 0.5)
