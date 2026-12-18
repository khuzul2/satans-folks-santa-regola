class_name CedeResult
extends RefCounted
## The outcome of a Cede attempt (architecture.md 5.4).

var ok: bool = false
var refusal: Enums.CedeRefusal = Enums.CedeRefusal.NONE
var new_value: int = 0
var at_brink: bool = false
var surrendered: bool = false
var effect_id: StringName = &""   # for example &"ire_surge"
var duration_s: float = 0.0
