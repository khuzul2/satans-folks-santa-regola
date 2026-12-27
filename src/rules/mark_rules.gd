class_name MarkRules
extends RefCounted
## Satanic Traits ("marks", game-design.md 5): stages and their modifiers. Pure.


## Value of one modifier key for a mark at `stage`: the highest stage up to it that names the key.
## 1.0 when none does.
static func stage_value(def: MarkDef, stage: int, key: StringName) -> float:
	var best_stage: int = 0
	var value: float = 1.0
	for st: MarkStage in def.stages:
		if st.stage <= stage and st.stage > best_stage and st.modifiers.has(key):
			best_stage = st.stage
			value = st.modifiers[key]
	return value


## Product over all marks that the player has. `defs` maps mark id to its definition.
static func product(marks: Dictionary[StringName, int], defs: Dictionary[StringName, MarkDef], key: StringName) -> float:
	var out: float = 1.0
	for id: StringName in marks:
		if defs.has(id):
			out *= stage_value(defs[id], marks[id], key)
	return out


static func max_stage(def: MarkDef) -> int:
	var top: int = 0
	for st: MarkStage in def.stages:
		top = maxi(top, st.stage)
	return top


## Mark of a sin, from the list of definitions. Null when there is none.
static func mark_of_sin(sin_id: Enums.Sin, defs: Dictionary[StringName, MarkDef]) -> MarkDef:
	var ids: Array[StringName] = defs.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))      # by name: StringName's own order is where it happens to lie in memory
	for id: StringName in ids:
		if defs[id].sin_id == sin_id:
			return defs[id]
	return null


## "A random trait you lack" (GD 5). Returns {id, stage}: a lacking mark at stage 1 chosen by `pick`;
## when all are held, the one still at stage 1 deepens to 2; when none, id is &"".
static func random_grant(marks: Dictionary[StringName, int], defs: Dictionary[StringName, MarkDef], pick: int) -> Dictionary:
	var ids: Array[StringName] = defs.keys()
	ids.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))      # by name: StringName's own order is where it happens to lie in memory
	var lacking: Array[StringName] = []
	for id: StringName in ids:
		if not marks.has(id):
			lacking.append(id)
	if not lacking.is_empty():
		return {"id": lacking[posmod(pick, lacking.size())], "stage": 1}
	var shallow: Array[StringName] = []
	for id: StringName in ids:
		if marks[id] < max_stage(defs[id]):
			shallow.append(id)
	if shallow.is_empty():
		return {"id": &"", "stage": 0}
	var chosen: StringName = shallow[posmod(pick, shallow.size())]
	return {"id": chosen, "stage": marks[chosen] + 1}
