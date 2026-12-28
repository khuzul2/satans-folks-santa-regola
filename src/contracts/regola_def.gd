class_name RegolaDef
extends Resource
## The words of the Regola (content/dialogue/regola.tres, built from content_src/regola.json). Id: regola.
## The keys that begin with ST_ are lines of small talk (content/dialogue/small_talk.tres) that wait for a flag.

const ID: StringName = &"regola"

@export var id: StringName
@export var callers: Array[StringName] = []       # npc ids, or a class: the first who is alive and there calls it
@export var eve_key: StringName = &""             # the innkeeper, the evening before
@export var eve_folk_key: StringName = &""        # ...or anybody grown, if he cannot
@export var none_keys: Array[StringName] = []
@export var open: Array[RegolaLine] = []
@export var hands_key: StringName = &""
@export var consent: Array[RegolaLine] = []
@export var refusal: Array[RegolaLine] = []
@export var statements: Array[RegolaStatement] = []
@export var prompt_key: StringName = &""
@export var sin_keys: Dictionary[int, StringName] = {}      # Enums.Sin -> the player's own mouth
@export var sin_reply_keys: Dictionary[int, StringName] = {}
@export var sin_standing: Dictionary[int, int] = {}         # hundredths
@export var cede_key: StringName = &""
@export var cede_reply_key: StringName = &""
@export var cede_after_key: StringName = &""
@export var silence_key: StringName = &""
@export var murmur_keys: Array[StringName] = []
@export var gone_key: StringName = &""            # greeted with once by who the player did not come to hear
@export var why_innkeeper_key: StringName = &""
@export var why_folk_key: StringName = &""
