class_name JournalLead
extends Resource
## A line of "What next" or of the notes, written while its conditions hold.

@export var id: StringName
@export var needs_elder: bool = false                  # at least one of those a Truth may be spoken to lives
@export var conditions: Array[Cond] = []
@export var say_key: StringName
