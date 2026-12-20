class_name TestCedeRules
extends TestCase
## GD 4 table: what each Cede does, its refusals, its costs and timers (pure rules).

var s: SinTuning = load("res://content/rules/sin.tres") as SinTuning
var t: SoulTuning = load("res://content/rules/soul.tres") as SoulTuning
const C: Enums.CedeSituation = Enums.CedeSituation.COMBAT
const D: Enums.CedeSituation = Enums.CedeSituation.DIALOGUE
const E: Enums.CedeSituation = Enums.CedeSituation.EXPLORE
var none: Array[StringName] = []


func _f(w: Dictionary, key: String) -> float:
	var v: float = w[key]
	return v


func _ref(sin_id: Enums.Sin, sit: Enums.CedeSituation, ward: bool = false, renounced: bool = false,
		given: bool = false, allowed: bool = false, active: Array[StringName] = []) -> Enums.CedeRefusal:
	return CedeRules.refusal(sin_id, sit, ward, renounced, given, allowed, active)


func test_ire_only_in_combat() -> void:
	assert_eq(_ref(Enums.Sin.IRE, C), Enums.CedeRefusal.NONE)
	assert_eq(_ref(Enums.Sin.IRE, D), Enums.CedeRefusal.NO_USE)
	assert_eq(_ref(Enums.Sin.IRE, E), Enums.CedeRefusal.NO_USE)


func test_lust_needs_dialogue_and_an_adult_flagged_target() -> void:
	assert_eq(_ref(Enums.Sin.LUST, C, false, false, true, true), Enums.CedeRefusal.NO_USE)
	assert_eq(_ref(Enums.Sin.LUST, D), Enums.CedeRefusal.NO_USE, "no target named")
	assert_eq(_ref(Enums.Sin.LUST, D, false, false, true, false), Enums.CedeRefusal.TARGET_FORBIDDEN)
	assert_eq(_ref(Enums.Sin.LUST, D, false, false, true, true), Enums.CedeRefusal.NONE)


func test_avarice_day_and_night_in_every_situation() -> void:
	for sit: Enums.CedeSituation in [C, D, E]:
		assert_eq(_ref(Enums.Sin.AVARICE, sit), Enums.CedeRefusal.NONE)


func test_pride_in_dialogue_and_combat_only() -> void:
	assert_eq(_ref(Enums.Sin.PRIDE, D), Enums.CedeRefusal.NONE)
	assert_eq(_ref(Enums.Sin.PRIDE, C), Enums.CedeRefusal.NONE)
	assert_eq(_ref(Enums.Sin.PRIDE, E), Enums.CedeRefusal.NO_USE)


func test_ward_and_renunciation_refuse_everything_but_the_dream() -> void:
	for sin_id: Enums.Sin in [Enums.Sin.IRE, Enums.Sin.AVARICE]:
		assert_eq(_ref(sin_id, C, true), Enums.CedeRefusal.WARDED)
		assert_eq(_ref(sin_id, C, false, true), Enums.CedeRefusal.RENOUNCED)
	assert_eq(_ref(Enums.Sin.IRE, Enums.CedeSituation.DREAM, true, true), Enums.CedeRefusal.NONE)


func test_running_effect_and_aftermath_refuse_a_second_cede() -> void:
	var surge: Array[StringName] = [CedeRules.IRE_SURGE]
	var tired: Array[StringName] = [CedeRules.IRE_EXHAUSTED]
	var slow: Array[StringName] = [CedeRules.IRE_SLOW_REGEN]
	var av: Array[StringName] = [CedeRules.AVARICE_SURGE]
	assert_eq(_ref(Enums.Sin.IRE, C, false, false, false, false, surge), Enums.CedeRefusal.ON_COOLDOWN)
	assert_eq(_ref(Enums.Sin.IRE, C, false, false, false, false, tired), Enums.CedeRefusal.ON_COOLDOWN)
	assert_eq(_ref(Enums.Sin.IRE, C, false, false, false, false, slow), Enums.CedeRefusal.ON_COOLDOWN)
	assert_eq(_ref(Enums.Sin.AVARICE, E, false, false, false, false, av), Enums.CedeRefusal.ON_COOLDOWN)
	assert_eq(_ref(Enums.Sin.PRIDE, D, false, false, false, false, [CedeRules.PRIDE_NOTICE] as Array[StringName]), Enums.CedeRefusal.ON_COOLDOWN)


func test_ire_plan_12s_surge_then_4s_zero_stamina_20s_half_and_60s_trail() -> void:
	var w: Array[Dictionary] = CedeRules.plan(Enums.Sin.IRE, C, 100.0, s)
	assert_eq(w.size(), 4)
	assert_almost(_f(w[0], "starts_at"), 100.0)
	assert_almost(_f(w[0], "ends_at"), 112.0, 0.0001, "12 s surge")
	assert_eq(w[1]["id"], "ire_exhausted")
	assert_almost(_f(w[1], "starts_at"), 112.0)
	assert_almost(_f(w[1], "ends_at"), 116.0, 0.0001, "4 s of stamina 0")
	assert_eq(w[2]["id"], "ire_slow_regen")
	assert_almost(_f(w[2], "starts_at"), 116.0)
	assert_almost(_f(w[2], "ends_at"), 136.0, 0.0001, "20 s of half regeneration")
	assert_eq(w[3]["id"], "ire_trail")
	assert_almost(_f(w[3], "ends_at"), 172.0, 0.0001, "60 s trail after the surge")
	assert_true(CedeRules.active_ids(w, 111.9).has(CedeRules.IRE_SURGE))
	assert_false(CedeRules.active_ids(w, 112.0).has(CedeRules.IRE_SURGE))
	assert_true(CedeRules.active_ids(w, 113.0).has(CedeRules.IRE_EXHAUSTED))
	assert_true(CedeRules.active_ids(w, 120.0).has(CedeRules.IRE_SLOW_REGEN))
	assert_false(CedeRules.active_ids(w, 136.0).has(CedeRules.IRE_SLOW_REGEN))


func test_avarice_plan_20s() -> void:
	var w: Array[Dictionary] = CedeRules.plan(Enums.Sin.AVARICE, E, 10.0, s)
	assert_eq(w.size(), 1)
	assert_almost(_f(w[0], "ends_at"), 30.0)


func test_pride_plan_combat_15s_and_dialogue_one_intimidation_plus_120s_notice() -> void:
	var c: Array[Dictionary] = CedeRules.plan(Enums.Sin.PRIDE, C, 0.0, s)
	assert_eq(c[0]["id"], "pride_combat")
	assert_almost(_f(c[0], "ends_at"), 15.0)
	assert_eq(c[1]["id"], "pride_notice")
	assert_almost(_f(c[1], "ends_at"), 120.0)
	var d: Array[Dictionary] = CedeRules.plan(Enums.Sin.PRIDE, D, 0.0, s)
	assert_eq(d[0]["id"], "pride_intimidation")
	assert_almost(_f(d[0], "ends_at"), CedeRules.ENDS_NEVER, 0.0001, "until it is used")
	assert_false(CedeRules.is_expired(d[0], 9999.0))
	assert_eq(d[1]["id"], "pride_notice")


func test_lust_plan_is_a_confession_until_used() -> void:
	var w: Array[Dictionary] = CedeRules.plan(Enums.Sin.LUST, D, 5.0, s)
	assert_eq(w.size(), 1)
	assert_eq(w[0]["id"], "lust_force")
	assert_true(CedeRules.is_active(w[0], 5000.0))


func test_no_effect_where_ceding_does_nothing() -> void:
	assert_true(CedeRules.plan(Enums.Sin.IRE, E, 0.0, s).is_empty())


func test_lust_target_must_be_an_adult_flagged_can_lust() -> void:
	var adult: ActorDef = ActorDef.new()
	adult.can_lust = true
	assert_true(CedeRules.lust_target_allowed(adult))
	adult.can_lust = false
	assert_false(CedeRules.lust_target_allowed(adult))
	var child: ActorDef = ActorDef.new()
	child.can_lust = true
	child.age_group = Enums.AgeGroup.CHILD
	assert_false(CedeRules.lust_target_allowed(child), "never a child, even by a data mistake")
	assert_false(CedeRules.lust_target_allowed(null))


func test_obsession_three_stages_then_stays() -> void:
	assert_eq(CedeRules.next_obsession_stage(1, t), 2)
	assert_eq(CedeRules.next_obsession_stage(2, t), 3)
	assert_eq(CedeRules.next_obsession_stage(3, t), 3)


func test_a_window_that_starts_now_is_active_despite_a_one_ulp_save_error() -> void:
	var w: Dictionary = CedeRules.window(&"x", 374.870328544364, 386.870328544364)
	assert_true(CedeRules.is_active(w, 374.870328544364 - 0.0000000001))
	assert_false(CedeRules.is_active(w, 374.0))
