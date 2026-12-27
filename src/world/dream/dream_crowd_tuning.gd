class_name DreamCrowdTuning
extends Resource
## The numbers of DreamCrowd and of the sleepers' candle light: what a sleeper costs by how far off they are. Lives in
## content/rules/dream_crowd.tres. Metres.

const PATH: String = "res://content/rules/dream_crowd.tres"

@export var full_m: float = 12.0            # nearer the camera than this: clip and pose every frame
@export var near_m: float = 30.0            # nearer: `near_hz` times a second; farther: `far_hz`
@export var near_hz: float = 12.0
@export var far_hz: float = 4.0
@export var behind_dot: float = -0.2        # beyond `full_m` and this far behind the camera: not at all
@export var mirror_out_m: float = 17.0      # farther from the player than this: not in the water's mirror...
@export var mirror_in_m: float = 15.0       # ...and in it again under this
@export var candle_fade_from_m: float = 14.0    # the light of the candle in the hand fades from here...
@export var candle_fade_m: float = 4.0          # ...and over this much is gone (the flame stays)


static func load_default() -> DreamCrowdTuning:
	return load(PATH) as DreamCrowdTuning
