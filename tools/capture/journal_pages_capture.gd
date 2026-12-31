extends "journal_book_capture.gd"
## The playable journal (M3-17) with a real run's pages: a real player on the square's ground, the JournalReader of the game, the
## pages it writes and its map. The game is not loaded.
## `--fixed-fps 30 ... journal_pages_capture.tscn -- --out=<dir> --size=1920x1080 --shots=first,dark,truths,stories,people,map,days,night`
## `--cheap=1 --settle=3 --msaa=0` for a software renderer. A film (frames for ffmpeg, 15 a second): `--fixed-fps 15 ... -- --size=960x540 --film=1`

const EYE: Vector2 = Vector2(4.0, 13.0)
const FPS: int = 15

var _player: Player
var _reader: JournalReader
var _film_frame: int = 0


func _build_scene() -> void:
	RenderingServer.render_loop_enabled = false       # drawn only for the pictures (needs --fixed-fps)
	var field: HeightField = _build_place()
	Game.new_game(1)
	var floor_body: StaticBody3D = StaticBody3D.new()
	floor_body.collision_layer = Layers.WORLD
	var shape: CollisionShape3D = CollisionShape3D.new()
	var box: BoxShape3D = BoxShape3D.new()
	box.size = Vector3(8.0, 1.0, 8.0)
	shape.shape = box
	floor_body.add_child(shape)
	floor_body.position = Vector3(EYE.x, field.height_at(EYE.x, EYE.y) - 0.5, EYE.y)
	world_root.add_child(floor_body)
	_player = (load("res://scenes/player/player.tscn") as PackedScene).instantiate() as Player
	world_root.add_child(_player)
	_player.global_position = Vector3(EYE.x, field.height_at(EYE.x, EYE.y) + 0.02, EYE.y)
	_player.set_look(deg_to_rad(12.0), deg_to_rad(-7.0))
	_player.feed(PlayerCommand.new())
	_player.camera.fov = FIELD_OF_VIEW
	_player.camera.current = true
	_reader = JournalReader.new()
	add_child(_reader)
	await _frames(20)


func _frames(n: int) -> void:
	for i: int in range(n):
		await get_tree().process_frame


func _press(action: StringName) -> void:
	_player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [action] as Array[StringName]))
	await get_tree().physics_frame
	await get_tree().physics_frame
	_player.feed(PlayerCommand.new())


## Draws a few frames and keeps the last.
func _grab(shot: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i: int in range(arg("settle", "5").to_int()):
		await RenderingServer.frame_post_draw
	var image: Image = viewport.get_texture().get_image()
	image.save_png(out_dir.path_join(shot + ".png"))
	outputs.append(shot + ".png")
	RenderingServer.render_loop_enabled = false
	print("[CAPTURE] shot %s" % shot)


func _at(at_hour: float, lamp: bool) -> void:
	apply_hour(at_hour)
	Clock.set_hour(at_hour)
	_player.set_lantern_lit(lamp)
	if args.has("cheap") and environment != null:      # a software renderer: leave out what the pages do not need
		environment.sdfgi_enabled = false
		environment.ssao_enabled = false
		environment.ssil_enabled = false
		environment.ssr_enabled = false
		environment.volumetric_fog_enabled = false


## Opens the book with `key`, waits until it lies open, and turns to the first spread of `kind` (&"": where it opens).
func _show(kind: StringName, key: StringName = InputActions.JOURNAL) -> void:
	RenderingServer.render_loop_enabled = false
	if not _reader.is_out():
		await _press(key)
		await _frames(45)
	if kind != &"":
		_reader.turn_to(_reader.sheet.spread_of(kind))
		await _frames(30)


func _shut() -> void:
	_reader.abort()
	await _frames(4)


func _spread_to(number: int) -> void:
	_reader.turn_to(number)
	await _frames(30)


# --- the runs -------------------------------------------------------------------------------------------------------------

func _first_day() -> void:
	Game.new_game(1)
	Journal.sync()


## A long, dark run: every Truth, every story and person, sixty days of notes, six suns.
func _dark_run(days: int) -> void:
	Game.new_game(1)
	Game.state.time.day = days - 1
	var run: RunState = Game.state.run
	var def: JournalDef = Journal.def()
	run.shadow_points = 100000
	for line: JournalDeed in def.deeds:
		run.deed_counts["%s:x" % line.deed_id] = 2
		var deed: DeedDef = Content.deed(line.deed_id)
		if deed.cap_group != &"":
			run.cap_totals[deed.cap_group] = 100
	for story: JournalStory in def.stories:
		Game.set_flag(story.flag)
	for person: JournalPerson in def.people:
		Game.set_flag(JournalRules.met_flag(person.npc_id))
	for flag: StringName in [&"heard_of_the_chains", &"heard_of_silver", &"heard_of_the_altar", &"heard_to_speak", &"met_hunter"]:
		Game.set_flag(flag)
	for id: StringName in [&"tru_chain", &"tru_dose", &"tru_letters", &"tru_names", &"tru_voices"]:
		run.truths_found.append(id)
	for id: StringName in [&"tru_dose", &"tru_chain"]:
		run.truths_spoken.append(id)
		run.truth_elder[id] = &"npc_herbalist" if id == &"tru_dose" else &"npc_priest"
	for id: StringName in [&"npc_priest", &"npc_baker"]:
		Game.kill_npc(id, &"en_wolf_timber", 0)
	var npcs: Array[StringName] = []
	for person: JournalPerson in def.people:
		npcs.append(person.npc_id)
	var places: Array[JournalPlace] = def.places
	for day: int in range(days):
		run.day_notes.append(JournalRules.note(day, JournalRules.PLACE, places[day % places.size()].id))
		run.day_notes.append(JournalRules.note(day, JournalRules.MET, npcs[day % npcs.size()]))
		if day % 7 == 3:
			run.day_notes.append(JournalRules.note(day, JournalRules.SHADOW, &"3"))
		if day % 11 == 5:
			run.day_notes.append(JournalRules.note(day, JournalRules.DEATH, npcs[(day + 3) % npcs.size()]))
	for id: StringName in [&"poi_arrival", &"poi_inn", &"poi_square", &"poi_church", &"poi_gate", &"poi_smith", &"poi_baker", &"poi_herbalist",
			&"poi_plague_cave", &"stone_manarot", &"stone_schena_da_mul"]:
		run.places_seen[id] = 0
	run.flags[NamedStones.SEEN_FLAG] = 2
	Journal.sync()


## The map as it was looked at before: all of it drawn but what is named here.
func _inked_but(fresh: Array[StringName]) -> void:
	for id: StringName in Game.state.run.places_seen:
		if not fresh.has(id):
			Game.state.run.flags[StringName(JournalReader.INKED_FLAG % id)] = 1
	Game.state.run.flags[JournalReader.PONTIROL_INKED] = Game.state.run.flags.get(NamedStones.SEEN_FLAG, -1) + 1


## Everything counts as read, so that the pages show their common ink.
func _read_all() -> void:
	var sheet: JournalSheet = JournalSheet.lay_out(Journal.pages(), "Anno 1564")
	for page: JournalSheet.Page in sheet.pages:
		for sig: int in page.sigs:
			Game.state.run.flags[StringName(JournalReader.READ_FLAG % sig)] = 1


func _run_shots() -> void:
	if args.has("film"):
		await _film()
		return
	var wanted: PackedStringArray = arg("shots", "first,dark").split(",")
	if "first" in wanted:
		_first_day()
		_at(17.0, false)
		await _show(&"")
		await _grab("first_day")
		await _shut()
	if "dark" in wanted:
		_dark_run(60)
		_read_all()
		_at(10.0, false)
		await _show(&"")
		await _grab("first_dark")
		await _shut()
	for kind: StringName in [&"truths", &"stories", &"notes", &"people", &"days"] as Array[StringName]:
		if String(kind) in wanted:
			_dark_run(60)
			_read_all()
			_at(10.0, false)
			Game.state.run.flags.erase(JournalReader.SPREAD_FLAG)
			await _show(kind)
			await _grab(String(kind))
			if kind == Journal.PEOPLE or kind == Journal.TRUTHS:
				await _spread_to(_reader.spread + 1)
				if _reader.sheet.pages[_reader.spread * 2].kind == kind:
					await _grab(String(kind) + "_2")
			await _shut()
	if "map" in wanted:
		_dark_run(20)
		_inked_but([] as Array[StringName])
		_at(10.0, false)
		await _show(&"", InputActions.MAP)
		await _grab("map_half")
		await _shut()
	if "night" in wanted:
		_first_day()
		_at(23.0, true)
		await _show(&"")
		await _grab("night_lantern")
		await _shut()


# --- the film ---------------------------------------------------------------------------------------------------------------

func _roll(seconds: float) -> void:
	for i: int in range(roundi(seconds * FPS)):
		await RenderingServer.frame_post_draw
		var image: Image = viewport.get_texture().get_image()
		image.save_jpg(out_dir.path_join("frame_%04d.jpg" % _film_frame), 0.93)
		_film_frame += 1


func _film() -> void:
	_dark_run(20)
	Game.state.run.shadow_points = 0                  # a film to see the book by: plain light, no storm of that day
	Game.state.time.weather = Enums.Weather.CLEAR
	light.force_state(Enums.Weather.CLEAR, 0)
	_inked_but([&"poi_plague_cave", &"poi_herbalist"] as Array[StringName])
	_read_all()
	_at(22.0, true)                                   # night by the lantern: the one hour a software renderer can film
	light.follow_clock = false                        # the light stays there, whatever the clock does in a slow render
	await _frames(10)
	await _roll(0.4)
	_player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.JOURNAL] as Array[StringName]))
	await _roll(0.1)
	_player.feed(PlayerCommand.new())
	await _roll(2.6)
	_reader.turn(1)
	await _roll(1.6)
	_reader.turn(1)
	await _roll(1.4)
	_reader.map_key()
	await _roll(3.4)
	_player.feed(PlayerCommand.make(Vector2.ZERO, [] as Array[StringName], [InputActions.JOURNAL] as Array[StringName]))
	await _roll(0.1)
	_player.feed(PlayerCommand.new())
	await _roll(0.9)
	print("[CAPTURE] film frames=%d" % _film_frame)
