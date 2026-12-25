extends TestCase
## M3-05: what a person of the village does with what they see (game-design.md 6, 7, 8.6), row by row.

const R = VillageRules.Reaction
const C = VillageRules.Cause

var _d: DetectionTuning = load("res://content/rules/detection.tres") as DetectionTuning
var _v: VillageTuning = load(VillageTuning.PATH) as VillageTuning


func _decide(cause: VillageRules.Cause, s: float, sees: bool, watch: bool, flags: int = 0, status: int = 0, dark: bool = false) -> VillageRules.Reaction:
	return VillageRules.decide(cause, s, sees, watch, flags, status, dark, _d)


func test_the_thresholds_of_suspicion() -> void:
	assert_eq(_decide(C.SIGHT, 0.0, true, false), R.NONE)
	assert_eq(_decide(C.SIGHT, 39.9, true, false), R.NONE)
	assert_eq(_decide(C.SIGHT, 40.0, true, false), R.STARE)
	assert_eq(_decide(C.NOISE, 40.0, false, false), R.LISTEN)
	assert_eq(_decide(C.NOISE, 39.0, false, false), R.NONE)


func test_at_100_each_acts_by_role() -> void:
	var blade: int = DetectionRules.G_DRAWN_WEAPON_NIGHT
	assert_eq(_decide(C.SIGHT, 100.0, true, true, blade, 0, true), R.ORDER)
	assert_eq(_decide(C.SIGHT, 100.0, true, false, blade, 0, true), R.FLEE)
	assert_eq(_decide(C.SIGHT, 100.0, true, false, DetectionRules.G_TRESPASSING), R.CALL_WATCH)
	assert_eq(_decide(C.SIGHT, 100.0, true, true), R.STARE, "nothing wrong to be seen: no order")


func test_blows_and_killings() -> void:
	for cause: VillageRules.Cause in [C.STRUCK, C.KILLING] as Array[VillageRules.Cause]:
		assert_eq(_decide(cause, 0.0, true, false), R.FLEE)
		assert_eq(_decide(cause, 0.0, true, true), R.FIGHT)


func test_status_by_day_and_after_dusk() -> void:
	assert_eq(_decide(C.SIGHT, 0.0, true, true, 0, -1), R.FOLLOW)
	assert_eq(_decide(C.SIGHT, 0.0, true, true, 0, -1, true), R.NONE)
	assert_eq(_decide(C.SIGHT, 0.0, true, false, 0, -1), R.NONE)
	assert_eq(_decide(C.SIGHT, 0.0, true, false, 0, -2, true), R.FIGHT)
	assert_eq(_decide(C.SIGHT, 0.0, true, false, 0, -2), R.NONE)
	assert_true(VillageRules.locks_by_day(-1, Enums.Phase.DAY))
	assert_false(VillageRules.locks_by_day(0, Enums.Phase.DAY))
	assert_false(VillageRules.locks_by_day(-1, Enums.Phase.NIGHT))


func test_resisting_the_order() -> void:
	var blade: int = DetectionRules.G_DRAWN_WEAPON_NIGHT
	assert_false(VillageRules.resists(blade, _v.order_grace_s - 0.1, 2.0, _v))
	assert_true(VillageRules.resists(blade, _v.order_grace_s, 2.0, _v))
	assert_false(VillageRules.resists(blade, _v.order_grace_s, _v.order_reach_m + 0.1, _v))
	assert_false(VillageRules.resists(DetectionRules.G_BLOODY, 100.0, 2.0, _v), "nobody can put blood away")


func test_who_is_of_the_village_and_gets_a_burial() -> void:
	assert_true(VillageRules.of_the_village(&"amb_03"))
	assert_true(VillageRules.of_the_village(&"npc_baker"))
	assert_true(VillageRules.of_the_village(&"en_villager#4"))
	assert_false(VillageRules.of_the_village(&"en_brigand#2"))
	assert_false(VillageRules.of_the_village(&"en_wolf_timber#2"))
	assert_eq(BurialRules.kind_of(&"amb_03"), BurialRules.Kind.VILLAGER)
	assert_eq(BurialRules.kind_of(&"npc_baker"), BurialRules.Kind.VILLAGER)
	assert_eq(BurialRules.kind_of(&"en_watchman#1"), BurialRules.Kind.OTHER)


func test_a_fact_is_passed_on_once() -> void:
	var a: Array[StringName] = [&"murder:amb_02"]
	var b: Array[StringName] = []
	assert_eq(VillageRules.untold(a).size(), 1)
	assert_true(VillageRules.tell(a, b, &"murder:amb_02"))
	assert_true(b.has(&"murder:amb_02"))
	assert_eq(VillageRules.untold(a).size(), 0)
	assert_eq(VillageRules.untold(b).size(), 0)
	assert_false(VillageRules.tell(a, b, &"murder:amb_02"))


func test_only_an_unseen_killing_books_the_found_body() -> void:
	assert_true(VillageRules.body_found_books(0.0))
	assert_false(VillageRules.body_found_books(1.0))
