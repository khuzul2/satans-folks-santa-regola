class_name CedeRules
extends RefCounted
## What a Cede may do and what it starts (game-design.md 4). Pure: values in, values out.
## Times are world seconds (Clock). An effect window is {id, starts_at, ends_at}; ends_at = ENDS_NEVER
## means "until it is used" (a forced confession, one intimidation).

const ENDS_NEVER: float = -1.0
const TIME_EPSILON: float = 0.000001   # seconds; slack for a start time that went through a JSON save

const IRE_SURGE: StringName = &"ire_surge"
const IRE_EXHAUSTED: StringName = &"ire_exhausted"
const IRE_SLOW_REGEN: StringName = &"ire_slow_regen"
const IRE_TRAIL: StringName = &"ire_trail"
const AVARICE_SURGE: StringName = &"avarice_surge"
const PRIDE_COMBAT: StringName = &"pride_combat"
const PRIDE_NOTICE: StringName = &"pride_notice"
const PRIDE_INTIMIDATION: StringName = &"pride_intimidation"
const LUST_FORCE: StringName = &"lust_force"
const DREAM_CEDE: StringName = &"dream_cede"


## The effect that a prompt for this sin starts in this situation, or &"" when Ceding would do nothing.
static func primary_effect(sin_id: Enums.Sin, situation: Enums.CedeSituation) -> StringName:
	match sin_id:
		Enums.Sin.IRE:
			return IRE_SURGE if situation == Enums.CedeSituation.COMBAT else &""
		Enums.Sin.LUST:
			return LUST_FORCE if situation == Enums.CedeSituation.DIALOGUE else &""
		Enums.Sin.AVARICE:
			return AVARICE_SURGE
		Enums.Sin.PRIDE:
			if situation == Enums.CedeSituation.COMBAT:
				return PRIDE_COMBAT
			if situation == Enums.CedeSituation.DIALOGUE:
				return PRIDE_INTIMIDATION
	return &""


## The first reason the Cede is refused, NONE if it may go ahead. `target_given` is true when the
## context names an NPC for a Lust Cede; `target_allowed` when that NPC is an adult flagged for it.
## `active` holds the ids of the effects running now.
static func refusal(sin_id: Enums.Sin, situation: Enums.CedeSituation, ward_blocked: bool, renounced: bool,
		target_given: bool, target_allowed: bool, active: Array[StringName]) -> Enums.CedeRefusal:
	if situation == Enums.CedeSituation.DREAM:
		return Enums.CedeRefusal.NONE
	if renounced:
		return Enums.CedeRefusal.RENOUNCED
	if ward_blocked:
		return Enums.CedeRefusal.WARDED
	var primary: StringName = primary_effect(sin_id, situation)
	if primary == &"":
		return Enums.CedeRefusal.NO_USE
	if sin_id == Enums.Sin.LUST:
		if not target_given:
			return Enums.CedeRefusal.NO_USE
		if not target_allowed:
			return Enums.CedeRefusal.TARGET_FORBIDDEN
	if active.has(primary) or _in_aftermath(sin_id, active):
		return Enums.CedeRefusal.ON_COOLDOWN
	return Enums.CedeRefusal.NONE


## The situation whose effect a forced Cede (a failed check) has, whatever the player is doing.
static func forced_situation(sin_id: Enums.Sin) -> Enums.CedeSituation:
	if sin_id == Enums.Sin.LUST:
		return Enums.CedeSituation.DIALOGUE
	return Enums.CedeSituation.COMBAT


static func _in_aftermath(sin_id: Enums.Sin, active: Array[StringName]) -> bool:
	if sin_id == Enums.Sin.IRE:
		return active.has(IRE_EXHAUSTED) or active.has(IRE_SLOW_REGEN)
	if sin_id == Enums.Sin.PRIDE:
		return active.has(PRIDE_NOTICE)
	return false


## Seconds of the primary effect (0 for "until used").
static func primary_duration_s(primary: StringName, rules: SinTuning) -> float:
	match primary:
		IRE_SURGE:
			return rules.ire_duration_s
		AVARICE_SURGE:
			return rules.avarice_duration_s
		PRIDE_COMBAT:
			return rules.pride_duration_s
	return 0.0


## Every effect window that a Cede starting at `now` creates. Ire: surge, then no stamina for
## ire_exhausted_s and half regeneration for ire_slow_regen_s after it, and a trail of ire_trail_s.
## Pride: its immunity (combat) or one intimidation (dialogue), and in both the noticing church.
static func plan(sin_id: Enums.Sin, situation: Enums.CedeSituation, now: float, rules: SinTuning) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var primary: StringName = primary_effect(sin_id, situation)
	if primary == &"":
		return out
	var dur: float = primary_duration_s(primary, rules)
	var surge_end: float = now + dur if dur > 0.0 else ENDS_NEVER
	out.append(window(primary, now, surge_end))
	if sin_id == Enums.Sin.IRE:
		out.append(window(IRE_EXHAUSTED, surge_end, surge_end + rules.ire_exhausted_s))
		out.append(window(IRE_SLOW_REGEN, surge_end + rules.ire_exhausted_s,
				surge_end + rules.ire_exhausted_s + rules.ire_slow_regen_s))
		out.append(window(IRE_TRAIL, surge_end, surge_end + rules.ire_trail_s))
	elif sin_id == Enums.Sin.PRIDE:
		out.append(window(PRIDE_NOTICE, now, now + rules.pride_notice_s))
	return out


static func window(id: StringName, starts_at: float, ends_at: float) -> Dictionary:
	return {"id": String(id), "starts_at": starts_at, "ends_at": ends_at}


static func is_active(w: Dictionary, now: float) -> bool:
	var starts: float = w["starts_at"]
	var ends: float = w["ends_at"]
	# A saved start time can come back one ulp later (JSON float parsing); never let that hide a window that began "now".
	return now >= starts - TIME_EPSILON and (ends == ENDS_NEVER or now < ends)


static func is_expired(w: Dictionary, now: float) -> bool:
	var ends: float = w["ends_at"]
	return ends != ENDS_NEVER and now >= ends


## Ids of the effects that run at `now`.
static func active_ids(windows: Array[Dictionary], now: float) -> Array[StringName]:
	var out: Array[StringName] = []
	for w: Dictionary in windows:
		if is_active(w, now):
			out.append(StringName(str(w["id"])))
	return out


## Whether a Lust target may be forced: an adult the actor file flags `can_lust`. The one guard for everything that picks a
## person for Lust, temptation, seduction or Obsession (GD 12.3).
static func lust_target_allowed(def: ActorDef) -> bool:
	return def != null and def.can_lust and def.age_group == Enums.AgeGroup.ADULT \
			and (def.age_years == 0 or def.age_years >= ChildRules.ADULT_AGE) and not def.infant


## Next stage of an Obsessed person after one of their three events (gossip, follow, door).
static func next_obsession_stage(stage: int, rules: SoulTuning) -> int:
	return mini(stage + 1, rules.obsessed_max_stage)


## Whether a talk with this person may tempt at all, with any sin: never with a child (GD 12.3).
static func talk_target_allowed(def: ActorDef) -> bool:
	return def != null and def.age_group == Enums.AgeGroup.ADULT \
			and (def.age_years == 0 or def.age_years >= ChildRules.ADULT_AGE) and not def.infant
