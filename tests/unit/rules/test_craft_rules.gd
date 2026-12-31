extends TestCase
## The potions' arithmetic and their content (studio/craft/plan.md section 1).


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _recipe(id: StringName) -> RecipeDef:
	return Content.recipe(id)


func test_a_missed_step_halves_the_yield_or_makes_it_weak() -> void:
	var share: float = Craft.tuning().weak_share
	assert_eq([CraftRules.yield_of(2, 0, share), CraftRules.yield_of(2, 1, share), CraftRules.yield_of(2, 3, share)], [2, 1, 1])
	assert_eq([CraftRules.yield_of(1, 0, share), CraftRules.yield_of(1, 1, share)], [1, 1])
	assert_false(CraftRules.is_weak(2, 3, share), "half of two is one, a whole one")
	assert_true(CraftRules.is_weak(1, 1, share))
	assert_false(CraftRules.is_weak(1, 0, share))
	assert_eq([CraftRules.amount(20, true, share), CraftRules.amount(5, true, share), CraftRules.amount(1, true, share)], [10, 2, 1])


func test_weak_ones_are_used_last() -> void:
	assert_false(CraftRules.takes_weak(1, 2))
	assert_true(CraftRules.takes_weak(1, 1))
	assert_false(CraftRules.takes_weak(0, 0))
	assert_eq(CraftRules.weak_held(5, 2), 2, "never more than carried")


func test_hours_and_regrowth() -> void:
	assert_true(CraftRules.in_hours(5.0, 5.0, 7.0))
	assert_false(CraftRules.in_hours(7.0, 5.0, 7.0))
	assert_true(CraftRules.in_hours(2.0, 20.0, 4.0))
	assert_false(CraftRules.in_hours(12.0, 20.0, 4.0))
	assert_true(CraftRules.in_hours(12.0, 0.0, 0.0))
	var picked: Dictionary[StringName, int] = {&"a": 3}
	assert_false(CraftRules.is_grown(picked, &"a", 4, 2))
	assert_true(CraftRules.is_grown(picked, &"a", 5, 2))
	assert_true(CraftRules.is_grown(picked, &"b", 3, 2))


func test_brewing_takes_the_ingredients_and_counts_the_weak() -> void:
	var rec: RecipeDef = _recipe(&"rec_poultice")
	Game.add_item(&"ing_yarrow", 2)
	assert_eq(Craft.lacking(rec), {&"ing_honey": 1} as Dictionary[StringName, int])
	assert_false(Craft.take_inputs(rec))
	assert_eq(Craft.held(&"ing_yarrow"), 2, "nothing taken")
	Game.add_item(&"ing_honey", 2)
	assert_true(Craft.take_inputs(rec))
	assert_eq(Craft.finish(rec, 0), 1)
	assert_eq(Craft.weak_count(&"alc_poultice"), 0)
	assert_true(Craft.take_inputs(rec))
	assert_eq(Craft.finish(rec, 2), 1)
	assert_eq([Craft.held(&"alc_poultice"), Craft.weak_count(&"alc_poultice")], [2, 1])
	assert_eq(Craft.finish(_recipe(&"rec_silver_wax"), 1), 1, "half of two")
	assert_eq(Craft.weak_count(&"alc_silver_wax"), 0)


func test_the_four_recipes_and_their_things() -> void:
	for id: StringName in [&"rec_silver_wax", &"rec_poultice", &"rec_hemlock", &"rec_tincture"]:
		var rec: RecipeDef = _recipe(id)
		assert_not_null(rec, str(id))
		var things: Array = rec.inputs.keys()
		things.append(rec.output_id)
		for item_id: StringName in things:
			var item: ItemDef = Content.item(item_id)
			assert_not_null(item, str(item_id))
			assert_ne(tr(item.name_key), String(item.name_key))
			assert_ne(tr(item.desc_key), String(item.desc_key))
		for half: String in ["IN", "DOES"]:
			var key: String = "FORMULA_%s_%s" % [String(id).to_upper(), half]
			assert_ne(tr(key), key)
		assert_false(Content.item(rec.output_id).use_kind == &"", "%s can be used" % rec.output_id)


func test_the_herbalist_sells_them_and_a_page_once() -> void:
	var shop: ShopDef = Shop.def(&"shop_herbalist")
	var prices: Dictionary = {&"ing_beeswax": 2, &"ing_honey": 1, &"ing_yarrow": 1, &"rec_hemlock": 2, &"rec_tincture": 2}
	for good: StringName in prices:
		var offer: ShopOffer = Shop.offer_of(shop, good)
		assert_not_null(offer, str(good))
		assert_eq(offer.price, prices[good], str(good))
		assert_ne(tr(Shop.name_key(offer)), String(Shop.name_key(offer)))
	var page: ShopOffer = Shop.offer_of(shop, &"rec_hemlock")
	assert_true(Shop.offered(shop, page))
	Game.state.player.pennies = 5
	assert_true(Shop.buy(shop, page, page.price))
	assert_eq(Craft.known(), [&"rec_hemlock"] as Array[StringName])
	assert_eq(Game.state.player.pennies, 3)
	assert_false(Shop.offered(shop, page), "sold once")
	assert_false(Shop.offers_now(shop).has(page))
