class_name JournalPerson
extends Resource
## A key person, written down once met (flag met_<name>).

@export var npc_id: StringName
@export var met_key: StringName
@export var called_key: StringName        # what the player calls them within a sentence: "the smith"
