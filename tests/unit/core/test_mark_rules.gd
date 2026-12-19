class_name TestMarkRules
extends TestCase
## GD 5 table: the four Satanic Traits, their stages and modifiers (content/marks).

var defs: Dictionary[StringName, MarkDef] = {}


func before_each() -> void:
	defs.clear()
	for id: String in ["mrk_black_veins", "mrk_cloven_hooves", "mrk_sootfinger", "mrk_goat_eyes"]:
		var d: MarkDef = load("res://content/marks/%s.tres" % id) as MarkDef
		defs[d.id] = d


func _v(id: StringName, stage: int, key: StringName) -> float:
	return MarkRules.stage_value(defs[id], stage, key)


func test_four_marks_one_per_sin_two_stages() -> void:
	assert_eq(defs.size(), 4)
	assert_eq(defs[&"mrk_black_veins"].sin_id, Enums.Sin.IRE)
	assert_eq(defs[&"mrk_cloven_hooves"].sin_id, Enums.Sin.LUST)
	assert_eq(defs[&"mrk_sootfinger"].sin_id, Enums.Sin.AVARICE)
	assert_eq(defs[&"mrk_goat_eyes"].sin_id, Enums.Sin.PRIDE)
	for id: StringName in defs:
		assert_eq(MarkRules.max_stage(defs[id]), 2)


func test_black_veins_stage1_bleed_25_percent_slower() -> void:
	assert_almost(_v(&"mrk_black_veins", 1, &"bleed_rate"), 0.75)
	assert_almost(_v(&"mrk_black_veins", 1, &"melee_damage"), 1.0)


func test_black_veins_stage2_melee_plus_10_and_bandage_13_s() -> void:
	assert_almost(_v(&"mrk_black_veins", 2, &"melee_damage"), 1.1)
	assert_almost(_v(&"mrk_black_veins", 2, &"bleed_rate"), 0.75, 0.0001, "stage 1 stays")
	var combat: CombatTuning = load("res://content/rules/combat.tres") as CombatTuning
	assert_almost(_v(&"mrk_black_veins", 2, &"bandage_time") * combat.bandage_s, combat.bandage_s_black_veins, 0.0001, "10 s x 1.3 = 13 s")


func test_cloven_hooves_sprint_8_percent_and_stone_footsteps_50_louder() -> void:
	assert_almost(_v(&"mrk_cloven_hooves", 1, &"sprint_speed"), 1.08)
	assert_almost(_v(&"mrk_cloven_hooves", 1, &"footstep_noise_stone"), 1.5)
	assert_almost(_v(&"mrk_cloven_hooves", 2, &"kick_knockdown"), 1.0)
	assert_almost(_v(&"mrk_cloven_hooves", 1, &"kick_knockdown"), 1.0)
	assert_almost(_v(&"mrk_cloven_hooves", 2, &"hides_hooves_in_boots"), 0.0, 0.0001, "boots no longer hide them")


func test_sootfinger_lockpicking_30_percent_faster_prints() -> void:
	assert_almost(_v(&"mrk_sootfinger", 1, &"lockpick_time"), 0.7)
	assert_almost(_v(&"mrk_sootfinger", 1, &"black_prints"), 1.0)
	assert_almost(_v(&"mrk_sootfinger", 2, &"prints_are_evidence"), 1.0)


func test_goat_eyes_night_sight_improves_at_stage2() -> void:
	assert_almost(_v(&"mrk_goat_eyes", 1, &"night_sight"), 1.0)
	assert_almost(_v(&"mrk_goat_eyes", 2, &"night_sight"), 1.5)
	assert_almost(_v(&"mrk_goat_eyes", 2, &"eyes_reflect_light"), 1.0)


func test_exposure_distances_and_slots_of_table_5() -> void:
	assert_almost(defs[&"mrk_black_veins"].exposure_distance, 4.0)
	assert_almost(defs[&"mrk_cloven_hooves"].exposure_distance, 10.0)
	assert_almost(defs[&"mrk_goat_eyes"].exposure_distance, 6.0)
	assert_eq(defs[&"mrk_cloven_hooves"].hidden_by_slot, &"feet")
	assert_eq(defs[&"mrk_black_veins"].hidden_by_slot, &"hands")
	assert_eq(defs[&"mrk_goat_eyes"].hidden_by_slot, &"head")
	assert_almost(defs[&"mrk_goat_eyes"].light_needed, 0.35, 0.0001, "lit means light level 0.35")


func test_product_over_marks() -> void:
	var marks: Dictionary[StringName, int] = {&"mrk_black_veins": 2, &"mrk_sootfinger": 1}
	assert_almost(MarkRules.product(marks, defs, &"melee_damage"), 1.1)
	assert_almost(MarkRules.product(marks, defs, &"lockpick_time"), 0.7)
	assert_almost(MarkRules.product(marks, defs, &"sprint_speed"), 1.0)


func test_random_mark_a_trait_you_lack() -> void:
	var marks: Dictionary[StringName, int] = {&"mrk_black_veins": 1}
	var seen: Dictionary[StringName, bool] = {}
	for pick: int in range(3):
		var g: Dictionary = MarkRules.random_grant(marks, defs, pick)
		assert_ne(g["id"], &"mrk_black_veins")
		assert_eq(g["stage"], 1)
		seen[g["id"]] = true
	assert_eq(seen.size(), 3, "every lacking mark can come up")


func test_random_mark_all_held_deepens_the_stage_1_one() -> void:
	var marks: Dictionary[StringName, int] = {&"mrk_black_veins": 2, &"mrk_cloven_hooves": 2, &"mrk_sootfinger": 1, &"mrk_goat_eyes": 2}
	var g: Dictionary = MarkRules.random_grant(marks, defs, 7)
	assert_eq(g["id"], &"mrk_sootfinger")
	assert_eq(g["stage"], 2)


func test_random_mark_none_to_give() -> void:
	var marks: Dictionary[StringName, int] = {&"mrk_black_veins": 2, &"mrk_cloven_hooves": 2, &"mrk_sootfinger": 2, &"mrk_goat_eyes": 2}
	assert_eq(MarkRules.random_grant(marks, defs, 3)["id"], &"")


func test_mark_of_sin() -> void:
	assert_eq(MarkRules.mark_of_sin(Enums.Sin.PRIDE, defs).id, &"mrk_goat_eyes")
