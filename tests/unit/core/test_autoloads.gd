extends TestCase
## M0-05: every method of architecture.md 5.2 is callable; Game, Rng, Content, Log semantics.

const FIX_OK: String = "res://tests/fixtures/content/ok"
const FIX_DUP: String = "res://tests/fixtures/content/dup"

var _seen: Array[String] = []


func before_each() -> void:
	Game.new_game(1234)
	Clock.hold(&"test", false)
	Clock.set_dialogue(false)
	_seen.clear()


func _note(tag: String) -> void:
	_seen.append(tag)


# --- Log ---

func test_log_line_format() -> void:
	Log.info(&"unit", &"hello", {"a": 1, "b": "two words", "c": 0.5})
	assert_eq(Log.last_line, "[UNIT] hello a=1 b=\"two words\" c=0.500")
	Log.warn(&"unit", &"careful")
	assert_eq(Log.last_line, "[UNIT] careful level=warn")


# --- Game ---

func test_items() -> void:
	var counts: Array[int] = []
	var cb: Callable = func(id: StringName, n: int) -> void:
		counts.append(n)
		assert_eq(id, &"itm_x")
	Bus.item_changed.connect(cb)
	assert_false(Game.has_item(&"itm_x"))
	Game.add_item(&"itm_x", 3)
	assert_true(Game.has_item(&"itm_x", 3))
	assert_false(Game.has_item(&"itm_x", 4))
	assert_false(Game.take_item(&"itm_x", 4), "cannot take more than held")
	assert_eq(Game.state.player.items[&"itm_x"], 3, "failed take changes nothing")
	assert_true(Game.take_item(&"itm_x", 3))
	assert_false(Game.has_item(&"itm_x"))
	assert_false(Game.state.player.items.has(&"itm_x"), "zero count is erased")
	Bus.item_changed.disconnect(cb)
	assert_eq(counts, [3, 0] as Array[int])


func test_pennies() -> void:
	var start: int = Game.state.player.pennies
	assert_true(Game.change_pennies(5))
	assert_eq(Game.state.player.pennies, start + 5)
	assert_false(Game.change_pennies(-(start + 6)), "too poor")
	assert_eq(Game.state.player.pennies, start + 5, "nothing changed")
	assert_true(Game.change_pennies(-(start + 5)), "exactly zero is allowed")
	assert_eq(Game.state.player.pennies, 0)


func test_flags() -> void:
	assert_false(Game.flag(&"f"))
	Game.set_flag(&"f")
	assert_true(Game.flag(&"f"))
	Game.set_flag(&"f", false)
	assert_false(Game.flag(&"f"))


func test_wounds_and_blood() -> void:
	var got: Array[int] = []
	var cb: Callable = func(points: int, tier: Enums.WoundTier) -> void:
		got.append(points)
		got.append(int(tier))
	Bus.player_wounded.connect(cb)
	Game.set_wounds(7, 45.0)
	Bus.player_wounded.disconnect(cb)
	assert_eq(got, [7, int(Enums.WoundTier.GRIEVOUS)] as Array[int])
	assert_almost(Game.state.player.bleed_out_left_s, 45.0)
	Game.set_blood(12.5)
	assert_almost(Game.state.player.blood, 12.5)


func test_evidence() -> void:
	var e1: Evidence = Evidence.new()
	var e2: Evidence = Evidence.new()
	Game.add_evidence(e1)
	Game.add_evidence(e2)
	assert_eq(Game.state.world.evidence.size(), 2)
	assert_ne(e1.id, e2.id, "ids are assigned")


func test_kill_npc() -> void:
	var events: Array[String] = []
	var cb: Callable = func(actor: StringName, killer: StringName, witnesses: int) -> void:
		events.append("%s|%s|%d" % [actor, killer, witnesses])
	Bus.actor_died.connect(cb)
	assert_true(Game.npc(&"npc_baker").alive)
	Game.kill_npc(&"npc_baker", &"player", 2)
	Game.kill_npc(&"npc_baker", &"player", 2)   # already dead: no second signal
	Bus.actor_died.disconnect(cb)
	assert_eq(events, ["npc_baker|player|2"] as Array[String])
	assert_false(Game.npc(&"npc_baker").alive)
	assert_true(Game.state.valley.dead_npcs.has(&"npc_baker"))


func test_end_run() -> void:
	var causes: Array[int] = []
	var cb: Callable = func(cause: Enums.RunEnd) -> void:
		causes.append(int(cause))
	Bus.run_ended.connect(cb)
	Game.end_run(Enums.RunEnd.DEATH)
	Bus.run_ended.disconnect(cb)
	assert_eq(causes, [int(Enums.RunEnd.DEATH)] as Array[int])
	assert_eq(Game.state.valley.deaths, 1)
	assert_eq(Game.state.valley.ended_by, int(Enums.RunEnd.DEATH))


func test_new_game_resets() -> void:
	Game.add_item(&"itm_x", 1)
	Game.new_game(99)
	assert_false(Game.has_item(&"itm_x"))
	assert_eq(Game.state.valley.world_seed, 99)


# --- Rng ---

func test_rng_deterministic_per_seed_and_name() -> void:
	Rng.configure(42, 1)
	var a: Array[int] = [Rng.stream(&"loot").randi(), Rng.stream(&"loot").randi()]
	Rng.configure(42, 1)
	var b: Array[int] = [Rng.stream(&"loot").randi(), Rng.stream(&"loot").randi()]
	assert_eq(a, b)
	Rng.configure(42, 1)
	var other: int = Rng.stream(&"weather").randi()
	assert_ne(other, a[0], "streams of different names differ")
	Rng.configure(43, 1)
	assert_ne(Rng.stream(&"loot").randi(), a[0], "different seed differs")
	Rng.configure(42, 2)
	assert_ne(Rng.stream(&"loot").randi(), a[0], "different run differs")


func test_rng_save_restore() -> void:
	Rng.configure(7, 1)
	Rng.stream(&"loot").randi()
	Rng.stream(&"weather").randi()
	Rng.save_states()
	assert_eq(Game.state.rng.size(), 2)
	var expect: Array[int] = [Rng.stream(&"loot").randi(), Rng.stream(&"weather").randi()]
	# round trip through JSON-safe dict, as a real save would
	var d: Dictionary = Game.state.to_dict()
	Game.state = GameState.from_dict(d)
	Rng.restore_states()
	var got: Array[int] = [Rng.stream(&"loot").randi(), Rng.stream(&"weather").randi()]
	assert_eq(got, expect)


# --- Content ---

func test_content_indexes_fixtures() -> void:
	var n: int = Content.load_dir(FIX_OK)
	assert_eq(n, 3)
	assert_true(Content.has_def(&"itm_fx_a"))
	var item: ItemDef = Content.item(&"itm_fx_b")
	assert_not_null(item)
	assert_eq(item.id, &"itm_fx_b")
	assert_eq(Content.deed(&"deed_fx_c").id, &"deed_fx_c")
	assert_eq(Content.all_of(ItemDef).size(), 2)
	assert_eq(Content.all_of(DeedDef).size(), 1)
	assert_eq(Content.errors.size(), 0)
	Content.load_dir(Content.ROOT)


func test_content_fails_loudly() -> void:
	Content.load_dir(FIX_DUP)
	assert_eq(Content.errors.size(), 1, "one duplicate id")
	assert_true(Content.errors[0].contains("duplicate_id"))
	assert_eq(Content.count(), 1)
	Content.load_dir(FIX_OK)
	assert_null(Content.get_def(&"itm_nope"))
	assert_eq(Content.errors.size(), 1)
	assert_true(Content.errors[0].contains("missing_id"))
	Content.load_dir(Content.ROOT)


func test_content_empty_dir() -> void:
	assert_eq(Content.load_dir("res://tests/fixtures/content/does_not_exist"), 0)
	assert_eq(Content.all_of(ItemDef).size(), 0)
	Content.load_dir(Content.ROOT)


# --- Clock ---

func test_clock_api() -> void:
	var phases: Array[int] = []
	var days: Array[int] = []
	var pcb: Callable = func(p: Enums.Phase) -> void:
		phases.append(int(p))
	var dcb: Callable = func(d: int) -> void:
		days.append(d)
	Bus.phase_changed.connect(pcb)
	Bus.day_started.connect(dcb)
	Clock.set_hour(12.0)
	assert_almost(Clock.now_hours(), 12.0)
	assert_eq(Clock.phase(), Enums.Phase.DAY)
	assert_almost(Clock.absolute_hours(), 7.0)
	Clock.set_hour(23.5)
	assert_eq(Clock.phase(), Enums.Phase.NIGHT)
	Clock.set_hour(4.9)
	Clock.advance(10.0)   # 10 s * 0.02 h/s = 0.2 h: crosses 05:00
	assert_eq(Clock.day(), 1)
	assert_true(days.has(1))
	assert_true(phases.has(int(Enums.Phase.DAY)) and phases.has(int(Enums.Phase.NIGHT)))
	Bus.phase_changed.disconnect(pcb)
	Bus.day_started.disconnect(dcb)


func test_clock_hold_and_dialogue() -> void:
	Clock.set_hour(10.0)
	Clock.hold(&"dream", true)
	Clock.advance(100.0)
	assert_almost(Clock.now_hours(), 10.0, 0.0001, "held clock does not move")
	Clock.hold(&"dream", false)
	Clock.advance(50.0)
	var normal: float = Clock.now_hours() - 10.0
	Clock.set_hour(10.0)
	Clock.set_dialogue(true)
	Clock.advance(50.0)
	assert_almost(Clock.now_hours() - 10.0, normal * 0.25, 0.0001)


# --- Soul ---

func test_soul_every_method_callable() -> void:
	var ctx: CedeContext = CedeContext.new()
	Soul.commit_deed(&"deed_x", Vector3.ZERO, 0, &"")
	assert_ne(Soul.can_cede(Enums.Sin.IRE, ctx), Enums.CedeRefusal.NONE)
	assert_false(Soul.cede(Enums.Sin.IRE, ctx, false).ok)
	assert_eq(Soul.sin_value(Enums.Sin.LUST), 0)
	assert_eq(Soul.total_sin(), 0)
	assert_true(Soul.shadow() >= 0)
	assert_eq(Soul.status(), 0)
	assert_eq(Soul.marks().size(), 0)
	Soul.grant_mark(&"mrk_x")
	assert_true(Soul.marks().has(&"mrk_x"))
	Soul.grant_random_mark()
	assert_false(Soul.begin_temptation(Enums.Sin.PRIDE, ctx))
	Soul.resolve_temptation(true)
	Soul.find_truth(&"tru_x")
	Soul.speak_truth(&"tru_x", &"npc_elder")
	assert_true(Game.state.run.truths_found.has(&"tru_x"))
	assert_false(Soul.begin_ending(Enums.Ending.PRINCE))


func test_soul_modifier_known_and_unknown() -> void:
	assert_eq(Soul.STATS.size(), 10)
	for stat: StringName in Soul.STATS:
		assert_almost(Soul.modifier(stat), 1.0)
	var errs: int = Log.error_count
	Soul.modifier(&"not_a_stat")
	assert_eq(Log.error_count, errs + 1, "unknown stat is an error")


# --- Audio, Saves, Settings ---

func test_audio_saves_settings() -> void:
	Audio.play_at(&"cue_x", Vector3(1, 2, 3))
	Audio.bark(&"npc_baker", &"brk_hello")
	assert_eq(Audio.last_cue, &"cue_x")
	assert_eq(Audio.last_bark, &"brk_hello")
	assert_false(Saves.save_now())
	assert_false(Saves.load_slot(&"slot0"))
	var path: String = "user://test_settings.cfg"
	var old: float = Settings.fov
	Settings.fov = 88.0
	assert_true(Settings.save_settings(path))
	Settings.fov = old
	assert_true(Settings.load_settings(path))
	assert_almost(Settings.fov, 88.0)
	Settings.fov = old
	DirAccess.remove_absolute(path)


## In a game with a picture the lines are printed by a worker: none is lost, and none is printed in the tick that wrote it.
func test_log_lines_wait_for_the_worker() -> void:
	var was: bool = Log.aside
	Log.flush()
	Log.aside = true
	Log.info(&"test", &"aside_one")
	Log.info(&"test", &"aside_two", {"n": 2})
	assert_eq(Log.last_line, "[TEST] aside_two n=2")
	assert_eq(Log._waiting.size(), 2, "both wait")
	assert_eq(Log._waiting[0], "[TEST] aside_one", "in their order")
	Log._process(0.0)
	assert_true(Log._task >= 0, "a worker has them")
	Log.flush()
	assert_eq(Log._waiting.size(), 0, "printed")
	assert_eq(Log._task, -1)
	Log.aside = was
