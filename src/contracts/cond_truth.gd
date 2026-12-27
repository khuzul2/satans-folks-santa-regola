class_name CondTruth
extends Cond
## True when the truth is found (or spoken, if spoken is set). With `any`: at least one found truth is not yet spoken.

@export var truth_id: StringName                     # empty with `any`
@export var spoken: bool = false
@export var any: bool = false
@export var among: Array[StringName] = []            # with `any`: only these count (what the talk speaks); empty = all
