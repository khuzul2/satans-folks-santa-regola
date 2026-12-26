class_name TestModifierRules
extends TestCase
## GD 4 and 6 effects as modifiers of the eleven stats, murder classification (GD 10).

var t: SoulTuning = load("res://content/rules/soul.tres") as SoulTuning
var st: StandingTuning = load("res://content/rules/standing.tres") as StandingTuning


func _eff(stat: StringName, ids: Array[StringName]) -> float:
	return ModifierRules.effect_product(stat, ids, t)


func test_ire_melee_x2_and_no_stagger() -> void:
	var ire: Array[StringName] = [CedeRules.IRE_SURGE]
	assert_almost(_eff(&"melee_damage", ire), 2.0)
	assert_almost(_eff(&"stagger_taken", ire), 0.0)
	assert_almost(_eff(&"melee_damage", []), 1.0)


func test_ire_stamina_costs_a_quarter_only_in_the_surge() -> void:
	assert_almost(_eff(&"stamina_cost", [CedeRules.IRE_SURGE] as Array[StringName]), 0.25)
	assert_almost(_eff(&"stamina_cost", []), 1.0)
	assert_almost(_eff(&"stamina_cost", [CedeRules.IRE_EXHAUSTED, CedeRules.IRE_SLOW_REGEN, CedeRules.IRE_TRAIL] as Array[StringName]), 1.0)


func test_ire_aftermath_stamina_zero_then_half() -> void:
	assert_almost(_eff(&"stamina_regen", [CedeRules.IRE_EXHAUSTED] as Array[StringName]), 0.0)
	assert_almost(_eff(&"stamina_regen", [CedeRules.IRE_SLOW_REGEN] as Array[StringName]), 0.5)


func test_avarice_locks_open_at_once_and_half_price() -> void:
	var av: Array[StringName] = [CedeRules.AVARICE_SURGE]
	assert_almost(_eff(&"lockpick_time", av), 0.0)
	assert_almost(_eff(&"price", av), 0.5)


func test_pride_combat_immune_to_stagger_and_notice_doubles_detection() -> void:
	assert_almost(_eff(&"stagger_taken", [CedeRules.PRIDE_COMBAT] as Array[StringName]), 0.0)
	assert_almost(_eff(&"detection", [CedeRules.PRIDE_NOTICE] as Array[StringName]), 2.0)
	assert_almost(_eff(&"detection", []), 1.0)


func test_untouched_stats_stay_one() -> void:
	var all: Array[StringName] = [CedeRules.IRE_SURGE, CedeRules.AVARICE_SURGE, CedeRules.PRIDE_NOTICE]
	for stat: StringName in [&"sprint_speed", &"footstep_noise", &"bleed_rate", &"bandage_time"]:
		assert_almost(_eff(stat, all), 1.0, 0.0001, String(stat))


func test_status_price_rows_of_table_6() -> void:
	assert_almost(ModifierRules.status_price(2, st), 0.75)
	assert_almost(ModifierRules.status_price(1, st), 0.90)
	assert_almost(ModifierRules.status_price(0, st), 1.0)
	assert_almost(ModifierRules.status_price(-1, st), 1.25)
	assert_almost(ModifierRules.status_price(-2, st), 1.25)


func test_renunciation_each_mark_costs_5_percent_speed() -> void:
	assert_almost(ModifierRules.renunciation_speed(0, t), 1.0)
	assert_almost(ModifierRules.renunciation_speed(2, t), 0.9)
	assert_almost(ModifierRules.renunciation_speed(4, t), 0.8)


func _def(age: Enums.AgeGroup, faction: Enums.Faction) -> ActorDef:
	var d: ActorDef = ActorDef.new()
	d.age_group = age
	d.faction = faction
	return d


func test_murder_classification_gd10() -> void:
	var adult: ActorDef = _def(Enums.AgeGroup.ADULT, Enums.Faction.VILLAGE)
	assert_eq(ModifierRules.murder_deed_for(adult, &"amb_07", t), &"deed_murder")
	assert_eq(ModifierRules.murder_deed_for(adult, &"npc_baker", t), &"deed_murder_key")
	assert_eq(ModifierRules.murder_deed_for(_def(Enums.AgeGroup.CHILD, Enums.Faction.VILLAGE), &"amb_03", t), &"deed_murder_child")
	assert_eq(ModifierRules.murder_deed_for(_def(Enums.AgeGroup.ADULT, Enums.Faction.CHURCH), &"npc_priest", t), &"deed_murder_key")


func test_not_murder_beasts_inquisition_miclet() -> void:
	assert_eq(ModifierRules.murder_deed_for(_def(Enums.AgeGroup.NOT_HUMAN, Enums.Faction.WILD), &"en_wolf", t), &"")
	assert_eq(ModifierRules.murder_deed_for(_def(Enums.AgeGroup.ADULT, Enums.Faction.INQUISITION), &"en_soldier", t), &"")
	assert_eq(ModifierRules.murder_deed_for(_def(Enums.AgeGroup.ADULT, Enums.Faction.MICLET), &"npc_miclet", t), &"")
	assert_eq(ModifierRules.murder_deed_for(null, &"x", t), &"")


func test_eleven_key_cast_without_miclet_and_inquisitor() -> void:
	assert_eq(t.key_cast.size(), 11)
	assert_false(t.key_cast.has(&"npc_miclet"))
	assert_false(t.key_cast.has(&"npc_inquisitor"))
