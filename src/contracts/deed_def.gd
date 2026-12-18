class_name DeedDef
extends Resource
## A deed and its consequences (architecture.md 10). Id prefix: deed_.

@export var id: StringName
@export var name_key: StringName
@export var points_unseen: int = 0                   # Shadow points when nobody saw it
@export var points_seen: int = 0
@export var cap_group: StringName = &""              # deeds of one group share a cap
@export var cap: int = 0                             # total Shadow points of the group; 0 = no cap
@export var standing: int = 0                        # hundredths, applied when seen or found out
@export var repeat: Enums.DeedRepeat = Enums.DeedRepeat.ONCE
