extends TestCase
## The journal as a node in the tree, with a real death on the Bus, written to a real save file and read back.

const SLOT: StringName = &"valley_1"

var _dir: String
var _journal: Journal
var _changed: Array[StringName] = []


func before_each() -> void:
	_dir = OS.get_cache_dir().path_join("sfsr_journal_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	_changed = []
	Game.new_game(1)


func after_each() -> void:
	Saves.service.end()
	if _journal != null:
		_journal.free()
		_journal = null
	if DirAccess.dir_exists_absolute(_dir):
		for f: String in DirAccess.get_files_at(_dir):
			DirAccess.remove_absolute(_dir.path_join(f))
		DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _start() -> void:
	_journal = Journal.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_journal)
	_journal.changed.connect(func(page: StringName) -> void: _changed.append(page))


func test_the_book_is_written_and_comes_back_from_the_file() -> void:
	_start()
	_journal.look()
	assert_eq(_changed, [&"days"] as Array[StringName], "the arrival; what was there at the first look is not new")
	_changed.clear()
	Game.set_flag(&"met_baker")
	_journal.look()
	assert_true(_changed.has(&"people") and _changed.has(&"days"), str(_changed))
	Game.kill_npc(&"npc_priest", &"player", 1)             # the Bus tells the journal
	assert_true(Journal.knows_dead(&"npc_priest"))
	Soul.find_truth(&"tru_dose")
	Soul.speak_truth(&"tru_dose", &"npc_herbalist")        # ...and of the elder
	_journal.look()
	Journal.see_place(Vector3(0.0, 0.0, 0.0))
	var written: Array[Dictionary] = Game.state.run.day_notes.duplicate(true)
	var before: Array = _words()

	Saves.service.begin(SaveStore.new(_dir), SLOT)
	assert_true(Saves.save_now(), "written")
	Game.new_game(99)
	assert_eq(Game.state.run.day_notes.size(), 0)
	assert_true(Saves.load_slot(SLOT), "read")
	assert_eq(Game.state.run.day_notes, written)
	assert_eq(Game.state.run.truth_elder.get(&"tru_dose", &""), &"npc_herbalist")
	assert_true(Game.state.run.places_seen.has(&"poi_square"))
	_changed.clear()
	_journal.look()
	assert_eq(_changed, [] as Array[StringName], "a loaded book holds nothing new")
	assert_eq(Game.state.run.day_notes, written, "and writes nothing twice")
	assert_eq(_words(), before)


## A dead key person is known once their body stands before the player's eyes, not through a wall and not from far off.
func test_a_body_is_known_once_it_is_seen() -> void:
	_start()
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	var stage: Node3D = Node3D.new()
	tree.root.add_child(stage)
	var def: ActorDef = Content.actor(&"npc_baker")
	var body: CombatActor = def.scene.instantiate() as CombatActor
	body.fixed_id = &"npc_baker"
	body.civil = true
	body.actor_def = def
	stage.add_child(body)
	body.lie_dead()
	Game.kill_npc(&"npc_baker", &"en_wolf_timber", 0)
	var camera: Camera3D = Camera3D.new()
	stage.add_child(camera)
	var wall: StaticBody3D = StaticBody3D.new()
	wall.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(20.0, 10.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 0.0, 2.5)
	stage.add_child(wall)
	camera.look_at_from_position(Vector3(0.0, 1.6, Journal.tuning().body_seen_m + 3.0), Vector3(0.0, 0.4, 0.0))
	for i: int in range(3):
		await tree.physics_frame
	_journal.see_bodies(camera)
	assert_false(Journal.knows_dead(&"npc_baker"), "too far")
	camera.look_at_from_position(Vector3(0.0, 1.6, 5.0), Vector3(0.0, 0.4, 0.0))
	await tree.physics_frame
	_journal.see_bodies(camera)
	assert_false(Journal.knows_dead(&"npc_baker"), "a wall is between")
	stage.remove_child(wall)
	wall.free()
	await tree.physics_frame
	_journal.see_bodies(camera)
	assert_true(Journal.knows_dead(&"npc_baker"), "seen")
	stage.free()


func _words() -> Array:
	var out: Array = []
	for page: JournalPage in Journal.pages():
		out.append([page.kind, page.blocks.duplicate(true)])
	return out
