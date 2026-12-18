class_name TestCombatRules
extends TestCase
## GD 8.2 shared numbers and 8.3 as they meet in CombatRules.resolve().

var t: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning


func _hit(damage: float, part: Enums.BodyPart = Enums.BodyPart.TORSO) -> HitInfo:
	var h: HitInfo = HitInfo.new()
	h.damage = damage
	h.part = part
	h.severity = 1
	return h


func _npc(health: float = 1000.0) -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.health = health
	d.health_max = health
	return d


func _player(wound: int = 0) -> DefenderState:
	var d: DefenderState = DefenderState.new()
	d.is_player = true
	d.wound_points = wound
	return d


func _res(h: HitInfo, d: DefenderState) -> HitResult:
	return CombatRules.resolve(h, d, t)


func test_tuning_numbers() -> void:
	assert_almost(t.stamina_max, 100.0)
	assert_almost(t.stamina_regen_per_s, 22.0)
	assert_almost(t.stamina_regen_delay_s, 0.8)
	assert_almost(t.winded_s, 1.5)
	assert_almost(t.parry_stamina, 5.0)
	assert_almost(t.poise_default, 100.0)
	assert_almost(t.poise_large, 250.0)
	assert_almost(t.poise_regen_per_s, 30.0)


func test_damage_formula_with_armour_and_pierce() -> void:
	var d: DefenderState = _npc()
	d.armour = 0.5
	var h: HitInfo = _hit(22.0)
	h.armour_pierce = 0.2
	assert_almost(_res(h, d).damage_dealt, 22.0 * (1.0 - 0.5 * 0.8))
	h.armour_pierce = 0.0
	assert_almost(_res(h, d).damage_dealt, 11.0)
	d.armour = 0.0
	assert_almost(_res(h, d).damage_dealt, 22.0)


func test_ire_doubles_melee_damage() -> void:
	var h: HitInfo = _hit(20.0)
	h.is_ire = true
	assert_almost(_res(h, _npc()).damage_dealt, 40.0)


func test_riposte_is_one_and_a_half() -> void:
	var h: HitInfo = _hit(20.0)
	h.kind = Enums.MoveKind.RIPOSTE
	assert_almost(_res(h, _npc()).damage_dealt, 30.0)


func test_backstab_multipliers() -> void:
	var h: HitInfo = _hit(20.0)
	h.from_behind = true
	assert_almost(_res(h, _npc()).damage_dealt, 30.0, 0.0001, "other melee x1.5")
	h.tags = CombatRules.TAG_KNIFE
	assert_almost(_res(h, _npc()).damage_dealt, 40.0, 0.0001, "knife x2")
	h.tags = CombatRules.TAG_AVARICE
	assert_almost(_res(h, _npc()).damage_dealt, 60.0, 0.0001, "Avarice x3 with any weapon")
	h.tags = CombatRules.TAG_AVARICE | CombatRules.TAG_KNIFE
	assert_almost(_res(h, _npc()).damage_dealt, 60.0, 0.0001, "Avarice beats knife")
	h.is_ire = true
	assert_almost(_res(h, _npc()).damage_dealt, 120.0, 0.0001, "Ire stacks with backstab")


func test_head_hit_doubles_and_stuns() -> void:
	var r: HitResult = _res(_hit(10.0, Enums.BodyPart.HEAD), _npc())
	assert_almost(r.damage_dealt, 20.0)
	assert_almost(r.stagger_s, 1.2)
	assert_eq(r.reaction, Enums.Reaction.STAGGER)


func test_arm_disarms_at_30_total() -> void:
	var d: DefenderState = _npc()
	var r: HitResult = _res(_hit(29.0, Enums.BodyPart.ARM_L), d)
	assert_false(r.part_disabled)
	assert_ne(r.reaction, Enums.Reaction.DISARM)
	r = _res(_hit(30.0, Enums.BodyPart.ARM_R), d)
	assert_true(r.part_disabled)
	assert_eq(r.reaction, Enums.Reaction.DISARM)


func test_arm_damage_is_summed_per_limb() -> void:
	var d: DefenderState = _npc()
	d.part_damage[Enums.BodyPart.ARM_L] = 20.0
	var r: HitResult = _res(_hit(10.0, Enums.BodyPart.ARM_L), d)
	assert_eq(r.reaction, Enums.Reaction.DISARM)
	d.part_damage[Enums.BodyPart.ARM_L] = 40.0
	r = _res(_hit(10.0, Enums.BodyPart.ARM_L), d)
	assert_ne(r.reaction, Enums.Reaction.DISARM, "already disarmed")
	var fresh: DefenderState = _npc()
	fresh.part_damage[Enums.BodyPart.ARM_R] = 25.0
	r = _res(_hit(10.0, Enums.BodyPart.ARM_L), fresh)
	assert_false(r.part_disabled, "limbs are summed separately")


func test_leg_slows_at_30_and_knocks_down_at_60() -> void:
	var d: DefenderState = _npc()
	var r: HitResult = _res(_hit(29.9, Enums.BodyPart.LEG_L), d)
	assert_false(r.part_disabled)
	r = _res(_hit(30.0, Enums.BodyPart.LEG_L), d)
	assert_true(r.part_disabled, "slowed")
	assert_ne(r.reaction, Enums.Reaction.KNOCKDOWN)
	d.part_damage[Enums.BodyPart.LEG_R] = 40.0
	r = _res(_hit(19.9, Enums.BodyPart.LEG_R), d)
	assert_ne(r.reaction, Enums.Reaction.KNOCKDOWN, "59.9")
	r = _res(_hit(20.0, Enums.BodyPart.LEG_R), d)
	assert_eq(r.reaction, Enums.Reaction.KNOCKDOWN, "60 total")


func test_severing_only_during_ire_from_40() -> void:
	var h: HitInfo = _hit(20.0, Enums.BodyPart.ARM_L)
	h.is_ire = true            # 40 damage after the Ire multiplier
	assert_true(_res(h, _npc()).wants_sever)
	h.damage = 19.9
	assert_false(_res(h, _npc()).wants_sever, "39.8")
	var calm: HitInfo = _hit(60.0, Enums.BodyPart.ARM_L)
	assert_false(_res(calm, _npc()).wants_sever, "outside Ire strikes maim but do not sever")
	var torso: HitInfo = _hit(50.0)
	torso.is_ire = true
	assert_false(_res(torso, _npc()).wants_sever, "only limbs")


func test_summed_limb_damage_counts_for_severing() -> void:
	var d: DefenderState = _npc()
	d.part_damage[Enums.BodyPart.LEG_L] = 25.0
	var h: HitInfo = _hit(7.5, Enums.BodyPart.LEG_L)
	h.is_ire = true            # 15 -> 40 total
	assert_true(_res(h, d).wants_sever)


func test_falchion_severs_at_half_the_threshold() -> void:
	var h: HitInfo = _hit(10.0, Enums.BodyPart.LEG_R)
	h.is_ire = true
	h.tags = CombatRules.TAG_FALCHION
	assert_true(_res(h, _npc()).wants_sever, "20")
	h.damage = 9.9
	assert_false(_res(h, _npc()).wants_sever, "19.8")
	h.tags = 0
	h.damage = 10.0
	assert_false(_res(h, _npc()).wants_sever, "20 without the falchion")


func test_stagger_values_by_move() -> void:
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.LIGHT, 0, t), 25.0)
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.HEAVY, 0, t), 60.0)
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.SHOVE, 0, t), 40.0)
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.SHOT, 0, t), 100.0)
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.HEAVY, Enums.TAG_BLUNT, t), 90.0, 0.0001, "club or hammer x1.5")
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.LIGHT, Enums.TAG_BLUNT, t), 37.5)
	assert_almost(CombatRules.stagger_for(Enums.MoveKind.SHOT, Enums.TAG_BLUNT, t), 100.0)


func test_poise_breaks_at_zero_and_staggers_1_2_s() -> void:
	var d: DefenderState = _npc()
	var h: HitInfo = _hit(1.0)
	h.stagger = 25.0
	var r: HitResult = _res(h, d)
	assert_almost(r.stagger_s, 0.0)
	d.poise = 25.0
	r = _res(h, d)
	assert_almost(r.stagger_s, 1.2)
	assert_eq(r.reaction, Enums.Reaction.STAGGER)
	d.poise = 100.0
	h.stagger = 100.0
	assert_almost(_res(h, d).stagger_s, 1.2, 0.0001, "a bolt")
	d.poise = 250.0
	assert_almost(_res(h, d).stagger_s, 0.0, 0.0001, "bear, Miclet, Inquisitor")


func test_poise_arithmetic() -> void:
	assert_almost(CombatRules.poise_after(100.0, 60.0), 40.0)
	assert_almost(CombatRules.poise_after(10.0, 60.0), 0.0)
	assert_almost(CombatRules.poise_regen(0.0, 100.0, 1.0, t), 30.0)
	assert_almost(CombatRules.poise_regen(90.0, 100.0, 1.0, t), 100.0)


func test_npc_attack_on_npc_is_severity_times_18() -> void:
	var h: HitInfo = HitInfo.new()
	h.damage = 0.0
	h.severity = 2
	assert_almost(_res(h, _npc()).damage_dealt, 36.0)
	h.severity = 3
	assert_almost(_res(h, _npc()).damage_dealt, 54.0)
	h.severity = 1
	assert_almost(_res(h, _npc()).damage_dealt, 18.0)


func test_killing_an_npc() -> void:
	var r: HitResult = _res(_hit(25.0), _npc(20.0))
	assert_true(r.killed)
	assert_eq(r.reaction, Enums.Reaction.DEATH)
	assert_false(_res(_hit(15.0), _npc(20.0)).killed)


func test_execution_kills() -> void:
	var h: HitInfo = _hit(1.0)
	h.kind = Enums.MoveKind.EXECUTION
	h.is_ire = true
	assert_true(_res(h, _npc(260.0)).killed)


func test_weak_and_resisted_tags() -> void:
	var d: DefenderState = _npc()
	d.weak_tags = Enums.TAG_FIRE
	var h: HitInfo = _hit(10.0)
	h.tags = Enums.TAG_FIRE
	assert_almost(_res(h, d).damage_dealt, 30.0, 0.0001, "fire x3 on plague")
	var demon: DefenderState = _npc()
	demon.resist_tags = Enums.TAG_SLASH | Enums.TAG_BLUNT | Enums.TAG_PIERCE
	h.tags = Enums.TAG_SLASH
	assert_almost(_res(h, demon).damage_dealt, 2.5, 0.0001, "steel barely hurts a demon")
	h.tags = Enums.TAG_SLASH | Enums.TAG_SILVER
	assert_almost(_res(h, demon).damage_dealt, 10.0, 0.0001, "silver hurts fully")


func test_player_block_costs_severity_times_12_stamina() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	d.block_age_s = 1.0
	var h: HitInfo = _hit(0.0)
	h.severity = 2
	var r: HitResult = _res(h, d)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_almost(r.stamina_cost, 24.0)
	assert_eq(r.severity, 1, "cuts the severity by 1")
	h.severity = 1
	r = _res(h, d)
	assert_almost(r.stamina_cost, 12.0)
	assert_eq(r.severity, 0, "no wound")
	h.severity = 3
	r = _res(h, d)
	assert_almost(r.stamina_cost, 36.0)
	assert_eq(r.severity, 2)


func test_player_block_with_shield_costs_severity_times_20_guard() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	d.block_age_s = 1.0
	d.guard = 120.0
	var h: HitInfo = _hit(0.0)
	h.severity = 2
	var r: HitResult = _res(h, d)
	assert_almost(r.guard_damage, 40.0)
	assert_almost(r.stamina_cost, 0.0)
	assert_eq(r.severity, 1)
	d.guard = 30.0
	r = _res(h, d)
	assert_eq(r.reaction, Enums.Reaction.GUARD_BREAK)
	assert_almost(r.guard_damage, 30.0)


func test_player_block_with_too_little_stamina_breaks() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	d.block_age_s = 1.0
	d.stamina = 20.0
	var h: HitInfo = _hit(0.0)
	h.severity = 2
	var r: HitResult = _res(h, d)
	assert_eq(r.reaction, Enums.Reaction.GUARD_BREAK)
	assert_almost(r.stamina_cost, 20.0)
	assert_eq(r.severity, 2, "the whole hit lands")


func test_parry_window_180_ms() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	var h: HitInfo = _hit(0.0)
	h.severity = 2
	d.block_age_s = 0.18
	var r: HitResult = _res(h, d)
	assert_eq(r.outcome, Enums.HitOutcome.PARRIED)
	assert_almost(r.stagger_s, 1.2, 0.0001, "the attacker is staggered")
	assert_almost(r.stamina_cost, 5.0)
	assert_eq(r.severity, 0)
	d.block_age_s = 0.181
	assert_eq(_res(h, d).outcome, Enums.HitOutcome.BLOCKED)


func test_arming_sword_parry_window_plus_40_ms() -> void:
	assert_almost(CombatRules.parry_window_for(false, t), 0.18)
	assert_almost(CombatRules.parry_window_for(true, t), 0.22, 0.0001)
	var d: DefenderState = _player()
	d.blocking = true
	d.parry_window_s = CombatRules.parry_window_for(true, t)
	d.block_age_s = 0.2
	assert_eq(_res(_hit(0.0), d).outcome, Enums.HitOutcome.PARRIED)


func test_arrows_and_bolts_cannot_be_parried() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	d.block_age_s = 0.05
	var h: HitInfo = _hit(0.0)
	h.kind = Enums.MoveKind.SHOT
	assert_eq(_res(h, d).outcome, Enums.HitOutcome.BLOCKED)


func test_nothing_blocks_a_hit_from_behind() -> void:
	var d: DefenderState = _player()
	d.blocking = true
	d.block_age_s = 1.0
	var h: HitInfo = _hit(0.0)
	h.from_behind = true
	assert_eq(_res(h, d).outcome, Enums.HitOutcome.HIT)


func test_dodge_frames_evade() -> void:
	var d: DefenderState = _player()
	d.invulnerable = true
	var r: HitResult = _res(_hit(0.0), d)
	assert_eq(r.outcome, Enums.HitOutcome.EVADED)
	assert_eq(r.severity, 0)
	assert_false(r.killed)


func test_player_hit_carries_severity() -> void:
	var h: HitInfo = _hit(0.0)
	h.severity = 3
	var r: HitResult = _res(h, _player())
	assert_eq(r.severity, 3)
	assert_eq(r.outcome, Enums.HitOutcome.HIT)
	assert_false(r.killed)


func test_player_dies_only_from_grievous() -> void:
	var h: HitInfo = _hit(0.0)
	h.severity = 3
	for wound: int in range(0, 7):
		assert_false(_res(h, _player(wound)).killed, "from %d" % wound)
	h.severity = 2
	assert_true(_res(h, _player(7)).killed, "7 plus 2 is 9")
	h.severity = 1
	assert_false(_res(h, _player(7)).killed)
	assert_true(_res(h, _player(8)).killed)


func test_blocking_a_killing_blow_can_save_the_player() -> void:
	var d: DefenderState = _player(8)
	d.blocking = true
	d.block_age_s = 1.0
	var h: HitInfo = _hit(0.0)
	h.severity = 1
	assert_false(_res(h, d).killed, "severity 1 blocked is 0")


func test_dot_numbers() -> void:
	assert_almost(CombatRules.fire_damage(1.0, false, t), 12.0)
	assert_almost(CombatRules.fire_damage(1.0, true, t), 36.0)
	assert_almost(CombatRules.bleed_total_damage(t), 15.0)
	assert_true(CombatRules.in_combat(8.0, t))
	assert_false(CombatRules.in_combat(8.1, t))


func test_stamina_regen_after_0_8_s() -> void:
	assert_almost(CombatRules.stamina_regen_amount(0.0, 0.5, 1.0, t), 0.0)
	assert_almost(CombatRules.stamina_regen_amount(0.0, 1.0, 1.0, t), 0.2 * 22.0, 0.0001)
	assert_almost(CombatRules.stamina_regen_amount(5.0, 1.0, 1.0, t), 22.0)
	assert_almost(CombatRules.stamina_regen_amount(5.0, 1.0, 0.5, t), 11.0, 0.0001, "after Ire")


func test_shield_hit_directly_takes_the_damage() -> void:
	var d: DefenderState = _npc()
	d.guard = 40.0
	var h: HitInfo = _hit(30.0, Enums.BodyPart.SHIELD)
	h.kind = Enums.MoveKind.HEAVY
	var r: HitResult = _res(h, d)
	assert_almost(r.guard_damage, 30.0)
	assert_almost(r.damage_dealt, 0.0)
	assert_eq(r.reaction, Enums.Reaction.GUARD_BREAK, "heavy weapons break shields")


func test_blocking_npc_shield_stops_the_hit() -> void:
	var d: DefenderState = _npc()
	d.blocking = true
	d.block_age_s = 1.0
	d.guard = 100.0
	var r: HitResult = _res(_hit(30.0), d)
	assert_eq(r.outcome, Enums.HitOutcome.BLOCKED)
	assert_almost(r.damage_dealt, 0.0)
	assert_almost(r.guard_damage, 30.0)
