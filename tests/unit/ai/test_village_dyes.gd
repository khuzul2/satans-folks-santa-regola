extends TestCase
## Dyes of the fixed bodies and of the children's (VillageLooks).

const CHILD_SEEDS: int = 8


func test_every_dye_of_the_wardrobe_and_of_the_children_has_its_material() -> void:
	var looks: VillageLooks = VillageLooks.load_default()
	for look: VillageLooks.Look in looks.all_looks():
		if look.dye != &"":
			assert_not_null(look.material(), String(look.key()))
	assert_eq(looks.child_dyes.size(), 6)
	for body: String in looks.child_dyes:
		assert_true(looks.dyes_of_child(StringName(body)).size() >= 3, body)
		for dye: StringName in looks.dyes_of_child(StringName(body)):
			if dye != &"":
				var plain: VillageLooks.Look = VillageLooks.Look.new()
				plain.body = StringName(body)
				plain.owner = plain.body
				assert_not_null(VillageLooks.child_dyed(plain, dye, 1).material(), "%s %s" % [body, dye])


## A body of its own in a dye, and in the dye of the body whose cloth it shares (the five to come).
func test_a_body_of_ones_own_may_be_dyed_from_the_cloth_it_shares() -> void:
	var looks: VillageLooks = VillageLooks.new()
	looks.wardrobe = {}
	looks.people = {
		"a": {"sex": "m", "stage": "grown", "wears": "en_villager_film", "dye": "rust"},
		"b": {"sex": "m", "stage": "grown", "wears": "en_folk_carter", "dye": "rust", "dye_of": "en_villager_film"},
		"c": {"sex": "m", "stage": "grown", "wears": "en_folk_carter"},
	}
	var a: VillageLooks.Look = looks.looks_for(&"a")[0]
	var b: VillageLooks.Look = looks.looks_for(&"b")[0]
	var c: VillageLooks.Look = looks.looks_for(&"c")[0]
	assert_eq(a.key(), &"en_villager_film/rust")
	assert_eq(a.material().resource_path.get_file(), "mat_en_villager_film_rust_skin.tres")
	assert_eq(b.body, &"en_folk_carter")
	assert_eq(b.material(), a.material())
	assert_eq(c.dye, &"")
	assert_null(c.material())
	assert_ne(b.index, c.index)
	assert_eq(looks.family_of(&"b"), &"")


func test_children_of_one_body_differ_and_so_do_siblings() -> void:
	var was: Dictionary = {}
	for world_seed: int in range(1, CHILD_SEEDS + 1):
		Game.new_game(world_seed)
		var d: VillageDirector = VillageDirector.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(d)
		var keys: Array[StringName] = []
		var houses: Dictionary[String, Array] = {}
		var told: Dictionary[StringName, StringName] = {}
		for p: VillageDirector.Person in d.children.kids:
			assert_false(keys.has(p.wear.key()), "seed %d: two in %s" % [world_seed, p.wear.key()])
			keys.append(p.wear.key())
			told[p.id] = p.wear.key()
			var house: String = VillageChildren.house_of(p.own_home)
			var there: Array = houses.get(house, [])
			assert_false(there.has(p.wear.dye), "seed %d: siblings in one colour in %s" % [world_seed, house])
			there.append(p.wear.dye)
			houses[house] = there
			assert_true(d.looks.dyes_of_child(p.wear.body).has(p.wear.dye))
		d.free()
		if world_seed > 1:
			assert_ne(told, was)
		else:
			was = told
			var again: VillageDirector = VillageDirector.new()
			(Engine.get_main_loop() as SceneTree).root.add_child(again)
			for p: VillageDirector.Person in again.children.kids:
				assert_eq(p.wear.key(), told[p.id], "the same valley dresses the same")
			again.free()
	Game.new_game(1)
