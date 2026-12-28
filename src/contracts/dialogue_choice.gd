class_name DialogueChoice
extends Resource
## One choice in a dialogue node.

@export var text_key: StringName
@export var next_id: StringName = &""                # empty ends the conversation
@export var conditions: Array[Cond] = []
@export var effects: Array[Eff] = []
@export var cede_sin: int = -1                       # Enums.Sin that can force this choice; -1 = none
@export var whisper_key: StringName = &""             # Satan's line beside the red prompt
@export var buys: bool = false                        # a forced choice that buys what was too dear, at the forced price
@export var by_sin: Dictionary[int, StringName] = {}       # Enums.Sin -> how that sin words this answer
@export var by_sin_next: Dictionary[int, StringName] = {}  # Enums.Sin -> where that wording leads instead of next_id
