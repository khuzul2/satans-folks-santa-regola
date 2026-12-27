class_name SmallTalkRules
extends RefCounted
## Who says which small talk (studio/talk/plan.md "Small talk, greetings and worn things"). Pure: values in, values out.
## A child has the lines of the child's own class and no other; no grown person has those.

const KEY_PREFIX: String = "ST_"
const FOLK: StringName = &"folk"
const OLD: StringName = &"old"
const WOMAN: StringName = &"woman"
const MAN: StringName = &"man"
const WATCH: StringName = &"watch"
const SMALL: StringName = &"small"           # 3 to 6
const CHILD: StringName = &"child"           # 7 to 12
const YOUTH: StringName = &"youth"           # 13 to 16
const GROWN_CLASSES: Array[StringName] = [FOLK, OLD, WOMAN, MAN, WATCH]
const CHILD_CLASSES: Array[StringName] = [SMALL, CHILD, YOUTH]
const NPC: String = "npc_"


## The classes of a person. `stage` (&"young", &"grown", &"old") and `sex` (&"m", &"f") are those of content_src/village/people.json
## (VillageLooks); a child's class comes from the age alone. Empty: they say nothing (an infant, a child of no known age,
## somebody not human). A named person (npc_) has their own lines and no others.
static func classes_of(def: ActorDef, stage: StringName, sex: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	if def == null or def.infant or def.age_group == Enums.AgeGroup.NOT_HUMAN:
		return out
	if not CedeRules.talk_target_allowed(def):       # under 17, by the age group or by the years
		if def.age_years < VillageChildren.YOUNGEST or def.age_years >= ChildRules.ADULT_AGE:
			return out
		if def.age_years < VillageChildren.LITTLE_UNDER:
			out.append(SMALL)
		else:
			out.append(CHILD if def.age_years < VillageChildren.BIG_FROM else YOUTH)
		return out
	if String(def.id).begins_with(NPC):
		out.append(def.id)
		return out
	if def.combat_profile == VillageRules.WATCH_PROFILE:
		out.append(WATCH)
		return out
	out.append(FOLK)
	if stage == OLD:
		out.append(OLD)
	if sex == &"f":
		out.append(WOMAN)
	elif sex == &"m":
		out.append(MAN)
	return out


static func is_small_talk(text_key: StringName) -> bool:
	return String(text_key).begins_with(KEY_PREFIX)


## True when any line of this kind is meant for one of these classes, whatever its conditions.
static func has_lines(lines: Array[SmallTalkLine], classes: Array[StringName], greet: bool) -> bool:
	for line: SmallTalkLine in lines:
		if line.greet == greet and _meant_for(line, classes):
			return true
	return false


## The line to say, or null. Lines with `first` whose conditions hold go before all others. `recent`: the text keys said
## lately, oldest first, with this person's own last one at the end; they are left out while there are others (at the least
## the last). `roll`: 0 to 1. A line with conditions weighs `conditional_weight` times one without.
static func pick(lines: Array[SmallTalkLine], classes: Array[StringName], facts: TalkFacts, greet: bool,
		recent: Array[StringName], roll: float, conditional_weight: int = 3) -> SmallTalkLine:
	var open: Array[SmallTalkLine] = []
	var urgent: Array[SmallTalkLine] = []
	for line: SmallTalkLine in lines:
		if line.greet != greet or not _meant_for(line, classes) or not DialogueRules.all_hold(line.conditions, facts):
			continue
		open.append(line)
		if line.first:
			urgent.append(line)
	var pool: Array[SmallTalkLine] = urgent if not urgent.is_empty() else open
	var fresh: Array[SmallTalkLine] = _without(pool, recent)
	if fresh.is_empty() and not recent.is_empty():
		var last: Array[StringName] = [recent[recent.size() - 1]]
		fresh = _without(pool, last)
	if fresh.is_empty():
		fresh = pool
	var total: int = 0
	for line: SmallTalkLine in fresh:
		total += _weight(line, conditional_weight)
	var at: float = clampf(roll, 0.0, 1.0) * float(total)
	for line: SmallTalkLine in fresh:
		at -= float(_weight(line, conditional_weight))
		if at < 0.0:
			return line
	return null if fresh.is_empty() else fresh[fresh.size() - 1]


static func _meant_for(line: SmallTalkLine, classes: Array[StringName]) -> bool:
	return line.who.any(func(w: StringName) -> bool: return classes.has(w))


static func _without(lines: Array[SmallTalkLine], keys: Array[StringName]) -> Array[SmallTalkLine]:
	var out: Array[SmallTalkLine] = []
	for line: SmallTalkLine in lines:
		if not keys.has(line.text_key):
			out.append(line)
	return out


static func _weight(line: SmallTalkLine, conditional_weight: int) -> int:
	return 1 if line.conditions.is_empty() else maxi(conditional_weight, 1)
