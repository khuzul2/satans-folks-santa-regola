extends TestCase
## CR-3: the first rite in the real game: the gifts on waking, the root at the crossroads, the circle, the chant done and
## spoiled, the house that sleeps, and what a save holds of it. Loads the whole village.

const MAIN: String = "res://scenes/main.tscn"
const SLICE_SHADOW: String = "res://content/rules/shadow_rules_slice.tres"
const CROSSROADS: Vector3 = Vector3(0.0, 0.0, 196.0)

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String
var _shadow_was: ShadowTuning
var _noises: Array[float] = []
var _rites: Array[bool] = []


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_rite_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_shadow_was = Soul.shadow_tuning
	Soul.shadow_tuning = load(SLICE_SHADOW) as ShadowTuning
	_noises.clear()
	_rites.clear()
	Bus.noise_made.connect(_on_noise)
	Bus.ritual_finished.connect(_on_rite)


func after_each() -> void:
	Bus.noise_made.disconnect(_on_noise)
	Bus.ritual_finished.disconnect(_on_rite)
	await _close()
	Soul.shadow_tuning = _shadow_was
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _on_noise(_at: Vector3, radius: float, _source: StringName) -> void:
	_noises.append(radius)


func _on_rite(_id: StringName, ok: bool) -> void:
	_rites.append(ok)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _open() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	assert_true(_main.is_ready_to_play, "the valley is up")


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


## Past the opening without the Dream (test_opening.gd has that), at the crossroads, in the given hour.
func _at_the_crossroads(hour: float) -> void:
	_main.opening.stage = OpeningDirector.Stage.DONE
	# the valley's wolves come to a root's scream and bite into a long chant: they are another test's
	var packs: WolfPacks = WolfPacks.current(_tree)
	if packs != null:
		packs.process_mode = Node.PROCESS_MODE_DISABLED
	_stand(CROSSROADS + Vector3(0.0, 0.0, 3.0))
	Clock.set_hour(hour)
	await _frames(90)


func _stand(at: Vector3) -> void:
	var p: Player = _main.player
	p.velocity = Vector3.ZERO
	p.global_position = Vector3(at.x, _main.ground_y(at.x, at.z) + 0.05, at.z)


func _count(item: StringName) -> int:
	return Game.state.player.items.get(item, 0)


func _focused() -> Interactable:
	return (_main.player.get_node(^"PlayerInteractor") as PlayerInteractor).focused()


func _site() -> RiteSite:
	return _main.world.find_child("RiteSite", true, false) as RiteSite


## Stands `back` m south of the thing and looks at it.
func _face(thing: Node3D, back: float = 1.1) -> void:
	var p: Player = _main.player
	var at: Vector3 = (thing.get_child(0) as Node3D).global_position
	_stand(at + Vector3(0.0, 0.0, back))
	p.scripted = true
	p.feed(PlayerCommand.new())
	await _frames(20)
	var to: Vector3 = at - p.camera.global_position
	p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	await _frames(3)


## Presses the use key and keeps it down for `seconds`.
func _hold(seconds: float) -> void:
	var use: Array[StringName] = [InputActions.INTERACT]
	var p: Player = _main.player
	p.feed(PlayerCommand.make(Vector2.ZERO, use, use))
	await _frames(int(seconds * 60.0) + 8)
	p.feed(PlayerCommand.new())
	await _frames(3)


## Sings to the end, cupping each gust. True if the chant ended within a minute.
func _sing(circle: RiteCircle) -> bool:
	var p: Player = _main.player
	var use: Array[StringName] = [InputActions.INTERACT]
	var block: Array[StringName] = [InputActions.BLOCK]
	var none: Array[StringName] = []
	for i: int in range(3600):
		if not circle.chanting:
			p.feed(PlayerCommand.new())
			return true
		var gust: bool = circle.run.gust_left_s > 0.0
		p.feed(PlayerCommand.make(Vector2.ZERO, use, block if gust else none))
		await _tree.physics_frame
	return false


func _hold_the_chant() -> void:
	var use: Array[StringName] = [InputActions.INTERACT]
	_main.player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], use))


## Let go in the first seconds it only stops; the prompt says it is held, and the first gust names the key.
func test_the_first_seconds_of_the_chant_are_forgiven() -> void:
	await _open()
	await _at_the_crossroads(22.0)
	var circle: RiteCircle = _site().circle
	Rites.learn(Rites.SMALL_HOURS)
	Game.add_item(&"ing_candle", 1)
	Game.add_item(&"ing_mandrake", 1)
	circle.draw_ring()
	_lay_both(circle, [&"ing_mandrake", &"ing_candle"] as Array[StringName])
	circle.house = &"plc_home_house_1"
	await _face(circle.heart, 1.3)
	assert_eq(circle.heart.prompt_key, &"PROMPT_RITE_CHANT")
	for toggle: bool in [false, true]:
		Settings.hold_toggle = toggle
		await _face(circle.heart, 1.3)
		assert_eq(circle.heart.prompt_key, &"PROMPT_RITE_CHANT_TOGGLE" if toggle else &"PROMPT_RITE_CHANT")
		var p: Player = _main.player
		var use: Array[StringName] = [InputActions.INTERACT]
		var none: Array[StringName] = []
		p.feed(PlayerCommand.make(Vector2.ZERO, use, use))
		await _frames(60)
		assert_true(circle.chanting, "begun, toggle %s" % toggle)
		if toggle:
			p.feed(PlayerCommand.new())
			await _frames(30)
			assert_true(circle.chanting, "it goes on by itself")
			p.feed(PlayerCommand.make(Vector2.ZERO, use, use))
		else:
			p.feed(PlayerCommand.make(Vector2.ZERO, none, none))
		await _frames(5)
		p.feed(PlayerCommand.new())
		await _frames(10)
		assert_false(circle.chanting, "let go, toggle %s" % toggle)
		assert_eq(p.state_id, PlayerFsm.Id.FREE)
		assert_true(_rites.is_empty(), "no botch")
		assert_eq(Game.state.run.marks.size(), 0, "no trait")
		assert_eq(circle.house, &"plc_home_house_1")
		assert_true(circle.heart.enabled, "it can be begun again")
	Settings.hold_toggle = false
	await _face(circle.heart, 1.3)
	_hold_the_chant()
	assert_true(circle.begin_chant())
	var line: BrewLine = circle.get_node(^"RiteLine") as BrewLine
	for i: int in range(900):
		if circle.run == null or circle.run.gust_left_s > 0.0 or line.is_showing():
			break
		await _tree.physics_frame
	assert_eq(line.label.text, tr(&"RITE_SHELTER") % KeyNames.of(InputActions.BLOCK))
	assert_eq(KeyNames.of(InputActions.BLOCK), tr(&"KEY_MOUSE_RIGHT"))
	assert_eq(KeyNames.of(InputActions.BLOCK, true), "LT")


func _lay_both(circle: RiteCircle, order: Array[StringName]) -> void:
	for item: StringName in order:
		assert_true(circle.lay(item), "laid %s" % item)


func test_gifts_harvest_order_and_the_finished_rite() -> void:
	await _open()
	assert_false(Game.has_item(&"ing_candle"), "nothing before the Dream")
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(40)
	(_main.opening.dream_node as DreamWorld).skip()
	await _frames(60)
	assert_eq(_count(&"ing_candle"), 1, "the candle is in the hand on waking")
	assert_true(Rites.knows(Rites.SMALL_HOURS), "and the page")
	await _frames(30)
	assert_eq(_count(&"ing_candle"), 1, "once")

	await _at_the_crossroads(12.0)
	var site: RiteSite = _site()
	var root: Mandrake = site.mandrake
	var circle: RiteCircle = site.circle
	assert_not_null(root.plant, "the plant of the crossroads")
	assert_false(root.interactable.enabled, "nothing to dig by day")
	assert_true(root.plant.visible and root.shows(&"Withered") and not root.shows(&"Whole"), "only the withered top")
	Clock.set_hour(22.0)
	await _frames(5)
	await _face(root.interactable)
	assert_eq(_focused(), root.interactable, "the root is in reach")
	_noises.clear()
	await _hold(3.0)
	assert_false(root.dug, "let go early: nothing")
	await _hold(5.0)
	assert_true(root.dug)
	assert_true(_noises.has(12.0), "digging is heard at 12 m: %s" % [_noises])
	await _hold(2.0)
	assert_eq(_count(&"ing_mandrake"), 1)
	assert_true(_noises.has(45.0), "it screams")
	assert_false(root.plant.visible, "gone from the ground")

	await _face(circle.heart, 1.3)
	assert_eq(_focused(), circle.heart, "the ground of the circle")
	await _hold(Rites.tuning().scratch_s)
	assert_true(circle.is_drawn(), "scratched")

	_lay_both(circle, [&"ing_candle", &"ing_mandrake"] as Array[StringName])
	assert_false(circle.begin_chant(), "the candle never first")
	assert_eq(_rites, [false] as Array[bool])
	assert_eq(Soul.shadow(), 1)
	assert_eq(Game.state.run.shadow_points, 0, "a spoiled rite books nothing")
	assert_eq(Game.state.run.marks.size(), 1, "but it leaves its trait")
	assert_eq(_count(&"ing_mandrake"), 1, "things kept in the slice")
	circle.take_up(&"ing_candle")
	circle.take_up(&"ing_mandrake")
	_lay_both(circle, [&"ing_mandrake", &"ing_candle"] as Array[StringName])

	var home: StringName = &"plc_home_house_1"
	Game.state.run.places_seen[&"poi_house_1"] = Clock.day()
	assert_true(Rites.known_homes().has(home), "a house gone by can be named: %s" % [Rites.known_homes()])
	assert_false(Rites.known_homes().has(&"plc_home_house_2"), "one never seen cannot")
	await _face(circle.heart, 1.3)
	circle.open_houses()
	await _frames(3)
	assert_eq(_main.player.state_id, PlayerFsm.Id.RITUAL)
	circle.menu.chosen.emit(home)
	circle.menu.close()
	await _frames(3)
	assert_eq(_main.player.state_id, PlayerFsm.Id.FREE)
	_rites.clear()
	_hold_the_chant()
	assert_true(circle.begin_chant())
	await _frames(3)
	assert_eq(_main.player.state_id, PlayerFsm.Id.RITUAL, "at the rite")
	assert_true(await _sing(circle), "the chant ends")
	await _frames(5)
	assert_eq(_rites, [true] as Array[bool])
	assert_eq(_main.player.state_id, PlayerFsm.Id.FREE)
	assert_eq(Game.state.run.shadow_points, 10)
	assert_eq(Soul.shadow(), 2)
	assert_eq(Game.state.run.deed_counts.get("deed_ritual_first:rit_small_hours", 0), 1)
	assert_eq(_count(&"ing_candle"), 0)
	assert_eq(_count(&"ing_mandrake"), 0)
	assert_eq(Game.state.run.sleeping_house, home)
	assert_true(Rites.is_house_asleep(home))
	assert_eq(Game.state.run.last_rite.get("id", ""), "rit_small_hours")
	assert_false(root.is_grown(), "the root is not back the same night")
	assert_eq(circle.flame, RiteRun.Flame.BLUE, "the candle burns on blue")


func test_the_house_that_sleeps_and_its_neighbour() -> void:
	await _open()
	await _at_the_crossroads(23.0)
	var village: VillageDirector = VillageDirector.current()
	var homes: Array[StringName] = []
	for id: StringName in village.people():
		var home: PlaceDef = village.home_of(id)
		if home != null and home.indoors and home.door_id != &"" and village.is_asleep(id) and not homes.has(home.id) \
				and (homes.is_empty() or home.door_id != village.place_def(homes[0]).door_id):
			homes.append(home.id)
	assert_true(homes.size() >= 2, "two houses with sleepers")
	Game.state.run.sleeping_house = homes[0]
	Game.state.run.sleeping_until = float(Clock.day() + 1) * 24.0
	assert_true(Rites.door_asleep(village.place_def(homes[0]).door_id))
	assert_false(Rites.door_asleep(village.place_def(homes[1]).door_id))
	await _walk_about_in(homes[0])
	assert_eq(_trespasses(), 0, "nobody wakes under the candle")
	await _walk_about_in(homes[1])
	assert_true(_trespasses() > 0, "the neighbour still cries out")
	Clock.set_hour(5.0)
	Game.state.time.day += 1
	assert_false(Rites.is_house_asleep(homes[0]), "dawn ends it")


func _walk_about_in(home_id: StringName) -> void:
	var home: PlaceDef = VillageDirector.current().place_def(home_id)
	var p: Player = _main.player
	p.scripted = true
	p.feed(PlayerCommand.new())
	for i: int in range(720):
		p.velocity = Vector3.ZERO
		p.global_position = home.position + Vector3.UP * 0.1
		await _tree.physics_frame


func _trespasses() -> int:
	var n: int = 0
	for key: String in Game.state.run.deed_counts:
		if key.begins_with("deed_trespass"):
			n += Game.state.run.deed_counts[key]
	return n


func test_spoiled_at_shadow_three_something_stands_behind() -> void:
	await _open()
	await _at_the_crossroads(22.0)
	var circle: RiteCircle = _site().circle
	Soul.debug_set_shadow(3)
	Game.add_item(&"ing_mandrake", 1)
	circle.draw_ring()
	_lay_both(circle, [&"ing_mandrake", &"ing_candle"] as Array[StringName])
	await _face(circle.heart, 1.3)
	var demons: int = _demons()
	var p: Player = _main.player
	_hold_the_chant()
	assert_true(circle.begin_chant())
	await _frames(330)
	p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT] as Array[StringName], [] as Array[StringName]))
	p.set_look(p.rotation.y + PI, 0.0)
	await _frames(100)
	assert_false(circle.chanting, "turned from the candle")
	assert_eq(p.state_id, PlayerFsm.Id.FREE)
	assert_eq(_demons(), demons + 1)
	var spot: Vector3 = Rites.demon_place(p, circle.global_position)
	assert_false(ValleyGround.is_holy(Vector2(spot.x, spot.z)))
	assert_almost(spot.y, _main.ground_y(spot.x, spot.z), 0.2, "on the land itself")
	assert_true(spot.distance_to(circle.global_position) > 5.0, "not at his elbow: %s" % spot)
	assert_eq(_count(&"ing_candle"), 1)
	assert_eq(_count(&"ing_mandrake"), 1)
	assert_eq(_rites, [false] as Array[bool])


func _demons() -> int:
	var n: int = 0
	for node: Node in _tree.get_nodes_in_group(&"combat_actor"):
		var a: CombatActor = node as CombatActor
		if a.actor_def != null and a.actor_def.id == &"en_demon" and a.is_alive():
			n += 1
	return n


func test_a_save_in_the_middle_of_a_rite_loads_outside_it() -> void:
	await _open()
	await _at_the_crossroads(22.0)
	var circle: RiteCircle = _site().circle
	Game.add_item(&"ing_mandrake", 1)
	circle.draw_ring()
	_lay_both(circle, [&"ing_mandrake", &"ing_candle"] as Array[StringName])
	await _face(circle.heart, 1.3)
	_hold_the_chant()
	assert_true(circle.begin_chant())
	await _frames(30)
	assert_true(circle.chanting)
	assert_true(Saves.save_now())
	await _close()
	Game.new_game(99)
	await _open()
	await _frames(30)
	var site: RiteSite = _site()
	assert_ne(_main.player.state_id, PlayerFsm.Id.RITUAL)
	assert_false(site.circle.chanting)
	assert_eq(_count(&"ing_candle"), 1)
	assert_eq(_count(&"ing_mandrake"), 1)
	assert_true(Rites.knows(Rites.SMALL_HOURS))
	assert_true(site.circle.is_drawn(), "the scratched ring is still there")
	assert_eq(_count(&"ing_candle"), 1, "no second gift")


func test_the_house_list_opens_at_its_first_name() -> void:
	var before: float = UiTheme.user_scale
	UiTheme.user_scale = 2.0
	var port: SubViewport = SubViewport.new()           # the headless window is 64 px wide
	port.size = Vector2i(1920, 1080)
	_tree.root.add_child(port)
	var menu: RiteMenu = RiteMenu.new()
	port.add_child(menu)
	await _frames(2)
	var homes: Array[StringName] = []
	for i: int in range(8):
		homes.append(StringName("plc_home_house_%d" % (i + 1)))
	for i: int in range(5):
		homes.append(StringName("plc_home_square_row_%d" % (i + 1)))
	homes.append(&"plc_home_smith")
	for again: int in range(2):
		menu.open(homes, null)
		await _frames(6)
		var first: Button = menu.rows[homes[0]]
		var scroll: ScrollContainer = first.get_parent().get_parent() as ScrollContainer
		assert_true(first.has_focus(), "the first name is chosen")
		assert_true(scroll.get_global_rect().grow(1.0).encloses(first.get_global_rect()), "and seen (%d)" % again)
		menu.rows[homes[13]].grab_focus()
		await _frames(3)
		menu.close()
	port.queue_free()
	UiTheme.user_scale = before
