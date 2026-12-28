class_name RumourDef
extends Resource
## One rumour (studio/talk/plan.md step 5). About the player it has deeds that start it, a weight and the name it may become;
## about a person it is told to the baker.

const PLAYER: StringName = &"player"

@export var id: StringName
@export var about: StringName = PLAYER            # PLAYER or an npc id
@export var weight: int = 0                       # which of two rumours about the player names them
@export var from: Array[StringName] = []          # deeds that start it, done before a witness
@export var tell_keys: Array[StringName] = []     # one for each stage
@export var name_key: StringName = &""            # "" = it names nobody
@export var greet_keys: Array[StringName] = []
