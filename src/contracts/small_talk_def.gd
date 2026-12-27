class_name SmallTalkDef
extends Resource
## Every small talk line of the valley (content/dialogue/small_talk.tres, built from content_src/small_talk.json). Id: small_talk.

const ID: StringName = &"small_talk"

@export var id: StringName
@export var lines: Array[SmallTalkLine] = []
