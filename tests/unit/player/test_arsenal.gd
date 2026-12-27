extends TestCase
## CHAR-1: what is owned, the fixed keys, the blood sentences and the weapon spots' data.


func before_each() -> void:
	Game.new_game(1)


func after_each() -> void:
	Game.new_game(1)


func test_owned_is_what_the_items_hold_in_key_order() -> void:
	assert_eq(Arsenal.owned().size(), 0)
	assert_eq(CombatArena.WEAPON_IDS, Arsenal.ORDER)
	Arsenal.take(&"wpn_bow", {"itm_arrow": 10.0})
	Arsenal.take(&"wpn_knife")
	Arsenal.take(Arsenal.BUCKLER)
	var ids: Array = Arsenal.owned().map(func(w: WeaponDef) -> StringName: return w.id)
	assert_eq(ids, [&"wpn_knife", &"wpn_bow"], "the buckler is no weapon of the keys")
	assert_true(Arsenal.is_owned(Arsenal.BUCKLER))
	assert_eq(Game.state.player.items.get(&"itm_arrow"), 10)
	assert_eq(Arsenal.key_of(&"wpn_knife"), 1)
	assert_eq(Arsenal.key_of(&"wpn_throwing_knife"), 8)
	assert_eq(Arsenal.key_of(Arsenal.BUCKLER), 0)


func test_a_new_run_owns_no_weapon() -> void:
	Arsenal.take(&"wpn_sword")
	var next: GameState = NextRun.make(Game.state, 18.5)
	assert_eq(next.player.items.size(), 0)


func test_any_blood_at_all_is_not_clean() -> void:
	assert_eq(CharacterMenu.blood_level(0.0), 0)
	assert_eq(CharacterMenu.blood_level(0.001), 1)
	assert_eq(CharacterMenu.blood_level(CharacterMenu.BLOOD_SLEEVES), 2)
	assert_eq(CharacterMenu.blood_level(1.0), 3)


func test_every_weapon_has_a_spot_in_a_place_that_is_built() -> void:
	var found: Dictionary[StringName, int] = {}
	var ids: Dictionary[String, bool] = {}
	for e: Dictionary in WeaponSpots.load_entries():
		found[StringName(JsonUtil.get_string(e, "weapon"))] = 1
		var id: String = JsonUtil.get_string(e, "id")
		assert_false(ids.has(id), "spot id twice: " + id)
		ids[id] = true
		assert_true(ResourceLoader.exists(PlaceLoader.POI_SCENE_DIR + JsonUtil.get_string(e, "poi") + ".tscn"), id)
		var items: Dictionary = e.get("items", {})
		for item: String in items:
			assert_true(Content.has_def(StringName(item)), item)
	for res: Resource in Content.all_of(WeaponDef):
		var def: WeaponDef = res as WeaponDef
		if String(def.id).begins_with("wpn_") or def.id == Arsenal.BUCKLER:
			assert_true(found.has(def.id), "no spot for %s" % def.id)
			assert_true(Arsenal.is_gear(def.id), "%s is not of the Arsenal" % def.id)
			var key: StringName = Arsenal.prompt_key(def.id)
			assert_ne(TranslationServer.translate(key), key, "no text for %s" % key)
