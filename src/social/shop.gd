class_name Shop
extends RefCounted
## The counters of the village (studio/talk/plan.md "Trade inside a talk"): what is offered today, at what price, what a sale
## gives and what is left in stock. What is sold out is in RunState.shop_sold, so it saves.

const HEAL: StringName = &"heal"


static func economy() -> EconomyTuning:
	return load(PriceRules.ECONOMY_PATH) as EconomyTuning


static func def(shop_id: StringName) -> ShopDef:
	return Content.get_def(shop_id) as ShopDef if Content.has_def(shop_id) else null


## What names the good of a row: the item, else the weapon, else the page, else the service.
static func good_of(offer: ShopOffer) -> StringName:
	if offer.item_id != &"":
		return offer.item_id
	if offer.recipe_id != &"":
		return offer.recipe_id
	return offer.weapon_id if offer.weapon_id != &"" else offer.service


static func offer_of(shop: ShopDef, good: StringName) -> ShopOffer:
	for o: ShopOffer in shop.offers:
		if good_of(o) == good:
			return o
	return null


static func stock_key(shop_id: StringName, offer: ShopOffer) -> StringName:
	return StringName("%s:%s" % [shop_id, good_of(offer)])


## How many are left; -1 = without end.
static func left(shop_id: StringName, offer: ShopOffer) -> int:
	if offer.stock <= 0:
		return -1
	var key: StringName = stock_key(shop_id, offer)
	if restocked(key, offer.restock_cycles):
		return offer.stock
	var gone: int = Game.state.run.shop_sold.get(key, 0)
	return maxi(offer.stock - gone, 0)


## True when nothing is gone under this key, or the days it takes to come back have passed.
static func restocked(key: StringName, cycles: int) -> bool:
	var sold_day: Dictionary[StringName, int] = Game.state.run.shop_sold_day
	return not sold_day.has(key) or Clock.day() >= sold_day[key] + cycles


## One is gone: sold, or taken.
static func count_gone(key: StringName, cycles: int) -> void:
	var run: RunState = Game.state.run
	if restocked(key, cycles):
		run.shop_sold[key] = 0
		run.shop_sold_day[key] = Clock.day()
	var gone: int = run.shop_sold.get(key, 0)
	run.shop_sold[key] = gone + 1


static func refuses(shop: ShopDef) -> bool:
	return Soul.status() <= shop.refuses_at_status


static func offered(shop: ShopDef, offer: ShopOffer) -> bool:
	if offer.weapon_id != &"" and offer.item_id == &"" and Arsenal.is_owned(offer.weapon_id):
		return false
	if offer.item_id != &"" and Content.has_def(offer.item_id) and Content.item(offer.item_id).worn_slot != &"" \
			and Game.has_item(offer.item_id):
		return false
	if offer.recipe_id != &"" and Craft.known().has(offer.recipe_id):
		return false
	if offer.service == HEAL and Game.state.player.wound_points <= 0:
		return false
	return left(shop.id, offer) != 0


static func offers_now(shop: ShopDef) -> Array[ShopOffer]:
	var out: Array[ShopOffer] = []
	if refuses(shop):
		return out
	for o: ShopOffer in shop.offers:
		if offered(shop, o):
			out.append(o)
	return out


## `seller`: a rumour about them lowers what they ask.
static func price_today(offer: ShopOffer, seller: StringName = &"") -> int:
	return PriceRules.price(offer.price, PriceRules.status_factor(Soul.status(), economy()) * Rumours.price_factor(seller))


static func forced_today(offer: ShopOffer, seller: StringName = &"") -> int:
	return PriceRules.forced(price_today(offer, seller), economy().avarice_trade_price_factor, offer.forced_price)


static func name_key(offer: ShopOffer) -> StringName:
	if offer.name_key != &"":
		return offer.name_key
	if offer.item_id != &"":
		return Content.item(offer.item_id).name_key
	if offer.recipe_id != &"":
		return Content.recipe(offer.recipe_id).name_key
	return Content.weapon(offer.weapon_id).name_key


## Takes the money and hands the thing over. False = too poor, nothing changed.
static func buy(shop: ShopDef, offer: ShopOffer, cost: int) -> bool:
	if not Game.change_pennies(-cost):
		return false
	if offer.stock > 0:
		count_gone(stock_key(shop.id, offer), offer.restock_cycles)
	grant(offer)
	return true


## What a row gives, bought or taken. Worn things go straight on; weapons go to the Arsenal.
static func grant(offer: ShopOffer) -> void:
	if offer.recipe_id != &"":
		Craft.learn(offer.recipe_id)
		return
	if offer.weapon_id != &"" and not Arsenal.is_owned(offer.weapon_id):
		var extra: Dictionary = {}
		if offer.item_id != &"":
			extra[offer.item_id] = offer.count
		Arsenal.take(offer.weapon_id, extra)
		return
	if offer.item_id == &"":
		return
	Game.add_item(offer.item_id, offer.count)
	var slot: StringName = Content.item(offer.item_id).worn_slot if Content.has_def(offer.item_id) else &""
	if slot != &"":
		Game.state.player.equipped[slot] = offer.item_id
