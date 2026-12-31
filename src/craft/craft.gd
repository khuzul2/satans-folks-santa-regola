class_name Craft
extends RefCounted
## Potions in the running game (game-design.md 9.1, studio/craft/plan.md): what the player knows, brews and uses. Statics over
## Game.state; the arithmetic is CraftRules'. Contract of CR-1, filled in there.


## The recipes known, in the order they were learned.
static func known() -> Array[StringName]:
	return Game.state.run.recipes


## Learns a recipe; nothing happens when it is known.
static func learn(recipe_id: StringName) -> void:
	if not Game.state.run.recipes.has(recipe_id):
		Game.state.run.recipes.append(recipe_id)


## What the player does not carry enough of for one brew: ingredient -> how many are missing. Empty = it can be brewed.
static func lacking(_recipe: RecipeDef) -> Dictionary[StringName, int]:
	return {}


## Takes the ingredients. False (and nothing taken) when something is lacking.
static func take_inputs(_recipe: RecipeDef) -> bool:
	return false


## The brew is done with `missed` missed steps: gives the product and returns how many.
static func finish(_recipe: RecipeDef, _missed: int) -> int:
	return 0


## Text key of why this cannot be used now, empty when it can.
static func can_use(_item_id: StringName) -> StringName:
	return &""


## Uses one of a carried item. False when it could not be.
static func use(_item_id: StringName) -> bool:
	return false
