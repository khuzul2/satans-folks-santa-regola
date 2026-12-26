class_name FlockSpecies
extends Resource
## One kind of animal of the village flock (VillageFlockTuning.species): its body, its clips and how it goes. The model and the clip
## names are data: a real goat or sheep is put in here and nowhere else. The scene's model faces -Z and holds a Skeleton3D and an
## AnimationPlayer.

@export var id: StringName = &""
@export var count: int = 0

@export_group("Body")
@export var scenes: Array[PackedScene] = []    # coats and horns; dealt out over the animals by the valley's seed (VillageFlock.coats)
@export var scale: float = 1.0
@export var yaw_offset_deg: float = 0.0        # for a model that does not face -Z
# roles: idle, graze, look, lie, lie_down, get_up, bleat, graze_walk, walk, trot, run, hit, death -> clip of the scene
@export var clips: Dictionary[StringName, StringName] = {}
@export var graze_walk_clip_mps: float = 0.14  # the ground speed each going clip is made for at `scale` (no foot slides)
@export var walk_clip_mps: float = 0.9
@export var trot_clip_mps: float = 2.0
@export var run_clip_mps: float = 4.0
@export var rise_rate_fright: float = 2.0      # how much faster a frightened one gets up
@export var lie_sink_m: float = 0.0            # how far the model is let down to lie (a model with a lying clip: 0)
@export var torso_radius: float = 0.25         # hit zones, metres
@export var torso_length: float = 0.8
@export var torso_height: float = 0.45
@export var head_radius: float = 0.14
@export var head_height: float = 0.65
@export var head_forward: float = 0.45
@export var torso_bone: StringName = &"Torso"  # the hit zones go with these bones (head down, lying)
@export var head_bone: StringName = &"Head"
@export var health: float = 40.0

@export_group("Ways")
@export var step_mps: float = 0.35
@export var walk_mps: float = 0.9
@export var run_mps: float = 3.0
@export var roam_m: float = 3.0                # grazes this far round the middle of the flock's ground
@export var climb: float = 0.0                 # how much a higher spot is preferred (goats)
@export var bunch: float = 0.0                 # 0 to 1: how much a spot near the others is preferred (sheep)
