class_name ModifierRules
extends RefCounted
## Modifiers of the eleven stats from Cede effects, Status and the Renunciation (game-design.md 4, 6, 13).
## Marks are in MarkRules. Pure.


## Product of the multipliers of the running Cede effects for one stat.
static func effect_product(stat: StringName, active: Array[StringName], t: SoulTuning) -> float:
	var out: float = 1.0
	match stat:
		&"melee_damage":
			if active.has(CedeRules.IRE_SURGE):
				out *= t.ire_melee_mult
		&"stagger_taken":
			if active.has(CedeRules.IRE_SURGE):
				out *= t.ire_stagger_mult
			if active.has(CedeRules.PRIDE_COMBAT):
				out *= t.pride_stagger_mult
		&"stamina_regen":
			if active.has(CedeRules.IRE_EXHAUSTED):
				out *= t.ire_exhausted_regen_mult
			if active.has(CedeRules.IRE_SLOW_REGEN):
				out *= t.ire_slow_regen_mult
		&"stamina_cost":
			if active.has(CedeRules.IRE_SURGE):
				out *= t.ire_stamina_cost_mult
		&"lockpick_time":
			if active.has(CedeRules.AVARICE_SURGE):
				out *= t.avarice_lockpick_mult
		&"price":
			if active.has(CedeRules.AVARICE_SURGE):
				out *= t.avarice_price_mult
		&"detection":
			if active.has(CedeRules.PRIDE_NOTICE):
				out *= t.pride_detection_mult
	return out


## Price multiplier from Status (-25% to +25%).
static func status_price(status: int, standing: StandingTuning) -> float:
	return 1.0 + float(StandingRules.price_percent(status, standing)) / 100.0


## Speed multiplier in the Renunciation: each mark costs a share of speed.
static func renunciation_speed(mark_count: int, t: SoulTuning) -> float:
	return maxf(1.0 - t.renunciation_speed_per_mark * float(mark_count), 0.0)


## Which deed an actor's death books when the player killed it, or &"" when it is not murder
## (beasts, monsters, the Inquisition, Miclet). `base_id` is the id without "#n".
static func murder_deed_for(def: ActorDef, base_id: StringName, t: SoulTuning) -> StringName:
	if def == null or def.age_group == Enums.AgeGroup.NOT_HUMAN:
		return &""
	if not t.murder_factions.has(int(def.faction)):
		return &""
	if def.age_group == Enums.AgeGroup.CHILD:
		return t.murder_child_deed
	if t.key_cast.has(base_id):
		return t.murder_key_deed
	return t.murder_deed
