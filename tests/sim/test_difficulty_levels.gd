extends WaveBalanceBase
## game-design.md 8.9: the same waves on each difficulty, with the arming sword and each level's own numbers. Hard costs clearly more than
## Medium (wounds or losses), Medium no less than Easy, and Hard can still be won. The limits are wide; the numbers are printed.
##
## One wave costs about 2.5 points more on Hard than on Medium, give or take 2.6 (28 pairs with the same seeds, 2026-12-27), and any change
## to how brigands walk deals the fights anew. Six waves let a Hard no harder than Medium pass 1 time in 6 and failed today's 1 time in 20;
## sixteen make that 1 in 16 and 1 in 300.

const WAVES: int = 6
const WAVES_COMPARED: int = 16      # of Medium against Hard
const CLEARLY: float = 1.0          # wound points of mean; a lost wave weighs as much as LOSS_POINTS of them
const LOSS_POINTS: float = 3.0
const SLACK: float = 0.5            # Medium may come out this much under Easy by chance


class Row:
	var wins: int = 0
	var losses: int = 0
	var wounds: float = 0.0
	var cost: float = 0.0


func _run_level(type_id: StringName, level: int, waves: int = WAVES) -> Row:
	sim_level = level
	full_stamina_cost = false
	var bot: DuelBot = make_bot()
	bot.wave_type = type_id
	bot.wave_timeout_s = 150.0
	await bot.setup(_root)
	var row: Row = Row.new()
	var times: Array[float] = []
	for i: int in range(waves):
		var r: DuelBot.WaveResult = await bot.run_wave(SWORD, BASE_SEED + 7 + i)
		assert_eq(r.errors.size(), 0, "%s level %d seed %d: %s" % [type_id, level, i, str(r.errors)])
		row.wins += 1 if r.outcome == &"win" else 0
		row.losses += 1 if r.outcome == &"loss" else 0
		row.wounds += float(r.wounds_end) / waves
		times.append(snappedf(r.time_s, 1.0))
	row.cost = row.wounds + LOSS_POINTS * float(row.losses) / waves
	print("[LEVEL] %s %s wins=%d losses=%d undecided=%d wounds=%.2f cost=%.2f times=%s" % [type_id, Difficulty.def_of(level).id, row.wins,
			row.losses, waves - row.wins - row.losses, row.wounds, row.cost, str(times)])
	bot.teardown()
	_root.queue_free()
	_root = null
	return row


func test_hard_costs_more_than_medium_and_medium_not_less_than_easy() -> void:
	var easy: Row = await _run_level(&"brigands", Difficulty.Level.EASY)
	var medium: Row = await _run_level(&"brigands", Difficulty.Level.MEDIUM, WAVES_COMPARED)
	var hard: Row = await _run_level(&"brigands", Difficulty.Level.HARD, WAVES_COMPARED)
	assert_true(medium.cost >= easy.cost - SLACK, "medium %.2f against easy %.2f" % [medium.cost, easy.cost])
	assert_true(hard.cost >= medium.cost + CLEARLY, "hard %.2f against medium %.2f" % [hard.cost, medium.cost])
	assert_true(hard.wins >= 1, "one of them is still won on hard")


func test_the_mob_on_each_level_is_printed() -> void:
	for level: int in [Difficulty.Level.EASY, Difficulty.Level.MEDIUM, Difficulty.Level.HARD]:
		await _run_level(&"mob", level)
