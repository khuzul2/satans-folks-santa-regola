class_name VoiceRules
extends RefCounted
## Satan's budget and the shape of his sign (studio/talk/plan.md step 2). Pure: values in, values out.

const KEY_PREFIX: String = "VOICE_"                 # of the words that come through a mouth
const BEFORE: String = "_B"
const SAY: String = "_S"
const AFTER: String = "_A"
const MOUTH: StringName = &"mouth"


static func is_voice(text_key: StringName) -> bool:
	return String(text_key).begins_with(KEY_PREFIX)


## Whether a sentence of this kind (VoiceLine.EAR, MEMORY or MOUTH) may be said. `count` and `ear` are today's; `since_s` is the
## real time since his last, INF when there was none.
static func allows(kind: StringName, count: int, ear: bool, since_s: float, tuning: VoiceTuning) -> bool:
	if count >= tuning.per_day or since_s < tuning.gap_s:
		return false
	return not (kind == VoiceLine.EAR and (1 if ear else 0) >= tuning.ear_per_day)


## How long a part of a mouth's three stands.
static func part_seconds(text_key: StringName, tuning: VoiceTuning) -> float:
	if String(text_key).ends_with(BEFORE):
		return tuning.before_s
	return tuning.say_s if String(text_key).ends_with(SAY) else tuning.after_s


## The sentences that may come out of somebody of these classes now, each once in a run (`said`).
static func mouth_lines(lines: Array[VoiceMouthLine], classes: Array[StringName], facts: TalkFacts,
		said: Array[StringName]) -> Array[VoiceMouthLine]:
	var out: Array[VoiceMouthLine] = []
	for line: VoiceMouthLine in lines:
		if not said.has(line.say_key) and line.who.any(func(w: StringName) -> bool: return classes.has(w)) \
				and DialogueRules.all_hold(line.conditions, facts):
			out.append(line)
	return out


## 0 to 1: how red the eyes are `t` seconds into his sentence: up, held, and gone after `eye_total_s` in all.
static func eye_level(t: float, tuning: VoiceTuning) -> float:
	if t <= 0.0 or t >= tuning.eye_total_s:
		return 0.0
	var up: float = clampf(t / maxf(tuning.eye_rise_s, 0.001), 0.0, 1.0)
	var down: float = clampf((tuning.eye_total_s - t) / maxf(tuning.eye_fall_s, 0.001), 0.0, 1.0)
	return minf(up, down)


## 0 to 1: how much the flames lean `t` seconds into a sentence that stands `length` seconds: in and out over `flame_ease_s`.
static func flame_weight(t: float, length: float, tuning: VoiceTuning) -> float:
	if t <= 0.0 or t >= length:
		return 0.0
	var ease: float = maxf(tuning.flame_ease_s, 0.001)
	return smoothstep(0.0, 1.0, minf(t, length - t) / ease)
