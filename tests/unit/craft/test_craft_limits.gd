extends TestCase
## What the pockets hold (an item's stack) at the bench, and one mandrake a night wherever it has gone.

const RECIPE: StringName = &"rec_silver_wax"


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func test_what_does_not_fit_is_not_brewed() -> void:
	var recipe: RecipeDef = Content.recipe(RECIPE)
	var stack: int = Content.item(recipe.output_id).stack
	for id: StringName in recipe.inputs:
		Game.add_item(id, recipe.inputs[id])
	Game.add_item(recipe.output_id, stack - recipe.yield_count)
	assert_true(Craft.fits(recipe), "just fits")
	Game.add_item(recipe.output_id, 1)
	assert_false(Craft.fits(recipe))
	var list: BrewList = BrewList.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(list)
	list.open([recipe] as Array[RecipeDef])
	assert_true(list.rows[RECIPE].disabled, "refused before it begins")
	assert_true(list.rows[RECIPE].text.contains(tr(&"UI_BREW_FULL")), list.rows[RECIPE].text)
	list.drop()
	list.free()
	Craft.finish(recipe, 0)
	assert_eq(Craft.held(recipe.output_id), stack, "never over the stack")


func test_one_root_a_night_wherever_it_has_gone() -> void:
	var root: Mandrake = Mandrake.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	Clock.set_hour(22.0)
	assert_true(root.is_grown())
	Game.add_item(&"ing_mandrake", 1)
	ChestRules.put(&"container_inn_chest", &"ing_mandrake", 1)
	assert_false(root.is_grown(), "one in the chest counts")
	Game.state.world.containers.clear()
	Game.state.run.flags[Rites.HARVEST_FLAG] = Clock.day() + 1
	assert_false(root.is_grown(), "pulled this night, gone since")
	Game.state.time.day += 1
	assert_true(root.is_grown(), "the next night")
	root.free()


## The slice's botch keeps the things: the root is still there to use.
func test_a_spoiled_rite_leaves_the_root() -> void:
	Game.add_item(&"ing_mandrake", 1)
	Game.add_item(&"ing_candle", 1)
	Rites.botch(Rites.SMALL_HOURS, Vector3.ZERO)
	assert_true(Game.has_item(&"ing_mandrake"))
