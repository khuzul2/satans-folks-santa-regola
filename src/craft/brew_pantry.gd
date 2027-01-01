class_name BrewPantry
extends RefCounted
## What the bench asks of the recipes and the pockets: Craft and Content in the game. A test may hand in its own answers
## (and calls `reset` afterwards).

static var recipe_of: Callable = Callable()      # (id) -> RecipeDef
static var lacking_of: Callable = Callable()     # (recipe) -> Dictionary[StringName, int]
static var take_of: Callable = Callable()        # (recipe) -> bool
static var finish_of: Callable = Callable()      # (recipe, missed) -> int


static func reset() -> void:
	recipe_of = Callable()
	lacking_of = Callable()
	take_of = Callable()
	finish_of = Callable()


static func recipe(id: StringName) -> RecipeDef:
	if recipe_of.is_valid():
		var answer: RecipeDef = recipe_of.call(id)
		return answer
	return Content.recipe(id) if Content.has_def(id) else null


static func lacking(def: RecipeDef) -> Dictionary[StringName, int]:
	if lacking_of.is_valid():
		var answer: Dictionary[StringName, int] = lacking_of.call(def)
		return answer
	return Craft.lacking(def)


static func take(def: RecipeDef) -> bool:
	if take_of.is_valid():
		var ok: bool = take_of.call(def)
		return ok
	return Craft.take_inputs(def)


static func finish(def: RecipeDef, missed: int) -> int:
	if finish_of.is_valid():
		var made: int = finish_of.call(def, missed)
		return made
	return Craft.finish(def, missed)


## The recipes known that there is a definition for, in the order they were learned.
static func known() -> Array[RecipeDef]:
	var out: Array[RecipeDef] = []
	for id: StringName in Craft.known():
		var def: RecipeDef = recipe(id)
		if def != null:
			out.append(def)
	return out


## The name of a thing on the page; its id until there is a definition of it.
static func thing_name(id: StringName) -> String:
	var def: ItemDef = Content.item(id) if Content.has_def(id) else null
	return String(TranslationServer.translate(def.name_key)) if def != null else String(id)
