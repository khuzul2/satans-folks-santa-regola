class_name ChildRules
extends RefCounted
## Who is a child and what that rules out (game-design.md 12.3; studio/village/plan-children.md). A child is anybody with
## age_group CHILD (up to 16 years). Pure; `Settings.protects` puts the player's setting into `protected`. The guard for Lust,
## temptation and Obsession is CedeRules.lust_target_allowed.

const ADULT_AGE: int = 17
const WITNESS_AGE: int = 7


static func is_child(def: ActorDef) -> bool:
	return def != null and def.age_group == Enums.AgeGroup.CHILD


## Whether nothing may hurt this one now. Never an infant; any other child unless the player's setting allows it and the
## version does not lock it off.
static func protected(def: ActorDef, setting_on: bool, locked: bool) -> bool:
	return is_child(def) and (def.infant or locked or not setting_on)


## Whether what this one sees counts, is remembered and passed on. A child whose age is not said does not.
static func counts_as_witness(def: ActorDef) -> bool:
	return not is_child(def) or (not def.infant and def.age_years >= WITNESS_AGE)


## The definition behind a person's id (without "#n"), or null.
static func def_of(id: StringName) -> ActorDef:
	var base: StringName = StringName(String(id).get_slice("#", 0))
	return Content.get_def(base) as ActorDef if Content.has_def(base) else null


## "" when age_years, infant and age_group agree.
static func age_error(def: ActorDef) -> String:
	if def.infant and not is_child(def):
		return "infant but age_group is not CHILD"
	if def.age_years > 0 and (def.age_years < ADULT_AGE) != is_child(def):
		return "age_years %d does not fit age_group" % def.age_years
	return ""
