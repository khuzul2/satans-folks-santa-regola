class_name CombatRules
extends RefCounted
## One hit, resolved the same way everywhere (game-design.md 8.2, 8.3; architecture.md 6.1).
##
## Conventions (decided in M0-06, see the report):
## - HitInfo.damage is weapon value x MoveDef.damage_scale only. Ire, riposte and backstab
##   are applied here. NPC-vs-NPC attacks set damage 0 and a severity: severity x 18.
## - Extra HitInfo.tags bits owned by this class: TAG_KNIFE, TAG_AVARICE, TAG_FALCHION.
## - On PARRIED, HitResult.stagger_s is the time the ATTACKER is staggered.
## - Reaction.FLINCH with part_disabled on a leg means "slowed".

const TAG_KNIFE: int = 32          # the attacking weapon is a knife (backstab x2)
const TAG_AVARICE: int = 64        # the attacker is in Avarice (backstab x3 with any weapon)
const TAG_FALCHION: int = 128      # severs at half the limb threshold during Ire


static func _is_melee(kind: Enums.MoveKind) -> bool:
	return kind != Enums.MoveKind.SHOT and kind != Enums.MoveKind.THROW


static func _is_limb(part: Enums.BodyPart) -> bool:
	return part == Enums.BodyPart.ARM_L or part == Enums.BodyPart.ARM_R \
			or part == Enums.BodyPart.LEG_L or part == Enums.BodyPart.LEG_R


static func _is_arm(part: Enums.BodyPart) -> bool:
	return part == Enums.BodyPart.ARM_L or part == Enums.BodyPart.ARM_R


static func backstab_multiplier(tags: int, rules: CombatTuning) -> float:
	if (tags & TAG_AVARICE) != 0:
		return rules.backstab_avarice
	if (tags & TAG_KNIFE) != 0:
		return rules.backstab_knife
	return rules.backstab_melee


static func parry_window_for(arming_sword: bool, rules: CombatTuning) -> float:
	return rules.parry_window_arming_sword_s if arming_sword else rules.parry_window_s


## The stagger value of a move: light 25, heavy 60, shove 40, bolt 100; x1.5 for blunt weapons.
static func stagger_for(kind: Enums.MoveKind, tags: int, rules: CombatTuning) -> float:
	var s: float = 0.0
	match kind:
		Enums.MoveKind.LIGHT, Enums.MoveKind.RIPOSTE, Enums.MoveKind.BASH:
			s = rules.stagger_light
		Enums.MoveKind.HEAVY, Enums.MoveKind.EXECUTION:
			s = rules.stagger_heavy
		Enums.MoveKind.SHOVE:
			s = rules.stagger_shove
		Enums.MoveKind.SHOT:
			s = rules.stagger_bolt
	if (tags & Enums.TAG_BLUNT) != 0 and kind != Enums.MoveKind.SHOT:
		s *= rules.stagger_blunt_multiplier
	return s


static func poise_after(poise: float, stagger: float) -> float:
	return maxf(poise - stagger, 0.0)


static func poise_regen(poise: float, poise_max: float, dt: float, rules: CombatTuning) -> float:
	return minf(poise + rules.poise_regen_per_s * dt, poise_max)


## Stamina regained in dt when `since_spent_s` seconds have passed since stamina was last spent.
static func stamina_regen_amount(since_spent_s: float, dt: float, regen_multiplier: float, rules: CombatTuning) -> float:
	var effective: float = clampf(since_spent_s + dt - rules.stamina_regen_delay_s, 0.0, dt)
	return effective * rules.stamina_regen_per_s * regen_multiplier


static func fire_damage(dt: float, plague: bool, rules: CombatTuning) -> float:
	var per_s: float = rules.fire_damage_per_s
	if plague:
		per_s *= rules.fire_plague_multiplier
	return per_s * dt


static func bleed_total_damage(rules: CombatTuning) -> float:
	return rules.bleed_damage_per_s * rules.bleed_duration_s


static func in_combat(seconds_since_hit_or_targeted: float, rules: CombatTuning) -> bool:
	return seconds_since_hit_or_targeted <= rules.in_combat_window_s


## Damage to an NPC before body part effects, after armour.
static func npc_damage(hit: HitInfo, defender: DefenderState, rules: CombatTuning) -> float:
	var base: float = hit.damage
	if base <= 0.0 and hit.severity > 0:
		base = float(hit.severity) * rules.npc_vs_npc_severity_damage
	var mult: float = 1.0
	if hit.is_ire:
		mult *= rules.ire_damage_multiplier
	if hit.from_behind:
		mult *= backstab_multiplier(hit.tags, rules)
	elif hit.kind == Enums.MoveKind.RIPOSTE:
		mult *= rules.riposte_multiplier
	var after_armour: float = base * mult * (1.0 - defender.armour * (1.0 - hit.armour_pierce))
	if (hit.tags & defender.weak_tags) != 0:
		after_armour *= rules.weak_multiplier
	elif (hit.tags & defender.resist_tags) != 0 and (hit.tags & Enums.TAG_SILVER) == 0:
		# Silver always bites fully ("hurt fully only by silver").
		after_armour *= rules.resist_multiplier
	return maxf(after_armour, 0.0)


static func resolve(hit: HitInfo, defender: DefenderState, rules: CombatTuning) -> HitResult:
	var r: HitResult = HitResult.new()
	r.part = hit.part
	if defender.invulnerable:
		r.outcome = Enums.HitOutcome.EVADED
		r.reaction = Enums.Reaction.NONE
		return r

	var melee: bool = _is_melee(hit.kind)
	var can_guard: bool = defender.blocking and not hit.from_behind

	# Parry: block pressed within the window before a melee impact.
	if can_guard and melee and defender.block_age_s <= defender.parry_window_s:
		r.outcome = Enums.HitOutcome.PARRIED
		r.stagger_s = rules.parry_stagger_s
		r.stamina_cost = rules.parry_stamina
		return r

	if defender.is_player:
		_resolve_player(hit, defender, rules, r, can_guard)
	else:
		_resolve_npc(hit, defender, rules, r, can_guard)
	return r


static func _stagger_check(hit: HitInfo, defender: DefenderState, rules: CombatTuning, r: HitResult) -> void:
	if hit.stagger > 0.0 and defender.poise - hit.stagger <= 0.0:
		r.stagger_s = maxf(r.stagger_s, rules.stagger_duration_s)
		if r.reaction == Enums.Reaction.NONE or r.reaction == Enums.Reaction.FLINCH:
			r.reaction = Enums.Reaction.STAGGER


static func _resolve_player(hit: HitInfo, defender: DefenderState, rules: CombatTuning, r: HitResult,
		can_guard: bool) -> void:
	var sev: int = clampi(hit.severity, 1, 3)
	r.outcome = Enums.HitOutcome.HIT
	r.reaction = Enums.Reaction.FLINCH
	if can_guard:
		var uses_shield: bool = defender.guard > 0.0
		var cost: float = float(sev) * (rules.guard_per_severity if uses_shield else rules.block_stamina_per_severity)
		r.outcome = Enums.HitOutcome.BLOCKED
		if uses_shield:
			if defender.guard >= cost:
				r.guard_damage = cost
				sev -= 1
			else:
				r.guard_damage = defender.guard
				r.reaction = Enums.Reaction.GUARD_BREAK
				sev -= 1
		else:
			if defender.stamina >= cost:
				r.stamina_cost = cost
				sev -= 1
			else:
				# Stamina gone: the block breaks and the full hit lands.
				r.stamina_cost = defender.stamina
				r.reaction = Enums.Reaction.GUARD_BREAK
	r.severity = maxi(sev, 0)
	if r.severity > 0:
		var after: int = WoundTrack.add_hit(defender.wound_points, r.severity, rules)
		if after >= rules.wound_points_max:
			r.killed = true
			r.reaction = Enums.Reaction.DEATH
	elif r.reaction == Enums.Reaction.FLINCH:
		r.reaction = Enums.Reaction.NONE
	if r.outcome != Enums.HitOutcome.BLOCKED:
		_stagger_check(hit, defender, rules, r)


static func _resolve_npc(hit: HitInfo, defender: DefenderState, rules: CombatTuning, r: HitResult,
		can_guard: bool) -> void:
	r.outcome = Enums.HitOutcome.HIT
	r.reaction = Enums.Reaction.FLINCH

	# Executions finish the target.
	if hit.kind == Enums.MoveKind.EXECUTION:
		r.damage_dealt = defender.health
		r.killed = true
		r.reaction = Enums.Reaction.DEATH
		return

	# A blocking NPC (shield bearers): the hit is stopped; heavy and Ire swings break the guard.
	if can_guard:
		r.outcome = Enums.HitOutcome.BLOCKED
		r.reaction = Enums.Reaction.NONE
		if defender.guard > 0.0:
			r.guard_damage = minf(defender.guard, npc_damage(hit, defender, rules))
			if hit.kind == Enums.MoveKind.HEAVY or hit.is_ire or r.guard_damage >= defender.guard:
				r.reaction = Enums.Reaction.GUARD_BREAK
		return

	var dealt: float = npc_damage(hit, defender, rules)
	if hit.part == Enums.BodyPart.HEAD:
		dealt *= rules.head_multiplier
		r.stagger_s = rules.head_stun_s
		r.reaction = Enums.Reaction.STAGGER
	if hit.part == Enums.BodyPart.SHIELD:
		# A shield is hit directly: it takes the damage and breaks under heavy weapons.
		r.guard_damage = minf(defender.guard, dealt)
		dealt = 0.0
		if defender.guard > 0.0 and (hit.kind == Enums.MoveKind.HEAVY or hit.is_ire or r.guard_damage >= defender.guard):
			r.reaction = Enums.Reaction.GUARD_BREAK
	r.damage_dealt = dealt

	# Per limb totals.
	if _is_limb(hit.part):
		var before: float = defender.part_damage[hit.part] if defender.part_damage.has(hit.part) else 0.0
		var total: float = before + dealt
		if _is_arm(hit.part):
			if total >= rules.arm_disarm_damage:
				r.part_disabled = true
				if before < rules.arm_disarm_damage:
					r.reaction = Enums.Reaction.DISARM
		else:
			if total >= rules.leg_knockdown_damage:
				r.part_disabled = true
				if before < rules.leg_knockdown_damage:
					r.reaction = Enums.Reaction.KNOCKDOWN
			elif total >= rules.leg_slow_damage:
				r.part_disabled = true
		if hit.is_ire:
			var limit: float = rules.sever_limb_damage_falchion if (hit.tags & TAG_FALCHION) != 0 else rules.sever_limb_damage
			r.wants_sever = total >= limit

	if defender.health - dealt <= 0.0 and defender.health > 0.0:
		r.killed = true
		r.reaction = Enums.Reaction.DEATH
		return
	_stagger_check(hit, defender, rules, r)
