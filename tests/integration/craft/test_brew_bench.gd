extends AiTestBase
## The bench in the running game (BrewBench, StateBrew, BrewSession) on the arena floor: the list, a brew from end to end, every
## way out of it and the hands given back, the pad. The recipes and the pockets are the test's own (BrewPantry).

var bench: BrewBench
var taken: Array[StringName] = []
var finished: Array = []
var lack: Dictionary[StringName, int] = {}
var recipes: Dictionary[StringName, RecipeDef] = {}
var bent_for: Dictionary[StringName, int] = {&"l": 0, &"r": 0}
var longest_bent: int = 0
var bent_at: String = ""


func _set_up() -> void:
	await make_world()
	Clock.set_hour(12.0)
	player.set_lantern_lit(true)
	taken = []
	finished = []
	lack = {}
	recipes = {}
	for id: StringName in [&"rec_silver_wax", &"rec_poultice"] as Array[StringName]:
		var def: RecipeDef = RecipeDef.new()
		def.id = id
		def.name_key = &"UI_CLOSE"
		def.inputs = {&"ing_test": 2} as Dictionary[StringName, int]
		def.steps = [&"grind", &"heat", &"pour"] as Array[StringName]
		def.output_id = &"alc_poultice"
		def.yield_count = 2
		recipes[id] = def
		Craft.learn(id)
	BrewPantry.recipe_of = func(id: StringName) -> RecipeDef: return recipes.get(id)
	BrewPantry.lacking_of = func(_def: RecipeDef) -> Dictionary[StringName, int]: return lack
	BrewPantry.take_of = func(def: RecipeDef) -> bool:
		taken.append(def.id)
		return true
	BrewPantry.finish_of = func(def: RecipeDef, missed: int) -> int:
		finished.append([def.id, missed])
		return 2
	bench = BrewBench.make(&"TestBench", true)
	root.add_child(bench)
	bench.global_position = player.global_position + Vector3(0.0, 0.9, -0.9)
	await frames(5)


func after_each() -> void:
	BrewPantry.reset()
	Settings.hold_toggle = false
	Settings.temptation_single_press = false
	super.after_each()
	await (Engine.get_main_loop() as SceneTree).physics_frame
	Game.new_game(1)


func _feed(held: Array[StringName] = [], pressed: Array[StringName] = [], move: Vector2 = Vector2.ZERO) -> void:
	player.feed(PlayerCommand.make(move, held, pressed))


## [weapon, weapon in the rig, off hand kind, hands put aside, lantern lit, lantern in the hand, book flag].
func _hands() -> Array:
	return [player.combat.weapon.id if player.combat.weapon != null else &"", player.combat.rig.weapon != null, player.off_hand.kind,
			player.off_hand.put_by, player.carries_lit_light(), player.lantern.held, player.combat.book_in_hands]


func _open() -> void:
	bench.trigger(player)
	await frames(3)
	assert_eq(player.state_id, PlayerFsm.Id.BREW, "at the bench")
	assert_true(bench.session.list.is_open(), "the list is out")


func _start(id: StringName = &"rec_poultice") -> void:
	await _open()
	bench.session.list.rows[id].pressed.emit()
	await frames(3)
	assert_false(bench.session.list.is_open())
	assert_not_null(bench.session.brew)


func _assert_back(before: Array, what: String) -> void:
	await frames(60)
	assert_eq(_hands(), before, what + ": the hands hold what they held")
	assert_almost(player.camera.position.length(), 0.0, 0.001, what + ": the eye is home")
	assert_false(player.state_id == PlayerFsm.Id.BREW, what)
	assert_false(bench.session != null and is_instance_valid(bench.session) and not bench.session.is_over(), what)


## Plays the step in hand well until the state is left or `until` says so.
func _work(until: Callable = Callable()) -> void:
	var angle: float = 0.0
	for i: int in range(60 * 45):
		if player.state_id != PlayerFsm.Id.BREW or (until.is_valid() and until.call()):
			return
		var brew: Brew = bench.session.brew
		var cmd: PlayerCommand = PlayerCommand.new()
		if brew.stage == Brew.Stage.WORK:
			match brew.step_id():
				Brew.GRIND:
					angle += 0.3
					cmd.look = Vector2.from_angle(angle) * 0.05
				Brew.HEAT:
					if brew.heat < 0.66:
						cmd.held[InputActions.INTERACT] = true
				Brew.POUR:
					if brew.fill < brew.tuning.pour_line - 0.001:
						cmd.held[InputActions.INTERACT] = true
		player.feed(cmd)
		await frames(1)
		_watch_wrists(brew)
	fail("the brew never ended")


## How far past what a wrist can (FpWrist) one was bent for longest, on a hold or on its way, and where.
func _watch_wrists(brew: Brew) -> void:
	if bench.session == null or bench.session.hands == null:
		return
	for s: StringName in FpArms.SIDES:
		var past: bool = FpWrist.excess(bench.session.hands.bend_of(s)) > 30.0
		bent_for[s] = bent_for[s] + 1 if past else 0
		if bent_for[s] > longest_bent:
			longest_bent = bent_for[s]
			bent_at = "%s, %s at %s" % [s, brew.step_id(), bench.session.hands.key_of(s)]


func test_the_list_names_what_is_lacking_and_closes_without_a_thing_changed() -> void:
	await _set_up()
	var before: Array = _hands()
	lack = {&"ing_test": 1} as Dictionary[StringName, int]
	await _open()
	var row: Button = bench.session.list.rows[&"rec_poultice"]
	assert_true(row.disabled, "what is lacking cannot be chosen")
	assert_true(row.text.contains("ing_test 1"), row.text)
	assert_eq(_hands(), before, "looking at the list takes no hands")
	_feed([InputActions.INTERACT], [InputActions.INTERACT])
	await frames(3)
	await _assert_back(before, "the use key")
	assert_eq(taken, [] as Array[StringName])


func test_a_whole_brew_takes_the_inputs_once_the_grinding_is_done_and_gives_the_product() -> void:
	await _set_up()
	var before: Array = _hands()
	var yaw: float = player.rotation.y
	var pitch: float = player.head.rotation.x
	await _start()
	assert_null(player.combat.rig.weapon, "no weapon in the hands")
	assert_false(player.lantern.held, "no lantern")
	await frames(80)
	assert_true(player.camera.global_position.distance_to(bench.global_position) < 0.75, "the eye is over the bench")
	assert_eq(taken, [] as Array[StringName], "nothing is taken before the grinding is done")
	await _work(func() -> bool: return bench.session.brew.step_id() == Brew.HEAT)
	assert_eq(taken, [&"rec_poultice"] as Array[StringName])
	assert_eq(player.rotation.y, yaw, "circling did not turn the player")
	assert_eq(player.head.rotation.x, pitch)
	await _work()
	assert_eq(finished, [[&"rec_poultice", 0]])
	assert_true(longest_bent < 15, "no wrist is broken: %d ticks, %s" % [longest_bent, bent_at])
	assert_eq(taken.size(), 1)
	assert_true(bench.session.line.is_showing(), "a line says what was made")
	assert_true(bench.session.line.layer > (load(MotionBlurTuning.PATH) as MotionBlurTuning).layer, "and nothing that moves smears it")
	await _assert_back(before, "done")


func test_left_before_the_grinding_is_done_nothing_is_lost_after_it_all() -> void:
	await _set_up()
	var before: Array = _hands()
	await _start()
	await frames(150)
	_feed([], [], Vector2(0.0, -1.0))
	await frames(3)
	_feed()
	await _assert_back(before, "a step back")
	assert_eq(taken, [] as Array[StringName])
	await _start()
	await _work(func() -> bool: return bench.session.brew.step_id() == Brew.HEAT)
	_feed([], [], Vector2(0.0, -1.0))
	await frames(3)
	_feed()
	await _assert_back(before, "a step back at the coals")
	assert_eq(taken.size(), 1, "what was ground is gone")
	assert_eq(finished, [])


func test_a_blow_a_talk_and_death_end_it_and_give_the_hands_back() -> void:
	await _set_up()
	var before: Array = _hands()
	await _start()
	await frames(30)
	player.struck.emit(null, null)
	await frames(3)
	await _assert_back(before, "a blow")
	_feed()
	await _start()
	await frames(30)
	assert_true(player.request_state(PlayerFsm.Id.STAGGER), "a stagger takes him from the bench")
	await frames(120)
	await _assert_back(before, "a stagger")
	_feed()
	await _start()
	await frames(30)
	assert_true(player.request_state(PlayerFsm.Id.DIALOGUE), "somebody speaks to him")
	player.request_state(PlayerFsm.Id.FREE)
	await frames(3)
	await _assert_back(before, "a talk")
	_feed()
	await _start()
	await frames(70)
	assert_true(player.request_state(PlayerFsm.Id.DOWN))
	assert_false(player.off_hand.put_by)
	assert_false(player.combat.book_in_hands)


func test_bow_and_crossbow_come_back_to_the_hands_whole() -> void:
	await _set_up()
	for id: StringName in [&"wpn_bow", &"wpn_crossbow"] as Array[StringName]:
		var def: WeaponDef = Content.weapon(id)
		assert_not_null(def, String(id))
		player.combat.weapons.append(def)
	await frames(5)
	for id: StringName in [&"wpn_bow", &"wpn_crossbow"] as Array[StringName]:
		player.combat.equip_slot(player.combat.weapons.find(Content.weapon(id)))
		await frames(90)
		var before: Array = _hands()
		assert_eq(before[0], id)
		await _start()
		assert_null(player.combat.rig.weapon)
		await frames(40)
		player.struck.emit(null, null)
		await frames(90)
		await _assert_back(before, String(id))
		_feed([InputActions.BLOCK], [InputActions.BLOCK])
		await frames(40)
		_feed()
		await frames(40)


func test_the_toggle_and_the_single_press_settings_reach_the_brew() -> void:
	await _set_up()
	Settings.hold_toggle = true
	Settings.temptation_single_press = true
	await _start()
	assert_true(bench.session.brew.toggle)
	assert_true(bench.session.brew.single)
	assert_eq(BrewSession.step_words(Brew.HEAT, true, true), &"BREW_HEAT_SINGLE")
	assert_eq(BrewSession.step_words(Brew.HEAT, false, true), &"BREW_HEAT_TOGGLE")
	assert_eq(BrewSession.step_words(Brew.GRIND, false, true), &"BREW_GRIND")
	for words: StringName in [&"BREW_GRIND", &"BREW_HEAT", &"BREW_POUR"] as Array[StringName]:
		for tail: String in ["", "_SINGLE", "_TOGGLE"]:
			if words == &"BREW_GRIND" and tail == "_TOGGLE":
				continue
			var key: String = String(words) + tail
			assert_ne(String(TranslationServer.translate(StringName(key))), key, "a line for " + key)


func _pad(button: JoyButton) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func test_the_pad_chooses_stirs_with_the_stick_and_b_leaves() -> void:
	await _set_up()
	var before: Array = _hands()
	await _open()
	_pad(JOY_BUTTON_B)
	await frames(3)
	await _assert_back(before, "B on the list")
	await _open()
	_pad(JOY_BUTTON_A)
	await frames(3)
	assert_not_null(bench.session.brew, "A takes the row that has the focus")
	await frames(90)
	var angle: float = 0.0
	for i: int in range(120):
		angle += 0.12                                   # the right stick held and turned
		var cmd: PlayerCommand = PlayerCommand.new()
		cmd.look = Vector2.from_angle(angle) * 0.04
		player.feed(cmd)
		await frames(1)
	assert_true(bench.session.brew.fine > 0.1, "the stick grinds: %.2f" % bench.session.brew.fine)
	_pad(JOY_BUTTON_B)
	await frames(3)
	await _assert_back(before, "B at the mortar")


func test_the_leaf_teaches_its_two_formulas_and_is_gone() -> void:
	await _set_up()
	Game.state.run.recipes.clear()
	await frames(3)
	assert_true(bench.leaf.visible)
	assert_true(bench.leaf.is_available(player))
	bench.leaf.trigger(player)
	await frames(3)
	assert_true(Craft.known().has(&"rec_silver_wax") and Craft.known().has(&"rec_poultice"))
	assert_false(bench.leaf.visible)
	assert_eq(bench.leaf.collision_layer, 0, "the eye goes past it")


func test_the_bench_is_offered_again_only_after_it_is_left_and_not_while_brewing() -> void:
	await _set_up()
	assert_true(bench.is_available(player))
	await _open()
	assert_false(bench.is_available(player))
	_feed([InputActions.INTERACT], [InputActions.INTERACT])
	await frames(1)
	assert_false(bench.is_available(player), "the press that left does not open it again")
	_feed()
	await frames(5)
	assert_true(bench.is_available(player))


## Text at its largest: the page stays on the screen, its title and Close in view, and the rows scroll to what has the focus.
func test_the_list_at_the_largest_text_stays_on_the_screen() -> void:
	await _set_up()
	var before: float = UiTheme.user_scale
	UiTheme.user_scale = 2.0
	for i: int in range(6):
		var def: RecipeDef = recipes[&"rec_poultice"].duplicate() as RecipeDef
		def.id = StringName("rec_more_%d" % i)
		recipes[def.id] = def
		Craft.learn(def.id)
	var port: SubViewport = SubViewport.new()           # the headless window is 64 px wide
	port.size = Vector2i(1920, 1080)
	root.add_child(port)
	var list: BrewList = BrewList.new()
	port.add_child(list)
	list.open(BrewPantry.known())
	await frames(8)
	var screen: Rect2 = list.close_button.get_viewport_rect()
	var panel: Control = list.scroll.get_parent().get_parent() as Control
	assert_true(screen.encloses(panel.get_global_rect()), "%s in %s" % [panel.get_global_rect(), screen])
	assert_true(screen.encloses(list.close_button.get_global_rect()), "Close in view")
	assert_true((list.scroll.get_child(0) as Control).size.y > list.scroll.size.y, "the rows scroll")
	var last: Button = list.rows.values().back()
	last.grab_focus()
	await frames(3)
	assert_true(list.scroll.get_global_rect().grow(1.0).encloses(last.get_global_rect()), "the last row is followed to")
	UiTheme.user_scale = before


func test_the_benchs_lines_name_the_pads_own_button() -> void:
	await _set_up()
	await _open()
	_pad(JOY_BUTTON_A)
	await frames(10)
	var word: String = bench.session.line.label.text
	assert_true(word.contains("[%s]" % KeyNames.of(InputActions.INTERACT, true)), word)
	assert_ne(KeyNames.of(InputActions.INTERACT, true), KeyNames.of(InputActions.INTERACT, false))
