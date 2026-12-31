extends TestCase
## M3-17: moving things between the player and their own chest (ChestRules): counts, stack limits, worn and wielded things,
## never a thing lost or doubled, a save and load in between, and the next run.

const CHEST: StringName = &"container_inn_chest"


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func _all(id: StringName) -> int:
	return ChestRules.held(id) + ChestRules.stored(CHEST, id)


func _reload() -> void:
	var text: String = JSON.stringify(Game.state.to_dict())
	var data: Dictionary = JSON.parse_string(text)
	Game.state = GameState.from_dict(data)


func test_one_and_all_and_the_save_without_an_empty_chest() -> void:
	Game.add_item(&"itm_garlic", 3)
	assert_eq(ChestRules.put(CHEST, &"itm_garlic", 1), 1)
	assert_eq(ChestRules.held(&"itm_garlic"), 2)
	assert_eq(ChestRules.stored(CHEST, &"itm_garlic"), 1)
	assert_eq(ChestRules.put(CHEST, &"itm_garlic", 99), 2)
	assert_false(Game.state.player.items.has(&"itm_garlic"))
	assert_eq(ChestRules.put(CHEST, &"itm_garlic", 1), 0, "nothing to put")
	_reload()
	assert_eq(ChestRules.stored(CHEST, &"itm_garlic"), 3, "after the load")
	assert_eq(ChestRules.take(CHEST, &"itm_garlic", 99), 3)
	assert_false(Game.state.world.containers.has(CHEST), "an empty chest is left out")
	var world: Dictionary = Game.state.to_dict()["world"]
	var containers: Dictionary = world["containers"]
	assert_false(containers.has(String(CHEST)))
	assert_eq(ChestRules.take(CHEST, &"itm_garlic", 1), 0)
	# a file from before, with the chest looted empty
	Game.state.world.containers[CHEST] = {}
	_reload()
	assert_eq(ChestRules.stored(CHEST, &"itm_garlic"), 0)
	assert_eq(ChestRules.put(CHEST, &"itm_garlic", 1), 1)


func test_the_stack_is_what_one_can_carry() -> void:
	Game.add_item(&"itm_arrow", 30)                 # more than a stack, as the finds can give
	assert_eq(ChestRules.put(CHEST, &"itm_arrow", 99), 30)
	assert_eq(ChestRules.take(CHEST, &"itm_arrow", 99), Content.item(&"itm_arrow").stack)
	assert_eq(ChestRules.stored(CHEST, &"itm_arrow"), 30 - Content.item(&"itm_arrow").stack)
	assert_eq(ChestRules.take(CHEST, &"itm_arrow", 1), 0, "full")
	assert_eq(_all(&"itm_arrow"), 30)
	Game.add_item(&"wpn_sword", 1)
	ChestRules.put(CHEST, &"wpn_sword", 1)
	Game.add_item(&"wpn_sword", 1)                  # a dead watchman's
	assert_eq(ChestRules.take(CHEST, &"wpn_sword", 1), 0, "one of each weapon")
	assert_eq(_all(&"wpn_sword"), 2)


func test_pennies() -> void:
	var had: int = Game.state.player.pennies
	assert_eq(ChestRules.put(CHEST, ChestRules.PENNIES, 1), 1)
	assert_eq(ChestRules.put(CHEST, ChestRules.PENNIES, 9999), had - 1)
	assert_eq(Game.state.player.pennies, 0)
	_reload()
	assert_eq(ChestRules.stored(CHEST, ChestRules.PENNIES), had)
	assert_eq(ChestRules.take(CHEST, ChestRules.PENNIES, 9999), had)
	assert_eq(Game.state.player.pennies, had)


func test_worn_and_wielded_things_are_taken_off_by_the_move() -> void:
	Game.add_item(&"itm_hood", 1)
	Game.state.player.equipped[&"head"] = &"itm_hood"
	Game.state.player.equipped[&"hands"] = &"itm_gloves"     # worn, and not among the items
	Game.add_item(&"wpn_knife", 1)
	Game.state.player.equipped[&"weapon"] = &"wpn_knife"
	assert_eq(ChestRules.held(&"itm_gloves"), 1)
	for id: StringName in [&"itm_hood", &"itm_gloves", &"wpn_knife"]:
		assert_eq(ChestRules.put(CHEST, id, 1), 1, str(id))
		assert_eq(ChestRules.held(id), 0, str(id))
		assert_eq(ChestRules.stored(CHEST, id), 1, str(id))
	assert_true(Game.state.player.equipped.is_empty(), str(Game.state.player.equipped))
	assert_true(ChestRules.stored_anywhere(&"wpn_knife"))
	assert_eq(ChestRules.take(CHEST, &"itm_hood", 1), 1)
	assert_false(Game.state.player.equipped.has(&"head"), "taken up, not put on")


func test_a_weapon_is_in_the_chest_before_anyone_hears_it_is_gone() -> void:
	Game.add_item(&"wpn_bow", 1)
	var seen: Array[bool] = []
	var listen: Callable = func(_id: StringName, _n: int) -> void:
		seen.append(Arsenal.is_owned(&"wpn_bow") or ChestRules.stored_anywhere(&"wpn_bow"))
	Bus.item_changed.connect(listen)
	ChestRules.put(CHEST, &"wpn_bow", 1)
	ChestRules.take(CHEST, &"wpn_bow", 1)
	Bus.item_changed.disconnect(listen)
	assert_eq(seen, [true, true] as Array[bool])


func test_no_thing_is_ever_lost_or_doubled() -> void:
	var ids: Array[StringName] = ChestRules.kinds()
	var total: Dictionary[StringName, int] = {}
	for i: int in range(ids.size()):
		if ids[i] != ChestRules.PENNIES:
			Game.add_item(ids[i], 1 + (i * 7) % 5)
		total[ids[i]] = _all(ids[i])
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 5
	for step: int in range(600):
		var id: StringName = ids[rng.randi_range(0, ids.size() - 1)]
		var count: int = rng.randi_range(-2, 40)
		if rng.randi_range(0, 1) == 0:
			ChestRules.put(CHEST, id, count)
		else:
			ChestRules.take(CHEST, id, count)
		if step % 97 == 0:
			_reload()
		assert_eq(_all(id), total[id], "%s at step %d" % [id, step])
		assert_true(ChestRules.held(id) >= 0 and ChestRules.stored(CHEST, id) >= 0)


func test_other_containers_take_nothing_and_the_next_run_finds_the_chest_empty() -> void:
	Game.add_item(&"itm_garlic", 2)
	assert_eq(ChestRules.put(&"container_yard_chest", &"itm_garlic", 1), 0)
	assert_eq(ChestRules.take(&"container_yard_chest", &"itm_garlic", 1), 0)
	ChestRules.put(CHEST, &"itm_garlic", 2)
	Game.state.world.containers[&"chest_looted"] = {}
	var next: GameState = NextRun.make(Game.state, 2)
	assert_false(next.world.containers.has(CHEST))
	assert_true(next.world.containers.has(&"chest_looted"), "other containers stay as they were")
