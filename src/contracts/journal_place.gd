class_name JournalPlace
extends Resource
## A place of the valley on the drawn map.

@export var id: StringName                             # a POI of content_src/world/pois.json
@export var name_key: StringName
@export var short_key: StringName                      # &"" = the name itself
@export var told: Array[Cond] = []                     # heard of, though not seen: any one of these holds
