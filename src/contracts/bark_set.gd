class_name BarkSet
extends Resource
## A set of voice lines (architecture.md 10). Id prefix: brk_.

@export var id: StringName
@export var streams: Array[AudioStream] = []
@export var volume_db: float = 0.0
@export var max_distance: float = 20.0
@export var weight: float = 1.0                      # chance weight against other sets
@export var subtitle_key: StringName
