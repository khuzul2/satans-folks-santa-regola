class_name RumoursDef
extends Resource
## Every rumour there can be (content/dialogue/rumours.tres, built from content_src/rumours.json). Id: rumours.

const ID: StringName = &"rumours"

@export var id: StringName
@export var rumours: Array[RumourDef] = []
