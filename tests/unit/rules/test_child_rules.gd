extends TestCase
## The rules for children (game-design.md 12.3; studio/village/plan-children.md), pure.

const R = VillageRules.Reaction


func _def(age: Enums.AgeGroup, years: int = 0, infant: bool = false, can_lust: bool = false) -> ActorDef:
	var d: ActorDef = ActorDef.new()
	d.age_group = age
	d.age_years = years
	d.infant = infant
	d.can_lust = can_lust
	return d


func test_a_child_is_protected_unless_the_setting_allows_it() -> void:
	var kid: ActorDef = _def(Enums.AgeGroup.CHILD, 9)
	assert_true(ChildRules.protected(kid, false, false), "off")
	assert_false(ChildRules.protected(kid, true, false), "on")
	assert_true(ChildRules.protected(kid, true, true), "a store version locks it off")
	assert_false(ChildRules.protected(_def(Enums.AgeGroup.ADULT, 30), false, true), "a grown person never")
	assert_false(ChildRules.protected(_def(Enums.AgeGroup.NOT_HUMAN), false, false))


func test_an_infant_is_protected_in_either_position() -> void:
	var baby: ActorDef = _def(Enums.AgeGroup.CHILD, 0, true)
	assert_true(ChildRules.protected(baby, false, false))
	assert_true(ChildRules.protected(baby, true, false))


func test_from_seven_years_a_child_is_a_witness() -> void:
	assert_false(ChildRules.counts_as_witness(_def(Enums.AgeGroup.CHILD, 6)))
	assert_true(ChildRules.counts_as_witness(_def(Enums.AgeGroup.CHILD, 7)))
	assert_false(ChildRules.counts_as_witness(_def(Enums.AgeGroup.CHILD)), "age not said")
	assert_false(ChildRules.counts_as_witness(_def(Enums.AgeGroup.CHILD, 9, true)))
	assert_true(ChildRules.counts_as_witness(_def(Enums.AgeGroup.ADULT)))


func test_age_and_age_group_agree() -> void:
	assert_eq(ChildRules.age_error(_def(Enums.AgeGroup.CHILD, 16)), "")
	assert_eq(ChildRules.age_error(_def(Enums.AgeGroup.ADULT, 17)), "")
	assert_eq(ChildRules.age_error(_def(Enums.AgeGroup.ADULT, 0)), "", "unknown")
	assert_ne(ChildRules.age_error(_def(Enums.AgeGroup.ADULT, 16)), "")
	assert_ne(ChildRules.age_error(_def(Enums.AgeGroup.CHILD, 17)), "")
	assert_ne(ChildRules.age_error(_def(Enums.AgeGroup.ADULT, 0, true)), "", "a grown infant")


func test_only_a_grown_flagged_person_may_be_the_object_of_lust() -> void:
	assert_true(CedeRules.lust_target_allowed(_def(Enums.AgeGroup.ADULT, 30, false, true)))
	assert_false(CedeRules.lust_target_allowed(_def(Enums.AgeGroup.CHILD, 16, false, true)))
	assert_false(CedeRules.lust_target_allowed(_def(Enums.AgeGroup.NOT_HUMAN, 0, false, true)))
	assert_false(CedeRules.lust_target_allowed(_def(Enums.AgeGroup.ADULT, 15, false, true)), "a wrong file")
	assert_false(CedeRules.lust_target_allowed(_def(Enums.AgeGroup.ADULT, 30)), "not flagged")
	assert_false(CedeRules.lust_target_allowed(null))


func test_a_child_does_nothing_beyond_running() -> void:
	for next: VillageRules.Reaction in [R.CALL_WATCH, R.FOLLOW, R.ORDER, R.MUSTER, R.FIGHT, R.FLEE]:
		assert_eq(VillageRules.for_child(next), R.FLEE, "%d" % next)
	for next: VillageRules.Reaction in [R.NONE, R.LISTEN, R.STARE, R.AVOID]:
		assert_eq(VillageRules.for_child(next), next, "%d" % next)
