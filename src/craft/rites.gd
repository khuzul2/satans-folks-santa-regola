class_name Rites
extends RefCounted
## Rituals in the running game (game-design.md 9.3, studio/craft/plan.md): what is known, what a finished or a spoiled one does.
## Statics over Game.state. Contract of CR-3, filled in there.

const SMALL_HOURS: StringName = &"rit_small_hours"


## Whether the player has the whole formula.
static func knows(ritual_id: StringName) -> bool:
	var def: RitualDef = Content.ritual(ritual_id)
	if def == null:
		return false
	for half: StringName in def.formula_halves:
		if not Game.state.run.formula_halves.has(half):
			return false
	return true


## Text key of why the rite cannot be begun now, empty when it can.
static func begin_refusal(_ritual_id: StringName) -> StringName:
	return &""


## The rite is finished at `at`; `house` is the chosen home (R1).
static func complete(_ritual_id: StringName, _house: StringName, _at: Vector3) -> void:
	pass


## The rite is spoiled at `at`.
static func botch(_ritual_id: StringName, _at: Vector3) -> void:
	pass


## R1: whether the household of this home (plc_home_...) sleeps under the candle now.
static func is_house_asleep(place_id: StringName) -> bool:
	var run: RunState = Game.state.run
	return place_id != &"" and run.sleeping_house == place_id and Clock.absolute_hours() < run.sleeping_until
