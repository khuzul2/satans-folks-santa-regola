class_name TestStandingRules
extends TestCase
## GD 6: standing in hundredths, Status rounding, price modifiers, behaviour by Status.

var t: StandingTuning = load("res://content/rules/standing.tres") as StandingTuning


func test_status_rounding_rows() -> void:
	var rows: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(49, 0), Vector2i(50, 0), Vector2i(51, 1), Vector2i(100, 1),
		Vector2i(149, 1), Vector2i(150, 1), Vector2i(151, 2), Vector2i(200, 2),
		Vector2i(-49, 0), Vector2i(-50, 0), Vector2i(-51, -1), Vector2i(-100, -1),
		Vector2i(-150, -1), Vector2i(-151, -2), Vector2i(-200, -2),
	]
	for row: Vector2i in rows:
		assert_eq(StandingRules.status_of(row.x), row.y, "standing %d" % row.x)


func test_halves_round_toward_zero() -> void:
	assert_eq(StandingRules.status_of(50), 0, "+0.5")
	assert_eq(StandingRules.status_of(-50), 0, "-0.5")
	assert_eq(StandingRules.status_of(150), 1, "+1.5")
	assert_eq(StandingRules.status_of(-150), -1, "-1.5")


func test_ten_steps_of_minus_point_one_land_on_minus_one() -> void:
	var h: int = 0
	for i: int in range(10):
		h = StandingRules.add(h, -10, t)
	assert_eq(h, -100)
	assert_eq(StandingRules.status_of(h), -1)


func test_standing_is_clamped() -> void:
	assert_eq(StandingRules.add(190, 25, t), 200)
	assert_eq(StandingRules.add(-190, -50, t), -200)
	assert_eq(StandingRules.add(200, -400, t), -200, "child murder: to -2.0 at once")


func test_price_modifier_rows() -> void:
	assert_eq(StandingRules.price_percent(2, t), -25)
	assert_eq(StandingRules.price_percent(1, t), -10)
	assert_eq(StandingRules.price_percent(0, t), 0)
	assert_eq(StandingRules.price_percent(-1, t), 25)
	assert_eq(StandingRules.price_percent(-2, t), 25, "decided: at the inn, where trade is not refused")


func test_adjusted_prices() -> void:
	assert_eq(StandingRules.adjusted_price(100, 2, t), 75)
	assert_eq(StandingRules.adjusted_price(100, 1, t), 90)
	assert_eq(StandingRules.adjusted_price(100, 0, t), 100)
	assert_eq(StandingRules.adjusted_price(100, -1, t), 125)
	assert_eq(StandingRules.adjusted_price(5, -1, t), 6)
	assert_eq(StandingRules.adjusted_price(5, 2, t), 4)
	assert_eq(StandingRules.adjusted_price(1, 2, t), 1, "never below 1 penny")
	assert_eq(StandingRules.adjusted_price(0, 2, t), 0)


func test_behaviour_by_status() -> void:
	assert_true(StandingRules.villagers_lie_to_inquisition(2, t))
	assert_false(StandingRules.villagers_lie_to_inquisition(1, t))
	assert_true(StandingRules.warnings_before_patrols(1, t))
	assert_false(StandingRules.warnings_before_patrols(0, t))
	assert_false(StandingRules.doors_locked_by_day(0, t))
	assert_true(StandingRules.doors_locked_by_day(-1, t))
	assert_true(StandingRules.watchmen_follow(-1, t))
	assert_false(StandingRules.trade_refused_outside_inn(-1, t))
	assert_true(StandingRules.trade_refused_outside_inn(-2, t))
	assert_false(StandingRules.attacked_on_sight_after_dusk(-1, t))
	assert_true(StandingRules.attacked_on_sight_after_dusk(-2, t))


func test_scapegoat() -> void:
	assert_false(StandingRules.scapegoat_triggers(-150, false, false, t), "-1.5 is still Status -1")
	assert_true(StandingRules.scapegoat_triggers(-151, false, false, t))
	assert_true(StandingRules.scapegoat_triggers(-200, false, false, t))
	assert_false(StandingRules.scapegoat_triggers(-200, true, false, t), "once per run")
	assert_false(StandingRules.scapegoat_triggers(-200, false, true, t), "never after a child's murder")
	assert_eq(t.scapegoat_reset_hundredths, -100)
	assert_almost(t.pillory_s, 60.0)


func test_consecrated_ground_and_priest() -> void:
	assert_eq(StandingRules.consecrated_reaction(5, t), 0)
	assert_eq(StandingRules.consecrated_reaction(6, t), 1)
	assert_eq(StandingRules.consecrated_reaction(11, t), 1)
	assert_eq(StandingRules.consecrated_reaction(12, t), 2)
	assert_almost(StandingRules.holy_stamina_regen_multiplier(12, true, t), 0.5)
	assert_almost(StandingRules.holy_stamina_regen_multiplier(11, true, t), 1.0)
	assert_almost(StandingRules.holy_stamina_regen_multiplier(12, false, t), 1.0)
	assert_true(StandingRules.priest_senses(6, 6.0, t))
	assert_false(StandingRules.priest_senses(5, 1.0, t))
	assert_false(StandingRules.priest_senses(6, 6.1, t))


func test_misc_numbers() -> void:
	assert_eq(t.watchman_fine, 4)
	assert_almost(t.blood_wash_rain_s, 60.0)
