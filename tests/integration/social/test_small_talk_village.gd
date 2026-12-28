extends TestCase
## Small talk and worn things in the real game (studio/talk/plan.md step 5): the press on an ambient villager, and the hood and
## gloves taken off on the character page, over a save and a load.

const MAIN: String = "res://scenes/main.tscn"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _said: Array[StringName] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_small_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_said.clear()
	Game.new_game(1)


func after_each() -> void:
	if Bus.line_said.is_connected(_on_line):
		Bus.line_said.disconnect(_on_line)
	await _close()
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _on_line(_id: StringName, key: StringName) -> void:
	_said.append(key)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int = 2400) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _open_game() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play), "the valley is up")
	_main.opening.stage = OpeningDirector.Stage.DONE
	_main.player.feed(PlayerCommand.new())


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


## The interact press on an ambient grown villager who stands about, from whichever side shows the prompt.
func _stand_before_somebody() -> CombatActor:
	Clock.set_hour(12.2)
	var d: VillageDirector = VillageDirector.current()
	var p: Player = _main.player
	await _frames(10)
	var tried: int = 0
	for id: StringName in d.people():
		if not String(id).begins_with("amb_") or Content.actor(id).age_group != Enums.AgeGroup.ADULT:
			continue
		var slot: PlaceSlot = d.slot_of(id)
		if slot == null or slot.from_place != slot.to_place or d.is_indoors(id) or tried >= 8:
			continue
		tried += 1
		p.global_position = d.rule_position(id) + Vector3(0.0, 0.1, 5.0)
		p.velocity = Vector3.ZERO
		if not await _wait_until(func() -> bool: return d.body_of(id) != null and d.may_talk(id), 300):
			continue
		var man: CombatActor = d.body_of(id)
		var spot: Node = man.get_node_or_null("TalkSpot")
		assert_not_null(spot, "an ambient body can be spoken to")
		var interactor: PlayerInteractor = p.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
		for i: int in range(8):
			var side: Vector3 = Vector3(sin(TAU * i / 8.0), 0.0, cos(TAU * i / 8.0)) * 1.3
			p.global_position = man.global_position + side + Vector3(0.0, 0.05, 0.0)
			p.velocity = Vector3.ZERO
			await _frames(20)
			var to: Vector3 = man.global_position + Vector3.UP * 1.2 - p.camera.global_position
			p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
			await _frames(4)
			if interactor.focused() == spot and interactor.focused().is_available(p):
				return man
	fail("no ambient villager shows the prompt")
	return null


func test_a_press_gets_a_line_and_the_day_goes_on() -> void:
	await _open_game()
	var man: CombatActor = await _stand_before_somebody()
	if man == null:
		return
	Bus.line_said.connect(_on_line)
	var before: float = Clock.absolute_hours()
	Clock.advance(60.0)
	var rate: float = Clock.absolute_hours() - before
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [], [InputActions.INTERACT] as Array[StringName]))
	await _frames(3)
	_main.player.feed(PlayerCommand.new())
	assert_eq(_said.size(), 1, "one line")
	assert_true(not _said.is_empty() and SmallTalkRules.is_small_talk(_said[0]))
	assert_null(_main.talks.talk, "no talk")
	assert_eq(_main.player.state_id, PlayerFsm.Id.FREE)
	before = Clock.absolute_hours()
	Clock.advance(60.0)
	assert_almost(Clock.absolute_hours() - before, rate, 0.001, "the clock as it was")
	var brain: VillagerBrain = man.brain as VillagerBrain
	assert_true(brain.heed_left_s > 0.0, "stands for a moment")
	assert_false(brain.talking or brain.routine_paused)
	assert_true(brain.heed_left_s >= TalkVoice.seconds_of(man.actor_id, _said[0]) - 0.2, "until it is said")
	await _frames(ceili(brain.heed_left_s * 60.0) + 20)
	assert_true(brain.heed_left_s <= 0.0, "takes the day up again")


func _toggle(id: StringName) -> void:
	var page: CharacterMenu = _main.find_children("*", "CharacterMenu", true, false)[0] as CharacterMenu
	page.open()
	assert_true(page.is_open())
	assert_true(page.worn_rows[id].visible, str(id))
	page.worn_rows[id].pressed.emit()
	page.close()


func test_hood_and_gloves_come_off_and_go_on_and_are_saved() -> void:
	await _open_game()
	var page: CharacterMenu = _main.find_children("*", "CharacterMenu", true, false)[0] as CharacterMenu
	page.open()
	assert_false(page.worn_rows[&"itm_hood"].visible, "no row for what one has not")
	page.close()
	var shop: ShopOffer = ShopOffer.new()
	shop.item_id = &"itm_hood"
	shop.count = 1
	Shop.grant(shop)
	shop.item_id = &"itm_gloves"
	Shop.grant(shop)
	assert_eq(Game.state.player.equipped.get(&"head", &""), &"itm_hood", "bought goes on")
	_toggle(&"itm_hood")
	_toggle(&"itm_gloves")
	assert_false(Game.state.player.equipped.has(&"head"))
	assert_false(Game.state.player.equipped.has(&"hands"))
	assert_true(Game.has_item(&"itm_hood") and Game.has_item(&"itm_gloves"))
	_toggle(&"itm_gloves")
	assert_true(Saves.save_leaving())
	await _close()
	Game.new_game(1)
	await _open_game()
	assert_false(Game.state.player.equipped.has(&"head"), "still off after the load")
	assert_eq(Game.state.player.equipped.get(&"hands", &""), &"itm_gloves")
	_toggle(&"itm_hood")
	assert_eq(Game.state.player.equipped.get(&"head", &""), &"itm_hood")


func test_the_village_name_stands_on_the_character_page() -> void:
	await _open_game()
	assert_not_null(_main.get_node_or_null("Rumours"), "the node is in the game")
	var page: CharacterMenu = _main.find_children("*", "CharacterMenu", true, false)[0] as CharacterMenu
	page.open()
	assert_false(page.name_label.visible, "no name yet")
	page.close()
	Game.state.run.known_as = &"rum_fist"
	page.open()
	assert_true(page.name_label.visible)
	assert_eq(page.name_label.text, "The village calls you: the Fist")
	page.close()
