extends TestCase
## M3-02: the picture of a conversation. The talk is driven by hand through the interface of studio/talk/plan.md, so that only the
## picture is under test: what shows, where it stands at every size, and that nothing is left when the talk is over.

const HUD: String = "res://scenes/ui/hud.tscn"
const SCREENS: Array[Vector2] = [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440), Vector2(3440, 1440)]
const SCALES: Array[float] = [0.75, 1.0, 1.5, 2.0]
const HOLD: float = 0.4


## The service with no rules behind it.
class FakeTalks:
	extends TalkService
	var hold: float = 0.0

	func _ready() -> void:
		pass

	func _process(_delta: float) -> void:
		pass

	func _physics_process(_delta: float) -> void:
		pass

	func _exit_tree() -> void:
		talk = null                                   # it was never connected the service's way
		super()

	func cede_fraction() -> float:
		return hold


var _tree: SceneTree
var _view: SubViewport = null
var _hud: CanvasLayer = null
var _talks: FakeTalks = null
var _talk: Talk = null


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	UiTheme.user_scale = 1.0


func after_each() -> void:
	Bus.cede_withdrawn.emit()
	UiTheme.user_scale = 1.0
	if _view != null:
		_view.queue_free()
		_view = null
	if _talks != null:
		_talks.queue_free()
		_talks = null
	await _frames(2)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.process_frame


func _make(screen: Vector2, scale: float = 1.0) -> void:
	UiTheme.user_scale = scale
	_view = SubViewport.new()
	_view.size = Vector2i(screen)
	_tree.root.add_child(_view)
	_hud = (load(HUD) as PackedScene).instantiate() as CanvasLayer
	_view.add_child(_hud)
	await _frames(2)


func _service() -> void:
	_talks = FakeTalks.new()
	_tree.root.add_child(_talks)


func _picture() -> DialogueView:
	return _hud.get_node("DialogueView") as DialogueView


func _cede() -> CedePrompt:
	return _hud.get_node("CedePrompt") as CedePrompt


## `length` characters of ordinary words, ending in no space.
static func _words(length: int) -> String:
	var text: String = ""
	var word: int = 0
	while text.length() < length:
		text += ["water", "under", "the", "mountain", "wants", "something"][word % 6] + " "
		word += 1
	return text.left(length - 1) + "."


func _said(answers: int, tempted: bool, line_length: int = 180) -> TalkLine:
	var said: TalkLine = TalkLine.new()
	said.name_key = &"The innkeeper"
	said.text_key = StringName(_words(line_length))
	for i: int in range(answers):
		said.choice_keys.append(StringName(_words(70)))
	if tempted:
		said.cede_sin = Enums.Sin.PRIDE
		said.whisper_key = StringName(_words(70))
	return said


func _open(said: TalkLine) -> void:
	_talk = Talk.new(DialogueDef.new())
	_talk.line = said
	_talks.talk = _talk
	_talks.opened.emit(_talk)
	_talk.line_shown.emit(said)


func _close(reason: StringName = &"end") -> void:
	var was: Talk = _talk
	was.line = null
	_talks.talk = null
	was.closed.emit(reason)


func test_every_size_and_scale_fits_without_overlap() -> void:
	_service()
	for screen: Vector2 in SCREENS:
		for scale: float in SCALES:
			await _make(screen, scale)
			for brink: bool in [false, true]:
				_open(_said(4, true))
				Bus.cede_offered.emit(Enums.Sin.AVARICE, brink)
				await _frames(3)
				var at: String = "%dx%d at %.2f, brink %s" % [int(screen.x), int(screen.y), scale, brink]
				_check(screen, at)
				_close()
				Bus.cede_withdrawn.emit()
			_view.queue_free()
			_view = null
			await _frames(2)


func _check(screen: Vector2, at: String) -> void:
	var box: DialogueView.Layout = _picture().box
	assert_not_null(box, at)
	if box == null:
		return
	var red: Rect2 = _cede().plate.get_global_rect()
	var parts: Dictionary[String, Rect2] = {"whisper": box.whisper, "plate": box.plate, "red prompt": red}
	var whole: Rect2 = Rect2(Vector2.ZERO, screen)
	for part: String in parts:
		assert_true(parts[part].has_area() and whole.encloses(parts[part]), "%s on screen, %s: %s" % [part, at, parts[part]])
	_apart(parts, at)
	var inside: Dictionary[String, Rect2] = {"name": box.name_box, "line": box.line_box}
	for i: int in range(box.answers.size()):
		inside["answer %d" % (i + 1)] = box.answers[i]
		assert_true(box.answers[i].encloses(box.answer_texts[i]), "answer %d holds its words, %s" % [i + 1, at])
	assert_eq(box.answers.size(), 4, at)
	for part: String in inside:
		assert_true(inside[part].has_area() and box.plate.encloses(inside[part]), "%s on the plate, %s: %s" % [part, at, inside[part]])
	_apart(inside, at)
	assert_false((_hud.get_node("InteractPrompt") as InteractPrompt).plate.visible, "no interact prompt, " + at)


func _apart(parts: Dictionary[String, Rect2], at: String) -> void:
	var names: Array = parts.keys()
	for i: int in range(names.size()):
		for j: int in range(i + 1, names.size()):
			var a: String = names[i]
			var b: String = names[j]
			assert_false(parts[a].intersects(parts[b]), "%s and %s overlap, %s: %s %s" % [a, b, at, parts[a], parts[b]])


func test_at_the_usual_size_it_clears_the_stamina_bar_the_wound_plate_and_the_middle() -> void:
	_service()
	for screen: Vector2 in SCREENS:
		await _make(screen)
		_open(_said(4, true))
		await _frames(3)
		var box: DialogueView.Layout = _picture().box
		var s: float = UiTheme.pixel_scale(screen.y)
		var wound_right: float = (WoundIndicator.MARGIN_X + WoundIndicator.PLATE_W) * maxf(s, 0.8)
		# At 720p four long answers need a wider plate than the room beside the wound plate: checked from 1080p up.
		if screen.y >= 1080.0:
			assert_true(box.plate.position.x >= wound_right, "clear of the wound plate at %d wide: %s" % [int(screen.x), box.plate])
		assert_true(box.cede_slot.end.y <= screen.y - StaminaIndicator.BOTTOM_GAP * s, "clear of the stamina bar")
		assert_true(screen.y < 1080.0 or _off_the_face(box.whisper, screen), "off the face: %s" % box.whisper)
		_close()
		_view.queue_free()
		_view = null
		await _frames(2)


## The usual plate with the two standing rows (Brucius, "A guest's."): Satan's sentence goes above the head, and the plate
## leaves the face free.
func test_satans_sentence_and_the_plate_leave_the_face_free() -> void:
	_service()
	for screen: Vector2 in SCREENS:
		await _make(screen)
		var said: TalkLine = _said(4, false, 20)
		said.standing = 2
		said.whisper_key = StringName(_words(62))
		_open(said)
		await _frames(3)
		var box: DialogueView.Layout = _picture().box
		var at: String = "%dx%d" % [int(screen.x), int(screen.y)]
		assert_true(_off_the_face(box.whisper, screen), "%s: %s" % [at, box.whisper])
		assert_true(box.plate.position.y >= screen.y * DialogueView.CALM_TOP, "%s: %s" % [at, box.plate])
		_close()
		_view.queue_free()
		_view = null
		await _frames(2)


static func _off_the_face(r: Rect2, screen: Vector2) -> bool:
	return r.position.y >= screen.y * DialogueView.CALM_TOP or r.end.y <= screen.y * DialogueView.HEAD_TOP


func test_hidden_before_shown_on_a_line_gone_after_close() -> void:
	await _make(SCREENS[1])
	var picture: DialogueView = _picture()
	assert_false(picture.visible, "nothing without a service")
	_service()                                                  # it appears after the HUD
	await _frames(3)
	assert_false(picture.visible, "nothing without a talk")
	var prompt: InteractPrompt = _hud.get_node("InteractPrompt") as InteractPrompt
	Bus.focus_changed.emit(&"PROMPT_SLEEP")
	await _frames(20)
	assert_true(prompt.is_showing())
	_open(_said(2, false))
	await _frames(20)
	assert_true(picture.is_showing())
	assert_false(prompt.is_showing(), "the interact prompt gives way")
	prompt.hold_back(false)                                     # the action ring says so every frame
	assert_false(prompt.plate.visible, "and stays away while the talk is open")
	assert_false(picture.box.go_on.has_area(), "answers: no mark to go on")
	assert_false(picture.box.whisper.has_area(), "no temptation: no whisper")
	var plate: Rect2 = picture.box.plate
	var next: TalkLine = _said(0, false, 40)
	_talk.line = next
	_talk.line_shown.emit(next)
	await _frames(2)
	assert_eq(picture.line, next)
	assert_true(picture.box.go_on.has_area() and picture.box.plate.encloses(picture.box.go_on), "no answers: the mark")
	assert_almost(picture.box.plate.end.y, plate.end.y, 0.5, "the plate keeps its foot")
	_close(&"left")
	assert_false(picture.visible, "gone at once")
	await _frames(2)
	assert_null(picture.line)
	assert_true(prompt.plate.visible, "the interact prompt is back")


func test_a_talk_that_was_already_open_is_picked_up() -> void:
	_service()
	_talk = Talk.new(DialogueDef.new())
	_talk.line = _said(2, false)
	_talks.talk = _talk
	await _make(SCREENS[1])
	await _frames(20)
	assert_true(_picture().is_showing())


func test_the_chosen_answer_follows_selected_without_a_signal() -> void:
	_service()
	await _make(SCREENS[1])
	_open(_said(4, false))
	await _frames(2)
	assert_eq(_picture().chosen, 0)
	_talk.selected = 2
	await _frames(2)
	assert_eq(_picture().chosen, 2)


func test_the_red_prompt_docks_under_the_plate_and_reads_the_talks_hold() -> void:
	_service()
	await _make(SCREENS[1])
	var cede: CedePrompt = _cede()
	var own_top: float = cede.plate.get_global_rect().position.y
	_open(_said(3, true))
	Bus.cede_offered.emit(Enums.Sin.PRIDE, false)
	_talks.hold = HOLD
	await _frames(20)
	assert_true(cede.is_showing())
	assert_true(cede.plate.get_global_rect().position.y >= _picture().box.plate.end.y, "under the plate")
	assert_almost(cede.fill.value, HOLD, 0.002, "the bar is the talk's")
	_close(&"harm")
	assert_false(cede.is_showing(), "the temptation goes with the talk")
	assert_almost(cede.plate.modulate.a, 0.0, 0.001, "with no fade")
	await _frames(3)
	assert_almost(cede.plate.get_global_rect().position.y, own_top, 1.0, "back in its own place")
	Bus.cede_offered.emit(Enums.Sin.IRE, false)
	await _frames(20)
	assert_almost(cede.fill.value, 0.0, 0.002, "no talk, no player: nothing held")


func test_a_prompt_that_now_offers_something_else_survives_the_close() -> void:
	_service()
	await _make(SCREENS[1])
	_open(_said(3, false))
	await _frames(2)
	Bus.cede_offered.emit(Enums.Sin.IRE, false)
	await _frames(20)
	_close(&"harm")
	assert_true(_cede().is_showing(), "Ire's offer is not the talk's")


func test_a_talk_replaced_at_once_leaves_only_the_new_one() -> void:
	_service()
	await _make(SCREENS[1])
	_open(_said(4, true))
	Bus.cede_offered.emit(Enums.Sin.PRIDE, false)
	await _frames(5)
	var first: Talk = _talk
	_close(&"forced")
	Bus.cede_withdrawn.emit()
	var second: TalkLine = _said(1, false, 30)
	_open(second)
	await _frames(3)
	assert_eq(_picture().line, second)
	assert_false(_cede().is_showing())
	first.closed.emit(&"forced")                                # a late word from the old one changes nothing
	first.line_shown.emit(_said(4, true))
	await _frames(2)
	assert_eq(_picture().line, second)
	assert_true(_picture().visible)


func test_a_real_talk_from_begin_to_end() -> void:
	_service()
	await _make(SCREENS[1])
	var def: DialogueDef = DialogueDef.new()
	def.id = &"dlg_test"
	def.npc_id = &"npc_test"
	def.start_id = &"first"
	var first: DialogueNode = DialogueNode.new()
	first.id = &"first"
	first.text_key = &"You were up in the night."
	var good_day: DialogueChoice = DialogueChoice.new()
	good_day.text_key = &"Good day."
	good_day.next_id = &"second"
	first.choices.append(good_day)
	var second: DialogueNode = DialogueNode.new()
	second.id = &"second"
	second.text_key = &"And to you."
	def.nodes.append(first)
	def.nodes.append(second)
	var talk: Talk = Talk.new(def)
	_talks.talk = talk
	_talks.opened.emit(talk)                                    # before begin, as the service does
	await _frames(2)
	assert_false(_picture().visible, "no line yet")
	talk.begin()
	await _frames(2)
	assert_eq(_picture().box.answers.size(), 3, "one answer, \"Say nothing...\" and \"Leave...\"")
	talk.confirm()
	await _frames(2)
	assert_eq(_picture().line.text_key, &"And to you.")
	assert_true(_picture().box.go_on.has_area())
	talk.confirm()
	assert_false(_picture().visible, "gone with the talk")
	_talks.talk = null


func test_nothing_left_after_ten_talks() -> void:
	_service()
	await _make(SCREENS[1])
	var children: int = _picture().get_child_count()
	var talks: Array[Talk] = []
	for i: int in range(10):
		_open(_said(i % 5, i % 2 == 0))
		talks.append(_talk)
		await _frames(3)
		_close()
		await _frames(1)
	assert_false(_picture().visible)
	assert_null(_picture().line)
	assert_null(_picture().box)
	assert_eq(_picture().get_child_count(), children)
	assert_false(_cede().is_showing())
	for talk: Talk in talks:
		assert_eq(talk.line_shown.get_connections().size(), 0, "no connection left")
		assert_eq(talk.closed.get_connections().size(), 0)


## A counter with its eight rows (M3-10): the words of each row are the name, the count and today's price.
func test_a_full_counter_fits_at_every_size() -> void:
	_service()
	var said: TalkLine = TalkLine.new()
	said.name_key = &"The blacksmith"
	said.text_key = StringName(_words(90))
	said.counter = true
	for i: int in range(7):
		said.choice_keys.append(&"ITEM_FILINGS_NAME")
		said.counts.append(5)
		said.prices.append(38)
	said.choice_keys.append(Talk.LEAVE_KEY)
	for screen: Vector2 in SCREENS:
		for scale: float in SCALES:
			await _make(screen, scale)
			_open(said)
			await _frames(3)
			var at: String = "%dx%d at %.2f" % [int(screen.x), int(screen.y), scale]
			var box: DialogueView.Layout = _picture().box
			assert_eq(box.answers.size(), 8, at)
			assert_true(Rect2(Vector2.ZERO, screen).encloses(box.plate), "%s: on screen %s" % [at, box.plate])
			assert_true(box.plate.encloses(box.answers[7]) and box.plate.encloses(box.line_box), at)
			_close()
			_view.queue_free()
			_view = null
			await _frames(2)
	assert_eq(said.row_text(0), "Iron filings (5): 38 pennies")


## Four answers, the two standing rows and a temptation: all of it stays on the screen, the standing rows a little apart.
func test_the_standing_rows_stand_apart_and_all_fits() -> void:
	_service()
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)] as Array[Vector2]:
		await _make(screen)
		var said: TalkLine = _said(4, true)
		said.choice_keys.append(Talk.SILENCE_KEY)
		said.choice_keys.append(Talk.WALK_KEY)
		said.standing = 2
		_open(said)
		Bus.cede_offered.emit(Enums.Sin.PRIDE, false)
		await _frames(3)
		var at: String = "%dx%d" % [int(screen.x), int(screen.y)]
		var box: DialogueView.Layout = _picture().box
		var whole: Rect2 = Rect2(Vector2.ZERO, screen)
		var red: Rect2 = _cede().plate.get_global_rect()
		assert_eq(box.answers.size(), 6, at)
		for part: Rect2 in [box.whisper, box.plate, red] as Array[Rect2]:
			assert_true(part.has_area() and whole.encloses(part), "on screen %s: %s" % [at, part])
		_apart({"whisper": box.whisper, "plate": box.plate, "red prompt": red}, at)
		for row: Rect2 in box.answers:
			assert_true(box.plate.encloses(row), "%s: %s" % [at, row])
		var usual: float = box.answers[1].position.y - box.answers[0].end.y
		var apart: float = box.answers[4].position.y - box.answers[3].end.y
		assert_true(apart > usual + 4.0, "%s: a larger gap above them (%.1f, %.1f)" % [at, apart, usual])
		assert_almost(box.answers[5].position.y - box.answers[4].end.y, usual, 0.5, at)
		assert_eq(said.row_text(4), "Say nothing...")
		# A silence: the same layout, nothing moves.
		var plate: Rect2 = box.plate
		said.paused = true
		await _frames(2)
		assert_eq(_picture().box.plate, plate, "the plate stays, " + at)
		_close()
		Bus.cede_withdrawn.emit()
		_view.queue_free()
		_view = null
		await _frames(2)


## Satan over a line with no temptation: the whisper's place and italic, above four answers and the two standing rows.
func test_a_voice_fits_over_the_longest_list() -> void:
	_service()
	for screen: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080)]:
		await _make(screen)
		var said: TalkLine = _said(6, false)
		said.standing = 2
		said.whisper_key = StringName(_words(90))
		_open(said)
		await _frames(3)
		var box: DialogueView.Layout = _picture().box
		var at: String = "%dx%d" % [int(screen.x), int(screen.y)]
		assert_true(box.whisper.has_area() and Rect2(Vector2.ZERO, screen).encloses(box.whisper), "on screen, %s: %s" % [at, box.whisper])
		assert_true(Rect2(Vector2.ZERO, screen).encloses(box.plate), "%s: %s" % [at, box.plate])
		assert_false(box.whisper.intersects(box.plate), "above the plate, " + at)
		assert_true(_off_the_face(box.whisper, screen), "off the face, %s: %s" % [at, box.whisper])
		assert_eq(box.answers.size(), 6)
		for row: Rect2 in box.answers:
			assert_true(box.plate.encloses(row), "%s: %s" % [at, row])
		assert_false(_cede().is_showing(), "no red prompt")
		_close()
		_view.queue_free()
		_view = null
		await _frames(2)
