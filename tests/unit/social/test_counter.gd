extends TestCase
## Trade inside a talk without a scene (studio/talk/plan.md): prices, stock, the forced sale and the herbalist's healing.

var _reasons: Array[StringName] = []


func before_each() -> void:
	Game.new_game(1)
	_reasons.clear()
	assert_eq(TalkFixture.load_all(), [] as Array[String])


func after_each() -> void:
	TalkFixture.unload()
	Game.new_game(1)


func _talk(id: StringName = &"dlg_test_smith") -> Talk:
	var t: Talk = Talk.new(TalkFixture.def(id))
	t.closed.connect(func(r: StringName) -> void: _reasons.append(r))
	t.begin()
	return t


func _row(t: Talk, name_key: StringName) -> int:
	return t.line.choice_keys.find(name_key)


func _status(status: int) -> void:
	Game.state.run.standing_hundredths = status * 100


func _economy() -> EconomyTuning:
	return load(PriceRules.ECONOMY_PATH) as EconomyTuning


func test_a_new_game_has_the_money_and_rent_of_the_economy_file() -> void:
	var e: EconomyTuning = _economy()
	assert_eq(e.start_pennies, 12, "GD 15")
	assert_eq(Game.state.player.pennies, e.start_pennies)
	assert_eq(Game.state.player.rent_paid_until, e.rent_prepaid_nights - 1)
	assert_eq(PlayerState.new().pennies, e.start_pennies, "the default of a save agrees")
	assert_eq(e.heal_herbalist_price, Shop.offer_of(Shop.def(&"shop_herbalist"), Shop.HEAL).price)
	var standing: StandingTuning = load(Soul.STANDING_TUNING_PATH) as StandingTuning
	for status: int in range(-2, 3):
		assert_almost(PriceRules.status_factor(status, e), ModifierRules.status_price(status, standing), 0.0001, "Status %d" % status)


func test_the_price_of_each_thing_at_each_status() -> void:
	var smith: ShopDef = Shop.def(&"shop_blacksmith")
	var crossbow: ShopOffer = Shop.offer_of(smith, &"wpn_crossbow")
	var gloves: ShopOffer = Shop.offer_of(smith, &"itm_gloves")
	var expected: Dictionary[int, Array] = {2: [23, 4], 1: [27, 5], 0: [30, 5], -1: [38, 6]}
	for status: int in expected:
		_status(status)
		assert_eq([Shop.price_today(crossbow), Shop.price_today(gloves)], expected[status], "Status %d" % status)
		assert_eq(Shop.forced_today(crossbow), 10, "the crossbow's own forced price")
	_status(-1)
	assert_eq(Shop.forced_today(gloves), 3, "half of today's 6")
	assert_eq(PriceRules.price(1, 0.5), 1, "never free")


func test_the_counter_lists_the_goods_and_buying_keeps_it_open() -> void:
	Game.state.player.pennies = 100
	var t: Talk = _talk()
	assert_true(t.line.counter)
	assert_eq(t.line.choice_keys, [&"WPN_CROSSBOW_NAME", &"ITEM_GLOVES_NAME", &"PROJ_BOLT_NAME",
			&"PROJ_THROWING_KNIFE_NAME", &"ITEM_FILINGS_NAME", &"SHOP_LEAVE"] as Array[StringName])
	assert_eq(t.line.prices, [30, 5, 3, 4, 4] as Array[int])
	assert_eq(t.line.counts, [1, 1, 5, 1, 1] as Array[int])
	assert_eq(t.line.row_text(2), "Bolt (5): 3 pennies")
	assert_eq(t.line.row_text(5), "That is all.")
	t.choose(_row(t, &"PROJ_BOLT_NAME"))
	assert_eq(Game.state.player.items.get(&"itm_bolt"), 5)
	assert_eq(Game.state.player.pennies, 97)
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_GOODS", "the counter stays")
	assert_eq(t.selected, 2, "on the same row")
	t.choose(_row(t, &"ITEM_GLOVES_NAME"))
	assert_eq(Game.state.player.equipped.get(&"hands"), &"itm_gloves", "worn goods go straight on")
	assert_eq(_row(t, &"ITEM_GLOVES_NAME"), -1, "one pair is enough")
	t.choose(_row(t, &"PROJ_THROWING_KNIFE_NAME"))
	assert_true(Arsenal.is_owned(&"wpn_throwing_knife"), "the first knife can be thrown")
	assert_eq(Game.state.player.items.get(&"itm_throwing_knife"), 1)
	t.choose(_row(t, &"PROJ_THROWING_KNIFE_NAME"))
	assert_eq(Game.state.player.items.get(&"itm_throwing_knife"), 2)
	t.choose(_row(t, &"WPN_CROSSBOW_NAME"))
	assert_true(Arsenal.is_owned(&"wpn_crossbow"))
	assert_eq(_row(t, &"WPN_CROSSBOW_NAME"), -1, "an owned weapon is not offered")
	assert_eq(Game.state.player.pennies, 97 - 5 - 4 - 4 - 30)
	t.choose(_row(t, &"SHOP_LEAVE"))
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_AGAIN")


func test_the_garlic_is_one_in_stock_every_two_days() -> void:
	Game.state.player.pennies = 100
	Game.state.time.day = 3
	var t: Talk = _talk(&"dlg_test_herbalist")
	var rest: Array[StringName] = [&"ITEM_BEESWAX_NAME", &"ITEM_HONEY_NAME", &"ITEM_YARROW_NAME", &"SHOP_PAGE_HEMLOCK",
			&"SHOP_PAGE_TINCTURE", &"SHOP_LEAVE"]                      # what she has without end, and the two pages
	var all: Array[StringName] = [&"ITEM_GARLIC_NAME"]
	all.append_array(rest)
	assert_eq(t.line.choice_keys, all, "unhurt: no healing to sell")
	t.choose(0)
	assert_eq(Game.state.player.items.get(&"itm_garlic"), 1)
	assert_eq(t.line.choice_keys, rest, "sold out")
	var saved: Dictionary = JSON.parse_string(Game.state.to_json())
	Game.state = GameState.from_dict(saved)
	for day: int in [3, 4]:
		Game.state.time.day = day
		assert_eq(_talk(&"dlg_test_herbalist").line.choice_keys, rest, "still sold out after a load, day %d" % day)
	Game.state.time.day = 5
	assert_eq(_talk(&"dlg_test_herbalist").line.choice_keys[0], &"ITEM_GARLIC_NAME", "back")


func test_a_save_from_before_the_shops_has_full_stock_and_no_thefts() -> void:
	var old: GameState = GameState.from_json(FileAccess.get_file_as_string("res://tests/golden/saves/valley_v1.json"))
	assert_true(old.run.shop_sold.is_empty() and old.run.shop_sold_day.is_empty() and old.run.thefts.is_empty())


func test_a_shop_refuses_at_status_minus_two_but_the_inn_does_not() -> void:
	_status(-2)
	var t: Talk = _talk()
	assert_eq(t.line.choice_keys, [&"SHOP_LEAVE"] as Array[StringName], "the smith sells nothing")
	assert_true(Shop.offers_now(Shop.def(&"shop_herbalist")).is_empty())
	var inn: Array[ShopOffer] = Shop.offers_now(Shop.def(&"shop_innkeeper"))
	assert_eq(inn.size(), 2, "the inn serves anybody")
	assert_eq([Shop.price_today(inn[0]), Shop.price_today(inn[1])], [5, 1])


func test_too_poor_leads_to_the_poor_node_and_avarice_buys_at_the_forced_price() -> void:
	Game.state.player.pennies = 12
	var t: Talk = _talk()
	t.choose(_row(t, &"WPN_CROSSBOW_NAME"))
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_TOO_DEAR")
	assert_eq(Game.state.player.pennies, 12)
	assert_eq(t.line.cede_sin, int(Enums.Sin.AVARICE))
	var r: CedeResult = t.cede()
	assert_true(r.ok)
	assert_true(Arsenal.is_owned(&"wpn_crossbow"))
	assert_eq(Game.state.player.pennies, 2, "the forced price of 10")
	assert_eq(Soul.sin_value(Enums.Sin.AVARICE), 1)
	assert_false(Soul.is_effect_active(CedeRules.AVARICE_SURGE), "the surge was this sale")
	assert_true(Game.state.run.effects.any(func(e: Dictionary) -> bool: return str(e["id"]) == Soul.PENDING_THEFT),
			"the theft will be found")
	assert_true(Game.flag(&"test_forced_sale"))
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_GOODS")


func test_there_is_no_forced_sale_without_the_forced_price() -> void:
	Game.state.player.pennies = 9
	var t: Talk = _talk()
	t.choose(_row(t, &"WPN_CROSSBOW_NAME"))
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_TOO_DEAR")
	assert_eq(t.line.cede_sin, -1)
	assert_false(t.cede().ok)
	assert_false(Arsenal.is_owned(&"wpn_crossbow"))
	assert_eq(Game.state.player.pennies, 9)


func test_what_was_too_dear_is_forgotten_over_a_load_and_after_leaving_the_node() -> void:
	Game.state.player.pennies = 12
	var t: Talk = _talk()
	t.choose(_row(t, &"WPN_CROSSBOW_NAME"))
	var loaded: Talk = Talk.new(TalkFixture.def(&"dlg_test_smith"))
	loaded.begin(&"too_dear")
	assert_eq(loaded.line.text_key, &"DLG_TEST_SMITH_TOO_DEAR")
	assert_eq(loaded.line.cede_sin, -1, "no temptation after a load")
	t.choose(0)
	assert_eq(t.line.text_key, &"DLG_TEST_SMITH_GOODS")
	assert_eq(t.line.cede_sin, -1)


func test_the_healing_takes_fifteen_seconds_and_is_paid_at_its_end() -> void:
	Game.state.player.wound_points = 4
	var t: Talk = _talk(&"dlg_test_herbalist")
	var served: Array[StringName] = []
	t.served.connect(func(s: StringName) -> void: served.append(s))
	t.choose(_row(t, &"SHOP_HEALING"))
	assert_eq(t.line.choice_keys, [&"SHOP_STOP"] as Array[StringName])
	t.tick(14.9)
	assert_eq([served.size(), Game.state.player.pennies], [0, 12])
	t.tick(0.2)
	assert_eq(served, [Shop.HEAL] as Array[StringName])
	assert_eq(Game.state.player.pennies, 6)
	assert_eq(t.line.text_key, &"DLG_TEST_HERBALIST_GOODS")


func test_leaving_the_healing_early_costs_nothing() -> void:
	Game.state.player.wound_points = 4
	for how: int in range(2):
		var t: Talk = _talk(&"dlg_test_herbalist")
		var served: Array[StringName] = []
		t.served.connect(func(s: StringName) -> void: served.append(s))
		t.choose(_row(t, &"SHOP_HEALING"))
		t.tick(10.0)
		if how == 0:
			t.confirm()                        # "enough"
		else:
			t.close(&"left")
		t.tick(10.0)
		assert_true(served.is_empty(), "not healed, way %d" % how)
		assert_eq(Game.state.player.pennies, 12, "nothing paid, way %d" % how)


func test_avarice_forces_the_healing_too() -> void:
	Game.state.player.wound_points = 4
	Game.state.player.pennies = 3
	var t: Talk = _talk(&"dlg_test_herbalist")
	t.choose(_row(t, &"SHOP_HEALING"))
	assert_true(t.cede().ok)
	assert_eq(t.line.choice_keys, [&"SHOP_STOP"] as Array[StringName])
	t.tick(15.1)
	assert_eq(Game.state.player.pennies, 0, "half of six")
