extends TestCase
## Using potions in the running game (studio/craft/plan.md): from the character page, the 2 s with both hands, coatings in a real
## blow and on a shot, the poultice, the tincture's band, and all of it over a save.

const ARENA: String = "res://scenes/arenas/combat_arena.tscn"
const DT: float = 1.0 / 60.0
const SLOT: StringName = &"valley_1"

var _tree: SceneTree
var _root: Node
var _arena: CombatArena
var _p: Player
var _menu: CharacterMenu
var _main: GameMain
var _hits: Array[int] = []               # the tags of the blows that connected
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_craft_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_hits = []
	Game.new_game(1)


func after_each() -> void:
	_tree.paused = false
	Saves.service.end()
	ProjectilePool.reset()
	if _root != null:
		_tree.root.remove_child(_root)
		_root.free()
		_root = null
	if _main != null:
		_main.visit.free()
		_main.free()
		_main = null
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	Game.new_game(1)
	Soul.update_effects()


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _setup(weapon_slot: int = 5, gap: float = 0.55) -> void:
	_root = Node.new()
	_tree.root.add_child(_root)
	_arena = (load(ARENA) as PackedScene).instantiate() as CombatArena
	_arena.spawn_player = false
	_root.add_child(_arena)
	_p = _arena.spawn()
	var post: TrainingPost = _arena.get_node("Posts/Post3") as TrainingPost
	_p.global_position = post.global_position + Vector3(0.0, 0.05, 0.3 + gap)
	_p.set_look(0.0, 0.0)
	_p.feed(PlayerCommand.new())
	if weapon_slot > 0:
		_p.combat.equip_slot(weapon_slot - 1)
	_p.hit_landed.connect(func(info: HitInfo, result: HitResult, _point: Vector3) -> void:
		if result.outcome == Enums.HitOutcome.HIT:
			_hits.append(info.tags))
	await _frames(40)


func _page() -> CharacterMenu:
	_main = GameMain.new()                      # not in the tree: only what the page asks of it
	_main.player = _p
	_main.is_ready_to_play = true
	_main.visit = DreamVisit.new()
	_main.pause_menu = PauseMenu.new()
	_root.add_child(_main.pause_menu)
	_menu = CharacterMenu.new()
	_menu.main = _main
	_root.add_child(_menu)
	return _menu


func _tap() -> void:
	_p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.ATTACK] as Array[StringName], [InputActions.ATTACK] as Array[StringName]))
	await _frames(1)
	_p.feed(PlayerCommand.new())


func _use_frames() -> int:
	return roundi(Craft.tuning().use_s / DT)


func test_from_the_page_two_seconds_with_both_hands() -> void:
	await _setup()
	_page()
	Game.add_item(&"alc_silver_wax", 1)
	_menu.open()
	await _frames(2)
	_menu.item_rows[&"alc_silver_wax"].pressed.emit()
	assert_eq(_menu.action_button.text, tr(&"UI_USE"))
	_menu.action_button.pressed.emit()
	assert_false(_menu.is_open() or _tree.paused, "the page closes")
	assert_eq(_p.state_id, PlayerFsm.Id.INTERACT)
	assert_true(_p.combat.book_in_hands, "the weapon is out of sight")
	await _frames(_use_frames() - 10)
	assert_eq(Craft.held(&"alc_silver_wax"), 1, "not before the time is up")
	await _frames(20)
	assert_eq(_p.state_id, PlayerFsm.Id.FREE)
	assert_false(_p.combat.book_in_hands)
	var weapon: StringName = _p.combat.weapon.id
	assert_eq(Craft.held(&"alc_silver_wax"), 0)
	assert_eq(Craft.coating_left(weapon), 20)
	assert_eq(Craft.coating_tags(weapon), Enums.TAG_SILVER)


func test_use_chosen_in_a_mantle_waits_for_the_climb_to_end() -> void:
	await _setup()
	Game.add_item(&"alc_silver_wax", 1)
	var free_state: StateFree = _p._states[PlayerFsm.Id.FREE] as StateFree
	var from: Vector3 = _p.global_position
	free_state._mantle_from = from
	free_state._mantle_to = from + Vector3(0.0, 0.6, -0.4)
	free_state._mantle_t = 0.0
	assert_true(_p.begin_use(&"alc_silver_wax"))
	assert_true(_p.is_mantling(), "still climbing")
	await _frames(roundi(_p.tuning.mantle_duration / DT) + 3)
	assert_almost(_p.global_position.y, from.y + 0.6, 0.15, "up on the ledge")
	assert_eq(_p.state_id, PlayerFsm.Id.INTERACT, "and then the hands go to it")


func test_weapon_keys_do_nothing_at_the_rite() -> void:
	await _setup()
	var held: StringName = _p.combat.weapon.id
	_p.debug_force_state(PlayerFsm.Id.RITUAL)
	var key: PlayerCommand = PlayerCommand.new()
	key.slot = 1
	_p.feed(key)
	await _frames(90)
	assert_eq(_p.combat.weapon.id, held, "a key pressed in the rite does not act afterwards")


func test_a_blow_stops_it_and_nothing_is_used_up() -> void:
	await _setup()
	Game.add_item(&"alc_hemlock", 1)
	assert_true(_p.begin_use(&"alc_hemlock"))
	await _frames(30)
	var info: HitInfo = HitInfo.new()
	info.damage = 6.0
	info.severity = 1
	_p.apply_hit(info, CombatRules.resolve(info, _p.defender_state(), _p.wounds.rules))
	await _frames(_use_frames())
	assert_ne(_p.state_id, PlayerFsm.Id.INTERACT)
	assert_false(_p.combat.book_in_hands)
	assert_eq(Craft.held(&"alc_hemlock"), 1)
	assert_eq(Craft.coating_left(_p.combat.weapon.id), 0)


func test_the_page_says_why_it_cannot() -> void:
	await _setup(0)
	assert_true(_p.combat.put_away(), "bare hands")
	await _frames(2)
	_page()
	Game.add_item(&"alc_hemlock", 1)
	Game.add_item(&"alc_poultice", 1)
	_menu.open()
	await _frames(2)
	for pair: Array in [[&"alc_hemlock", &"USE_NO_WEAPON"], [&"alc_poultice", &"USE_UNHURT"]]:
		var id: StringName = pair[0]
		_menu.item_rows[id].pressed.emit()
		_menu.action_button.pressed.emit()
		assert_true(_menu.is_open(), "stays")
		assert_true(_menu.refusal_label.visible)
		var key: StringName = pair[1]
		assert_eq(_menu.refusal_label.text, tr(key))
	_menu.close()
	Game.set_wounds(3, 0)
	await _frames(2)
	_p.wounds.note_combat()
	assert_eq(Craft.can_use(&"alc_poultice"), &"USE_FIGHTING")
	_p.wounds.since_combat_s = 999.0
	assert_eq(Craft.can_use(&"alc_poultice"), &"")
	Game.state.player.weak[&"alc_poultice"] = 1
	Game.set_wounds(5, 0)
	await _frames(2)
	_p.wounds.since_combat_s = 999.0
	assert_eq(Craft.can_use(&"alc_poultice"), &"USE_TOO_DEEP", "a weak one holds no deep wound")


func test_a_real_blow_carries_the_coating_and_only_a_landed_one_takes_it() -> void:
	await _setup()
	Game.add_item(&"alc_silver_wax", 1)
	assert_true(Craft.use(&"alc_silver_wax"))
	var weapon: StringName = _p.combat.weapon.id
	await _tap()
	for i: int in range(60):
		if not _hits.is_empty():
			break
		await _frames(1)
	assert_eq(_hits.size(), 1, "the post is struck")
	assert_true((_hits[0] & Enums.TAG_SILVER) != 0)
	assert_eq(Craft.coating_left(weapon), 19)
	await _frames(90)
	_p.global_position += Vector3(0.0, 0.0, 4.0)          # out of reach: a swing at the air takes nothing
	await _frames(5)
	await _tap()
	await _frames(60)
	assert_eq(Craft.coating_left(weapon), 19)


func test_a_bow_has_five_shots_of_it() -> void:
	await _setup(0)
	Arsenal.arm(_p)
	var bow: WeaponDef = Content.weapon(&"wpn_bow")
	_p.combat.set_loadout([bow] as Array[WeaponDef])
	Game.add_item(&"itm_arrow", 8)
	Game.add_item(&"alc_hemlock", 1)
	await _frames(20)
	assert_true(Craft.use(&"alc_hemlock"))
	assert_eq(Craft.coating_left(&"wpn_bow"), 5)
	_p.global_position += Vector3(0.0, 0.0, 6.0)
	var held: Array[StringName] = [InputActions.ATTACK]
	for shot: int in range(6):
		_p.feed(PlayerCommand.make(Vector2.ZERO, held, held))
		await _frames(1)
		_p.feed(PlayerCommand.make(Vector2.ZERO, held))
		await _frames(80)
		_p.feed(PlayerCommand.new())
		await _frames(3)
		var flown: Projectile = _p.ranged.last_projectile
		assert_eq(_p.ranged.shots_fired, shot + 1)
		assert_eq((flown.info.tags & Enums.TAG_HEMLOCK) != 0, shot < 5, "shot %d" % (shot + 1))
		await _frames(60)
		_p.stamina.value = 100.0
	assert_eq(Craft.coating_left(&"wpn_bow"), 0)
	assert_true(Game.state.player.coating_kind.is_empty())


func test_the_poultice_stops_drops_and_trail_until_the_next_wound() -> void:
	await _setup(0)
	var trail: BloodTrail = BloodTrail.new()
	_root.add_child(trail)
	_p.wounds.bind_trail(trail)
	Game.set_wounds(5, 0)
	await _frames(2)
	_p.wounds.since_combat_s = 999.0
	Game.add_item(&"alc_poultice", 1)
	assert_true(Craft.use(&"alc_poultice"))
	var drips: int = _p.wounds.drips_made
	await _frames(600)
	assert_eq(_p.wounds.drips_made, drips, "not a drop")
	assert_eq(_p.wounds.points(), 5, "it heals nothing")
	_p.wounds.hurt(1)
	assert_false(Game.state.player.dressed)
	await _frames(600)
	assert_true(_p.wounds.drips_made > drips)


func test_the_tincture_widens_the_band_and_is_no_cede_effect() -> void:
	Soul.debug_set_shadow(3)
	Soul.debug_set_sin(Enums.Sin.PRIDE, 2)
	var ctx: CedeContext = CedeContext.new()
	ctx.situation = Enums.CedeSituation.COMBAT
	assert_true(Soul.begin_temptation(Enums.Sin.PRIDE, ctx))
	var plain: float = Soul.temptation_band_width()
	var effects: int = Game.state.run.effects.size()
	Game.add_item(&"alc_tincture", 2)
	assert_true(Craft.use(&"alc_tincture"))
	assert_almost(Soul.temptation_band_width(), plain + 0.2)
	assert_eq(Game.state.run.effects.size(), effects)
	assert_true(Soul.active_effects().is_empty())
	assert_eq(Craft.can_use(&"alc_tincture"), &"USE_CALM")
	assert_true(Craft.tincture_left_s() > 299.0 and Craft.tincture_left_s() <= 301.0)
	Game.state.run.effect_held_s += 302.0
	assert_almost(Soul.temptation_band_width(), plain)
	Soul.resolve_temptation(true)


func test_it_all_comes_back_from_the_save_file() -> void:
	Craft.learn(&"rec_hemlock")
	Game.add_item(&"alc_poultice", 2)
	Game.state.player.weak[&"alc_poultice"] = 1
	Game.state.player.coatings[&"wpn_sword"] = 7
	Game.state.player.coating_kind[&"wpn_sword"] = &"alc_silver_wax"
	Game.state.player.dressed = true
	Game.state.run.picked[&"plant_yarrow_1"] = 2
	Game.state.run.flags[Craft.TINCTURE_UNTIL] = 12345
	Saves.service.begin(SaveStore.new(_dir), SLOT)
	assert_true(Saves.save_now())
	Game.new_game(99)
	assert_true(Saves.load_slot(SLOT))
	assert_eq(Craft.known(), [&"rec_hemlock"] as Array[StringName])
	assert_eq(Craft.weak_count(&"alc_poultice"), 1)
	assert_eq(Craft.coating_left(&"wpn_sword"), 7)
	assert_eq(Craft.coating_tags(&"wpn_sword"), Enums.TAG_SILVER)
	assert_true(Game.state.player.dressed)
	assert_eq(Game.state.run.picked.get(&"plant_yarrow_1", -1), 2)
	assert_eq(Game.state.run.flags.get(Craft.TINCTURE_UNTIL, 0), 12345)
