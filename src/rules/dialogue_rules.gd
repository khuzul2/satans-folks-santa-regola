class_name DialogueRules
extends RefCounted
## What of a conversation is said and offered (architecture.md 10, studio/talk/plan.md). Pure: values in, values out.
## A node without a text is a fork: its choices are branches without a text, the first whose conditions hold is taken.

const ENOUGH_SUFFIX: String = "__ENOUGH"     # two underscores: no node's key can be the same
const SHUT_SUFFIX: String = "__SHUT"
const LAST_MARK: String = "_LAST_"
const SIN_SUFFIXES: Array[String] = ["_IRE", "_LUST", "_AVARICE", "_PRIDE"]     # order of Enums.Sin
const BELL_EPSILON_H: float = 0.001          # a bell that rings this very moment is not the next one


static func holds(cond: Cond, facts: TalkFacts) -> bool:
	return _raw(cond, facts) != cond.negate


static func _raw(cond: Cond, f: TalkFacts) -> bool:
	if cond is CondFlag:
		var flag: CondFlag = cond as CondFlag
		return f.flags.get(flag.flag, 0) >= flag.min_value
	if cond is CondItem:
		var item: CondItem = cond as CondItem
		return f.items.get(item.item_id, 0) >= item.count
	if cond is CondStatus:
		var status: CondStatus = cond as CondStatus
		return f.status >= status.min_status and f.status <= status.max_status
	if cond is CondShadow:
		var shadow: CondShadow = cond as CondShadow
		return f.shadow >= shadow.min_level and f.shadow <= shadow.max_level
	if cond is CondTruth:
		var truth: CondTruth = cond as CondTruth
		if truth.any:
			return f.truths_found.any(func(id: StringName) -> bool:
				return not f.truths_spoken.has(id) and (truth.among.is_empty() or truth.among.has(id)))
		return (f.truths_spoken if truth.spoken else f.truths_found).has(truth.truth_id)
	if cond is CondPennies:
		return f.pennies >= (cond as CondPennies).amount
	if cond is CondBlood:
		return f.blood >= (cond as CondBlood).min_amount
	if cond is CondHours:
		var hours: CondHours = cond as CondHours
		if hours.from_hour <= hours.to_hour:
			return f.hour >= hours.from_hour and f.hour < hours.to_hour
		return f.hour >= hours.from_hour or f.hour < hours.to_hour
	if cond is CondNpcDead:
		return f.dead.has((cond as CondNpcDead).npc_id)
	if cond is CondObsessed:
		return f.obsessed_stage >= (cond as CondObsessed).min_stage
	if cond is CondDeed:
		return f.deeds.has((cond as CondDeed).deed_id)
	if cond is CondWeather:
		return (cond as CondWeather).weathers.has(f.weather)
	if cond is CondByHand:
		return f.by_hand
	if cond is CondRumour:
		var rumour: CondRumour = cond as CondRumour
		return (f.traced if rumour.traced else f.rumours).has(rumour.rumour_id)
	if cond is CondKnownAs:
		var name: StringName = (cond as CondKnownAs).rumour_id
		return f.known_as != &"" if name == CondKnownAs.ANY else f.known_as == name
	if cond is CondSeenDeed:
		return f.seen_deeds.has((cond as CondSeenDeed).deed_id)
	if cond is CondMayTellRumour:
		return f.may_tell_rumour
	if cond is CondGuilt:
		var guilt: CondGuilt = cond as CondGuilt
		return not f.guilt.is_empty() if guilt.kind == ConfessionalRules.ANY else f.guilt.has(guilt.kind)
	if cond is CondStain:
		var stain: CondStain = cond as CondStain
		return not f.stains.is_empty() if stain.kind == ConfessionalRules.ANY else f.stains.has(stain.kind)
	if cond is CondSins:
		var sins: CondSins = cond as CondSins
		var total: int = 0
		for level: int in f.sins:
			total += level
		return total >= sins.min_total and total <= sins.max_total
	if cond is CondBrink:
		return f.brink
	if cond is CondPenance:
		return f.penance > 0
	if cond is CondSaid:
		return _said(cond as CondSaid, f.said)
	push_error("DialogueRules: unknown condition %s" % cond.get_class())
	return false


## Given at least once; or, for `passed_over`, left on screen at least once and never given.
static func _said(cond: CondSaid, said: Array[Dictionary]) -> bool:
	var given: bool = false
	var left: bool = false
	for entry: Dictionary in said:
		if str(entry.get("npc", "")) != String(cond.npc_id):
			continue
		if (cond.node_id == &"" or str(entry.get("node", "")) == String(cond.node_id)) \
				and (cond.text_key == &"" or is_wording_of(str(entry.get("key", "")), cond.text_key)):
			given = true
		var others: Array = entry.get("left", [])
		for other: Variant in others:
			if is_wording_of(str(other), cond.text_key):
				left = true
	return left and not given if cond.passed_over else given


## The answer's own key, or that key as a sin words it.
static func is_wording_of(key: String, plain: StringName) -> bool:
	if key == String(plain):
		return true
	for suffix: String in SIN_SUFFIXES:
		if key == String(plain) + suffix:
			return true
	return false


## The sin that words an answer: the run's highest from `facts.mouth_level` up, a tie to the one ceded last; -1 = none.
static func speaking_sin(facts: TalkFacts) -> int:
	var best: int = -1
	for sin_id: int in range(facts.sins.size()):
		if facts.sins[sin_id] < maxi(facts.mouth_level, 1):
			continue
		if best < 0 or facts.sins[sin_id] > facts.sins[best] \
				or (facts.sins[sin_id] == facts.sins[best] and facts.last_ceded[sin_id] > facts.last_ceded[best]):
			best = sin_id
	return best


static func all_hold(conds: Array[Cond], facts: TalkFacts) -> bool:
	for c: Cond in conds:
		if not holds(c, facts):
			return false
	return true


static func node_of(def: DialogueDef, node_id: StringName) -> DialogueNode:
	for n: DialogueNode in def.nodes:
		if n.id == node_id:
			return n
	return null


## The node that is said when the talk goes to `node_id`: forks are followed. Null = the talk ends there (no such node, a
## branch without a way on, or forks that lead round in a loop).
static func resolve(def: DialogueDef, node_id: StringName, facts: TalkFacts) -> DialogueNode:
	var seen: Dictionary[StringName, bool] = {}
	var id: StringName = node_id
	while id != &"" and not seen.has(id):
		seen[id] = true
		var node: DialogueNode = node_of(def, id)
		if node == null:
			return null
		if node.text_key != &"":
			return node
		id = &""
		for branch: DialogueChoice in node.choices:
			if all_hold(branch.conditions, facts):
				id = branch.next_id
				break
	return null


## The first of the last words whose conditions hold, or null.
static func last_words(def: DialogueDef, facts: TalkFacts) -> DialogueChoice:
	for w: DialogueChoice in def.last:
		if all_hold(w.conditions, facts):
			return w
	return null


## Keys of words said outside a talk, as the builder makes them (tools/validate/dialogue_build.gd).
static func is_shut_words(key: StringName) -> bool:
	return String(key).begins_with("DLG_") and String(key).ends_with(SHUT_SUFFIX)


static func is_last_words(key: StringName) -> bool:
	return String(key).begins_with("DLG_") and String(key).contains(LAST_MARK)


## When the next bell rings, in absolute in-game hours; `hour` is the hour of the day now.
static func next_bell(absolute_hours: float, hour: float, clock: ClockTuning) -> float:
	var soonest: float = 24.0
	for bell: float in clock.bell_hours:
		var ahead: float = fposmod(bell - hour, 24.0)
		if ahead > BELL_EPSILON_H:
			soonest = minf(soonest, ahead)
	return absolute_hours + soonest


## The answers on screen: those whose conditions hold, never one that a sin forces.
static func visible_choices(node: DialogueNode, facts: TalkFacts) -> Array[DialogueChoice]:
	var out: Array[DialogueChoice] = []
	for c: DialogueChoice in node.choices:
		if c.text_key != &"" and c.cede_sin < 0 and all_hold(c.conditions, facts):
			out.append(c)
	return out


static func cede_choice(node: DialogueNode, facts: TalkFacts) -> DialogueChoice:
	for c: DialogueChoice in node.choices:
		if c.cede_sin >= 0 and all_hold(c.conditions, facts):
			return c
	return null
