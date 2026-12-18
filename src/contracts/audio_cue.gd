class_name AudioCue
extends Resource
## A sound cue (architecture.md 10). Id prefix: cue_.

@export var id: StringName
@export var streams: Array[AudioStream] = []
@export var bus: StringName = &"SFX"
@export var volume_db: float = 0.0
@export var max_distance: float = 30.0
@export var pitch_variation: float = 0.05
@export var subtitle_key: StringName
