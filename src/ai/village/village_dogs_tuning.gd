class_name VillageDogsTuning
extends Resource
## The village's dogs (VillageDogs). Values live in content/rules/village_dogs.tres. Metres, seconds, degrees; points are (x, z).

const PATH: String = "res://content/rules/village_dogs.tres"

@export var present: bool = true                # off: no dogs

@export_group("The dogs")
@export var scenes: Array[PackedScene] = []     # one dog of each, in the order of the homes
@export var home_doors: Array[StringName] = []
@export var home_spots: PackedVector2Array = PackedVector2Array()    # beside the door, off people's ways
@export var home_yaws_deg: PackedFloat32Array = PackedFloat32Array()

@export_group("The day")
@export var night_from_h: float = 0.0
@export var night_till_h: float = 0.0
@export var rest_s: Vector2 = Vector2.ZERO      # lying at home between two rounds
@export var sleep_after_s: float = 0.0          # lying this long it may fall asleep...
@export var sleep_chance: float = 0.0           # ...with this chance
@export var shake_chance: float = 0.0           # after getting up
@export var stops: Vector2i = Vector2i.ZERO     # of one round
@export var round_m: float = 0.0                # no stop farther from home
@export var stop_room_m: float = 0.0            # two dogs never aim at places nearer than this
@export var sniff_s: Vector2 = Vector2.ZERO
@export var sit_s: Vector2 = Vector2.ZERO
@export var look_about_s: Vector2 = Vector2.ZERO
@export var meet_m: float = 0.0
@export var meet_s: Vector2 = Vector2.ZERO
@export var meet_again_s: float = 0.0

@export_group("Going")
@export var walk_mps: float = 0.0
@export var trot_mps: float = 0.0
@export var run_mps: float = 0.0
@export var sniff_walk_mps: float = 0.0
@export var back_mps: float = 0.0
@export var walk_clip_mps: float = 0.0          # the ground speeds the clips are made for (en_dog_film.clips.json)
@export var trot_clip_mps: float = 0.0
@export var run_clip_mps: float = 0.0
@export var sniff_clip_mps: float = 0.0
@export var trot_from_mps: float = 0.0
@export var run_from_mps: float = 0.0
@export var trot_chance: float = 0.0
@export var sniff_walk_m: float = 0.0           # a leg this short may be nosed along
@export var start_s: float = 0.0                # to full speed
@export var turn_radius_m: float = 0.0
@export var turn_least_deg_s: float = 0.0
@export var spot_turn_deg_s: float = 0.0
@export var spot_turn_off_deg: float = 0.0      # standing, the way this far off: small steps on the spot first
@export var spot_clip_rate: float = 0.0

@export_group("Room")
@export var cell_m: float = 0.0
@export var clear_m: float = 0.0
@export var nose_m: float = 0.0                 # the nose this far ahead of the middle must be free too
@export var body_up_m: float = 0.0
@export var body_tall_m: float = 0.0
@export var sill_m: float = 0.0                 # no dog this near the middle of a doorway...
@export var stop_door_m: float = 0.0            # ...nor stops this near one
@export var person_m: float = 0.0               # it comes no nearer to anybody
@export var aside_person_m: float = 0.0         # standing, somebody walking this near: out of their way
@export var aside_m: float = 0.0

@export_group("The player")
@export var look_m: float = 0.0
@export var look_deg: float = 0.0
@export var look_deg_s: float = 0.0
@export var greet_m: float = 0.0
@export var greet_s: float = 0.0
@export var greet_again_s: float = 0.0

@export_group("Flight")
@export var violence_m: float = 0.0
@export var loud_m: float = 0.0                 # a noise heard this far is a shot or a cry
@export var violent_deeds: Array[StringName] = []
@export var charge_mps: float = 0.0             # the player this fast, coming at it...
@export var charge_m: float = 0.0               # ...from this near
@export var draw_m: float = 0.0                 # a weapon drawn this near
@export var flee_m: float = 0.0
@export var flee_barks: Vector2i = Vector2i.ZERO
@export var calm_s: float = 0.0

@export_group("Blood")
@export var blood_min: float = 0.0              # bloodier than this (as the villagers see it: any)
@export var stare_m: float = 0.0
@export var back_off_m: float = 0.0
@export var back_m: float = 0.0

@export_group("Night")
@export var wake_m: float = 0.0
@export var wake_sneak_m: float = 0.0
@export var lift_s: float = 0.0                 # the head comes up before the dog does
@export var growl_s: float = 0.0
@export var bout: Vector2i = Vector2i.ZERO      # barks
@export var bout_rest_s: Vector2 = Vector2.ZERO
@export var bark_stay_m: float = 0.0
@export var bark_most_s: float = 0.0
@export var wake_again_s: float = 0.0
@export var woods_every_s: Vector2 = Vector2.ZERO   # one dog of the village barks at nothing
@export var woods_barks: Vector2i = Vector2i.ZERO
@export var alarm_noise_m: float = 0.0          # 0: nobody hears the alarm (not yet decided: game-design.md says 25)

@export_group("Voice")
@export var bark_cue: StringName = &""
@export var mouth_at_s: Vector2 = Vector2.ZERO  # into the Bark clip (tools/forge/dogs/dog_clips.py)
@export var hush_far_s: float = 0.0             # the far dog of the ambience keeps still this long after a real bark
