extends TestCase
## The journal's page of formulas (studio/craft/plan.md): each recipe known and R1's rite once its half is held.

var _journal: Journal
var _changed: Array[StringName] = []
var _added: bool = false


func before_each() -> void:
	Game.new_game(1)
	_changed = []
	_journal = Journal.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_journal)
	_journal.changed.connect(func(page: StringName) -> void: _changed.append(page))


func after_each() -> void:
	_journal.free()
	if _added:
		Content.load_dir(Content.ROOT)
		_added = false
	Game.new_game(1)


func _formulas() -> JournalPage:
	for page: JournalPage in Journal.pages():
		if page.kind == Journal.FORMULAS:
			return page
	return null


## CR-3 makes the real one; a stand-in only where it is not there yet.
func _rite() -> RitualDef:
	if Content.has_def(Rites.SMALL_HOURS):
		return Content.ritual(Rites.SMALL_HOURS)
	var rite: RitualDef = RitualDef.new()
	rite.id = Rites.SMALL_HOURS
	rite.name_key = &"ITEM_CANDLE_NAME"
	rite.lay_order = [&"ing_mandrake", &"ing_candle"]
	rite.formula_halves = [&"half_small_hours"]
	Content._defs[rite.id] = rite
	_added = true
	return rite


func test_a_recipe_learned_is_new_on_its_page_between_notes_and_people() -> void:
	_journal.look()
	assert_null(_formulas())
	_changed.clear()
	Craft.learn(&"rec_tincture")
	Game.set_flag(&"met_baker")
	_journal.look()
	assert_true(_changed.has(Journal.FORMULAS), str(_changed))
	var page: JournalPage = _formulas()
	assert_not_null(page)
	var texts: Array[String] = []
	for block: Dictionary in page.blocks:
		texts.append(str(block["text"]))
	assert_eq(texts, [tr(&"ITEM_TINCTURE_NAME"), tr(&"FORMULA_REC_TINCTURE_IN"), tr(&"FORMULA_REC_TINCTURE_DOES")] as Array[String])
	var kinds: Array[StringName] = []
	for p: JournalPage in Journal.pages():
		kinds.append(p.kind)
	assert_true(kinds.find(Journal.FORMULAS) < kinds.find(Journal.PEOPLE))
	# a save keeps the open spread by a kind's number: what was there before the formulas keeps its own
	assert_eq(JournalReader.KINDS.find(Journal.PEOPLE), 4)
	assert_eq(JournalReader.KINDS.find(Journal.DAYS), 6)
	assert_eq(JournalReader.KINDS.find(Journal.FORMULAS), 7)
	var sheet: JournalSheet = JournalSheet.lay_out(Journal.pages(), "")
	assert_true(sheet.spread_of(Journal.FORMULAS) >= 0)


func test_the_rite_with_its_order_once_the_half_is_held() -> void:
	var rite: RitualDef = _rite()
	_journal.look()
	assert_null(_formulas())
	_changed.clear()
	Game.state.run.formula_halves.append(rite.formula_halves[0])
	_journal.look()
	assert_true(_changed.has(Journal.FORMULAS), str(_changed))
	var page: JournalPage = _formulas()
	assert_eq(str(page.blocks[0]["text"]), tr(rite.name_key))
	assert_eq(str(page.blocks[1]["text"]), tr(&"FORMULA_RITE_ORDER").format({"items": "mandrake root, then corpse-tallow candle"}))
