class_name PriceRules
extends RefCounted
## What a thing costs (game-design.md 6, 15; studio/talk/plan.md). Pure: values in, values out.

const ECONOMY_PATH: String = "res://content/rules/economy.tres"


static func status_factor(status: int, economy: EconomyTuning) -> float:
	var factor: float = economy.status_price_factor.get(status, 1.0)
	return factor


## A price times a factor, in whole pennies, never free.
static func price(list_price: int, factor: float) -> int:
	return maxi(roundi(float(list_price) * factor), 1)


## The price of a forced sale: the offer's own, or today's price by the factor. Never above today's price.
static func forced(today: int, factor: float, own_price: int) -> int:
	return mini(own_price, today) if own_price > 0 else price(today, factor)
