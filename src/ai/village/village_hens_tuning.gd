class_name VillageHensTuning
extends Resource
## The village's hens (VillageHens). Values live in content/rules/village_hens.tres. Metres, seconds, degrees.

const PATH: String = "res://content/rules/village_hens.tres"

@export var present: bool = true                # off: empty coops

@export_group("How many")
@export var scene: PackedScene
@export var per_coop: Vector2i = Vector2i.ZERO

@export_group("The coop")
@export var door_local: Vector2 = Vector2.ZERO  # the foot of the ramp, in the coop's frame (x, z)
@export var box_half: Vector2 = Vector2.ZERO    # no hen stands in this much of the coop's frame
@export var box_from_z: float = 0.0             # ...which reaches from here to box_half.y

@export_group("The ground")
@export var cell_m: float = 0.0                 # free ground is asked in cells this wide (FlockGround)
@export var clear_m: float = 0.0                # nothing solid this near a cell's middle
@export var body_up_m: float = 0.0              # ...about this height...
@export var body_tall_m: float = 0.0            # ...this much of it

@export_group("About the yard")
@export var range_m: Vector2 = Vector2.ZERO     # from the coop
@export var room_m: float = 0.0                 # between two hens
@export var walk_mps: float = 0.0
@export var walk_clip_mps: float = 0.0          # the ground speeds the clips are made for (en_hen_film)
@export var run_clip_mps: float = 0.0
@export var turn_deg_s: float = 0.0
@export var turn_arm_m: float = 0.0             # turning on the spot the feet step this far from the middle
@export var walk_m: Vector2 = Vector2.ZERO
@export var idle_s: Vector2 = Vector2.ZERO
@export var pecks: Vector2i = Vector2i.ZERO
@export var back_m: float = 0.0                 # the step back after a scratch
@export var sit_s: Vector2 = Vector2.ZERO
@export var sit_chance: float = 0.0
@export var preen_chance: float = 0.0
@export var scratch_chance: float = 0.0
@export var peck_chance: float = 0.0

@export_group("People")
@export var give_way_m: float = 0.0             # who walks at them within this is given way to
@export var give_way_mps: float = 0.0
@export var person_m: float = 0.0               # no hen steps nearer to anybody
@export var shy_m: float = 0.0                  # the player, or anybody running, this near: they run off
@export var running_mps: float = 0.0
@export var violence_m: float = 0.0
@export var loud_m: float = 0.0
@export var violent_deeds: Array[StringName] = []
@export var flee_mps: float = 0.0
@export var flee_m: Vector2 = Vector2.ZERO
@export var flee_most_m: float = 0.0            # from the coop
@export var flutter_s: float = 0.0
@export var calm_s: Vector2 = Vector2.ZERO      # they stand this long where they ran to

@export_group("Night")
@export var home_from_h: float = 0.0
@export var out_from_h: float = 0.0
@export var go_over_s: float = 0.0
@export var out_over_s: float = 0.0
@export var at_door_m: float = 0.0
@export var lost_s: float = 0.0                 # one who cannot find the way goes in once unseen
