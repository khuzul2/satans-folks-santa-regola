extends TestCase
## game-design.md 8.9: the three levels, their numbers, where the choice is saved, and that a test or a capture never reads the player's own file.

const PATH: String = "user://test_difficulty.cfg"

var _was: int = 1


func before_each() -> void:
	_was = Settings.difficulty
	Difficulty.forced = null


func after_each() -> void:
	Settings.difficulty = _was
	Difficulty.forced = null
	if FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(PATH)


func test_medium_is_the_level_of_a_new_player_and_the_levels_differ_as_written() -> void:
	assert_eq(_was, Difficulty.Level.MEDIUM, "tests run on medium")
	var e: DifficultyDef = Difficulty.def_of(Difficulty.Level.EASY)
	var m: DifficultyDef = Difficulty.def_of(Difficulty.Level.MEDIUM)
	var h: DifficultyDef = Difficulty.def_of(Difficulty.Level.HARD)
	assert_eq([e.id, m.id, h.id], [&"easy", &"medium", &"hard"])
	assert_eq([e.stamina_cost_mult, m.stamina_cost_mult, h.stamina_cost_mult], [0.5, 1.0, 1.0])
	assert_eq([e.cooldown_mult, m.cooldown_mult, h.cooldown_mult], [1.0, 0.8, 0.7])
	assert_eq([e.windup_mult, m.windup_mult, h.windup_mult], [1.0, 1.0, 0.88])
	assert_eq([e.melee_tokens, m.melee_tokens, h.melee_tokens], [2, 2, 2])
	assert_eq([e.muster_at_once, m.muster_at_once, h.muster_at_once], [2, 3, 5], "the mustered watch (P3-140)")
	assert_eq([e.fodder_tokens, m.fodder_tokens, h.fodder_tokens], [4, 4, 6])
	assert_eq([e.ranged_tokens, m.ranged_tokens, h.ranged_tokens], [1, 1, 1])
	assert_eq([e.blow_gap_s, m.blow_gap_s, h.blow_gap_s], [0.45, 0.3, 0.12])
	assert_eq([e.block_mult, m.block_mult, h.block_mult], [1.0, 1.15, 1.4])
	assert_eq([e.combo_add, m.combo_add, h.combo_add], [0.0, 0.1, 0.3])
	assert_eq([e.health_mult, m.health_mult, h.health_mult], [1.0, 1.0, 1.2])
	assert_eq([e.severity_heavy_add, m.severity_heavy_add, h.severity_heavy_add], [0, 0, 1])
	assert_eq([e.pressure_window_mult, m.pressure_window_mult, h.pressure_window_mult], [1.0, 1.0, 0.6])
	assert_eq(h.wave_wound_cap, 8)
	assert_eq([e.manners_boldness, m.manners_boldness, h.manners_boldness], [0.35, 0.7, 1.0])


func test_a_change_of_the_setting_applies_at_once_to_a_coordinator() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	c.use_difficulty = true
	Settings.difficulty = Difficulty.Level.MEDIUM
	assert_eq([c.capacity(AttackCoordinator.Kind.MELEE), c.capacity(AttackCoordinator.Kind.FODDER), c.capacity(AttackCoordinator.Kind.RANGED)], [2, 4, 1])
	Settings.difficulty = Difficulty.Level.HARD
	assert_eq([c.capacity(AttackCoordinator.Kind.MELEE), c.capacity(AttackCoordinator.Kind.FODDER), c.capacity(AttackCoordinator.Kind.RANGED)], [2, 6, 1])
	c.free()


func test_a_heavy_enemy_blow_wounds_one_more_on_hard() -> void:
	var atk: AttackDef = AttackDef.new()
	atk.kind = Enums.MoveKind.HEAVY
	Settings.difficulty = Difficulty.Level.MEDIUM
	assert_eq(EnemyHit.build(&"x", Enums.Faction.VILLAGE, atk, null, 1).severity, 2)
	Settings.difficulty = Difficulty.Level.HARD
	assert_eq(EnemyHit.build(&"x", Enums.Faction.VILLAGE, atk, null, 1).severity, 3)
	assert_eq(EnemyHit.build(&"x", Enums.Faction.VILLAGE, atk, null, 2).severity, 3, "never over 3")


func test_saved_and_loaded_and_the_players_own_file_is_left_alone_by_tools() -> void:
	Settings.difficulty = Difficulty.Level.HARD
	assert_true(Settings.save_settings(PATH))
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PATH), OK)
	assert_eq(JsonUtil.to_int(cfg.get_value("gameplay", "difficulty", -1)), Difficulty.Level.HARD)
	Settings.difficulty = Difficulty.Level.EASY
	assert_true(Settings.load_settings(PATH))
	assert_eq(Settings.difficulty, Difficulty.Level.HARD)
	assert_true(Settings.tool_run)
	assert_false(Settings.takes_gore_from(Settings.PATH), "a test run does not read the player's difficulty (the same rule as the gore)")
	cfg.set_value("gameplay", "difficulty", 99)
	assert_eq(cfg.save(PATH), OK)
	assert_true(Settings.load_settings(PATH))
	assert_eq(Settings.difficulty, Difficulty.Level.HARD, "out of range is clamped")


func test_somebody_who_no_longer_wants_to_strike_leaves_the_queue_at_once() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	c.melee_max = 1
	var bodies: Array[RefCounted] = [RefCounted.new(), RefCounted.new(), RefCounted.new()]
	assert_true(c.request(bodies[0]))
	assert_false(c.request(bodies[1]), "the only slot is taken")
	c.release(bodies[0])
	assert_false(c.request(bodies[2]), "the one before it in the queue comes first")
	c.stop_waiting(bodies[1])
	assert_true(c.request(bodies[2]), "nobody waits any more")
	c.free()
