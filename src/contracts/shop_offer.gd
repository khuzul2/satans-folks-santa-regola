class_name ShopOffer
extends Resource
## One row of a counter (studio/talk/plan.md "Trade inside a talk"): a thing, a weapon or a service.

@export var item_id: StringName = &""                # what goes into the pockets
@export var weapon_id: StringName = &""              # given too if not yet owned; alone, the row goes once it is owned
@export var service: StringName = &""                # &"heal", or empty
@export var recipe_id: StringName = &""              # a formula's page: learned when bought, gone once it is known
@export var name_key: StringName = &""               # empty = the name of the item or the weapon
@export var count: int = 1
@export var price: int = 0                           # pennies, list price
@export var forced_price: int = 0                    # pennies when Avarice forces the sale; 0 = by the factor of economy.tres
@export var stock: int = 0                           # how many there are; 0 = without end
@export var restock_cycles: int = 0                  # days after the first sale until the stock is full again
