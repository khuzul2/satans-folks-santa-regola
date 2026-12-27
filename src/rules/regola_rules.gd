class_name RegolaRules
extends RefCounted
## The Regola (studio/talk/plan.md step 7): when it is held, who speaks, what an answer offers, whose hands go up and where
## people stand. Pure: values in, values out.

const KEY_PREFIX: String = "REG_"                # of the words said outside a talk
const FOR: StringName = &"for"
const AGAINST: StringName = &"against"
const CLASSES: Array[StringName] = [SmallTalkRules.MAN, SmallTalkRules.WOMAN, SmallTalkRules.OLD]

# why it is not held
const MURDER: StringName = &"murder"
const MUSTER: StringName = &"muster"
const FIGHT: StringName = &"fight"
const PILLORY: StringName = &"pillory"
const SHADOW: StringName = &"shadow"


static func is_regola(text_key: StringName) -> bool:
	return String(text_key).begins_with(KEY_PREFIX)


static func is_class_who(who: StringName) -> bool:
	return CLASSES.has(who)


## Why it does not meet at the bell, or &"".
static func reason(seen_deeds: Array[StringName], muster: bool, fight: bool, pillory: bool, shadow: int,
		tuning: RegolaTuning) -> StringName:
	for deed: StringName in tuning.murder_deeds:
		if seen_deeds.has(deed):
			return MURDER
	if muster:
		return MUSTER
	if fight:
		return FIGHT
	if pillory:
		return PILLORY
	return SHADOW if shadow >= tuning.shadow_limit else &""


## `run_day`: days since the arrival evening (ValleyCalendar.run_day). The Sext bell of this day calls it.
static func is_day(run_day: int, tuning: RegolaTuning) -> bool:
	return run_day == tuning.day


## Whether the evening before has come and the bell has not yet rung: what the innkeeper says about it may be said.
static func eve_due(run_day: int, hour: float, sext_hour: float, day_start_hour: float, tuning: RegolaTuning) -> bool:
	if run_day == tuning.day - 1:
		return hour >= tuning.eve_from_hour or hour < day_start_hour
	return run_day == tuning.day and hour >= day_start_hour and hour < sext_hour


## Who speaks, in the order in which they do: the lightest first, the heaviest last. `present`: the npc ids and classes that
## have somebody there. One for each of those; both sides if both have somebody, the rest by weight (the order of the content
## breaks a tie). Few when nothing above `heavy_weight` holds.
static func pick(statements: Array[RegolaStatement], facts: TalkFacts, present: Dictionary[StringName, bool],
		tuning: RegolaTuning) -> Array[RegolaStatement]:
	var open: Array[RegolaStatement] = []
	for s: RegolaStatement in statements:
		if present.get(s.who, false) and DialogueRules.all_hold(s.conditions, facts):
			open.append(s)
	var order: Array[int] = []
	for i: int in range(open.size()):
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		return open[a].weight > open[b].weight if open[a].weight != open[b].weight else a < b)
	var count: int = tuning.few
	if not order.is_empty() and open[order[0]].weight > tuning.heavy_weight:
		count = tuning.many
	var out: Array[RegolaStatement] = []
	for side: StringName in [FOR, AGAINST]:
		for i: int in order:
			if open[i].side == side and not out.any(func(o: RegolaStatement) -> bool: return o.who == open[i].who):
				out.append(open[i])
				break
	for i: int in order:
		if out.size() >= count:
			break
		if not out.any(func(o: RegolaStatement) -> bool: return o.who == open[i].who):
			out.append(open[i])
	var places: Dictionary[StringName, int] = {}
	for i: int in range(open.size()):
		places[open[i].id] = i
	out.sort_custom(func(a: RegolaStatement, b: RegolaStatement) -> bool:
		return a.weight < b.weight if a.weight != b.weight else places[a.id] > places[b.id])
	return out


## One of `candidates` for a class, by `roll` (0 to 1); &"" when there is none.
static func cast(candidates: Array[StringName], roll: float) -> StringName:
	if candidates.is_empty():
		return &""
	return candidates[clampi(int(roll * float(candidates.size())), 0, candidates.size() - 1)]


## The first of these whose speaker is `caller` (or anybody) and whose conditions hold, or null.
static func line_for(lines: Array[RegolaLine], caller: StringName, facts: TalkFacts) -> RegolaLine:
	for l: RegolaLine in lines:
		if (l.who == &"" or l.who == caller) and DialogueRules.all_hold(l.conditions, facts):
			return l
	return null


## How long a line stands: long enough to read.
static func line_seconds(words: String, tuning: RegolaTuning) -> float:
	return maxf(float(words.length()) * tuning.letter_s, tuning.min_line_s)


## How many of `voters` raise a hand. At Status 0 or better more than half do: it is consent.
static func hands(voters: int, status: int, tuning: RegolaTuning) -> int:
	var share: float = tuning.hand_shares.get(clampi(status, -2, 2), 0.0)
	var n: int = clampi(roundi(float(voters) * share), 0, voters)
	if status >= 0 and voters > 0:
		@warning_ignore("integer_division")
		n = maxi(n, voters / 2 + 1)
	return n


static func consents(status: int) -> bool:
	return status >= 0


## The sin of the red prompt: Pride, or Lust where the speaker may be its target and the player is further in it.
static func cede_sin(sins: Array[int], lust_allowed: bool) -> int:
	if lust_allowed and sins.size() > Enums.Sin.LUST and sins[Enums.Sin.LUST] > sins[Enums.Sin.PRIDE]:
		return Enums.Sin.LUST
	return Enums.Sin.PRIDE


## The exchange with one speaker, as a talk. `sin_id`: the one that words an answer (DialogueRules.speaking_sin), -1 = none.
## Without an answer of their own the statement is said again and only the common rows stand. Without `lust_allowed` this speaker
## is never answered in Lust's words.
static func talk_for(def: RegolaDef, s: RegolaStatement, speaker: StringName, sin_id: int, cede_id: int,
		lust_allowed: bool) -> DialogueDef:
	var out: DialogueDef = DialogueDef.new()
	out.id = StringName("dlg_regola_%s" % s.id)
	out.npc_id = speaker
	out.start_id = s.id
	out.assembly = true
	var said: DialogueNode = DialogueNode.new()
	said.id = s.id
	said.text_key = s.line_key if s.line_key != &"" else s.text_key
	said.silence_id = &"quiet"
	out.nodes.append(said)
	out.nodes.append(_reply(&"quiet", def.silence_key, 0))
	if s.line_key != &"":
		said.choices.append(_answer(s.true_key, &"true"))
		out.nodes.append(_reply(&"true", s.true_reply_key, s.true_standing))
		var deny: DialogueChoice = _answer(s.deny_key, &"deny")
		out.nodes.append(_reply(&"deny", s.deny_reply_key, s.deny_standing))
		for worded: int in def.sin_keys:
			if worded == Enums.Sin.LUST and not lust_allowed:
				continue
			var node: StringName = StringName("as_%d" % worded)
			deny.by_sin[worded] = def.sin_keys[worded]
			deny.by_sin_next[worded] = node
			out.nodes.append(_reply(node, def.sin_reply_keys[worded], _standing_of(def, worded)))
		said.choices.append(deny)
	elif def.sin_keys.has(sin_id):
		var own: StringName = StringName("as_%d" % sin_id)
		said.choices.append(_answer(def.sin_keys[sin_id], own))
		out.nodes.append(_reply(own, def.sin_reply_keys[sin_id], _standing_of(def, sin_id)))
	var forced: DialogueChoice = _answer(def.cede_key, &"ceded")
	forced.cede_sin = cede_id
	said.choices.append(forced)
	out.nodes.append(_reply(&"ceded", def.cede_reply_key, 0))
	return out


static func _standing_of(def: RegolaDef, sin_id: int) -> int:
	var out: int = def.sin_standing[sin_id] if def.sin_standing.has(sin_id) else 0
	return out


static func _answer(key: StringName, to: StringName) -> DialogueChoice:
	var c: DialogueChoice = DialogueChoice.new()
	c.text_key = key
	c.next_id = to
	return c


static func _reply(id: StringName, key: StringName, standing: int) -> DialogueNode:
	var n: DialogueNode = DialogueNode.new()
	n.id = id
	n.text_key = key
	if standing != 0:
		var e: EffStanding = EffStanding.new()
		e.delta_hundredths = standing
		n.effects.append(e)
	return n


## Where people may stand: a half ring round the caller, row by row, the middle of each row first. `first_m`: the radius of
## the first row. `toward`: level, from the caller to the listeners.
static func ring_spots(caller: Vector3, toward: Vector3, first_m: float, rows: int, tuning: RegolaTuning) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var ahead: Vector3 = Vector3(toward.x, 0.0, toward.z).normalized()
	for row: int in range(rows):
		var r: float = first_m + float(row) * tuning.row_gap_m
		var step: float = tuning.spacing_m / r
		var half: float = deg_to_rad(tuning.half_angle_deg)
		var k: int = 0
		while float(k) * step <= half:
			for side: float in ([0.0] if k == 0 else [1.0, -1.0]):
				out.append(caller + ahead.rotated(Vector3.UP, side * float(k) * step) * r)
			k += 1
	return out


## The radius of the first row for `count` listeners, a quarter to spare for what stands in the way.
static func first_row(count: int, tuning: RegolaTuning) -> float:
	var r: float = tuning.first_row_m
	while r < 20.0 and ring_spots(Vector3.ZERO, Vector3.BACK, r, tuning.rows, tuning).size() < count + count / 4:
		r += 0.4
	return r
