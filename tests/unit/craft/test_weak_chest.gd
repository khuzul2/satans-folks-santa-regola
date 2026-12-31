extends TestCase
## A weak potion stays weak wherever it goes: into the player's chest and out again, through a save, and nothing of the note
## is left behind when it leaves the hands another way.

const CHEST: StringName = &"container_inn_chest"
const ID: StringName = &"alc_poultice"


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


## One good and one weak.
func _one_of_each() -> void:
	var recipe: RecipeDef = Content.get_def(&"rec_poultice") as RecipeDef
	Craft.finish(recipe, 0)
	Craft.finish(recipe, 1)
	assert_eq(Craft.held(ID), 2)
	assert_eq(Craft.weak_count(ID), 1)


func test_the_weak_one_goes_in_last_and_comes_out_last() -> void:
	_one_of_each()
	assert_eq(ChestRules.put(CHEST, ID, 1), 1)
	assert_eq(Craft.weak_count(ID), 1, "the good one went in first")
	assert_false((Game.state.world.containers[CHEST] as Dictionary).has("weak:alc_poultice"), "nothing to note yet")
	assert_eq(ChestRules.put(CHEST, ID, 1), 1)
	assert_eq(Craft.weak_count(ID), 0)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(Game.state.world.to_dict()))
	Game.state.world = WorldState.from_dict(saved)
	assert_eq(ChestRules.stored(CHEST, ID), 2)
	assert_eq(ChestRules.take(CHEST, ID, 1), 1)
	assert_eq(Craft.weak_count(ID), 0, "the good one comes out first")
	assert_eq(ChestRules.take(CHEST, ID, 1), 1)
	assert_eq(Craft.weak_count(ID), 1, "and it is still the weak one")
	assert_false(Game.state.world.containers.has(CHEST), "an empty chest is not written")


func test_both_at_once() -> void:
	_one_of_each()
	ChestRules.put(CHEST, ID, 2)
	ChestRules.take(CHEST, ID, 2)
	assert_eq(Craft.weak_count(ID), 1)


func test_given_away_it_leaves_no_note_behind() -> void:
	var recipe: RecipeDef = Content.get_def(&"rec_poultice") as RecipeDef
	Craft.finish(recipe, 1)
	Game.take_item(ID, 1)
	assert_false(Game.state.player.weak.has(ID))
	Craft.finish(recipe, 0)
	assert_eq(Craft.weak_count(ID), 0, "the new one is good")
