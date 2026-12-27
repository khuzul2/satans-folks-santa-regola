class_name VoiceDef
extends Resource
## Every sentence that comes through a mouth (content/dialogue/voice.tres, built from content_src/voice.json). Id: voice.

const ID: StringName = &"voice"

@export var id: StringName
@export var lines: Array[VoiceMouthLine] = []
