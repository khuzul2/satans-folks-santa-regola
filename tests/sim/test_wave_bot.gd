extends DuelTestBase
## M2-18 done-when, in small: the bot fights seeded night-ambush waves in the yard without errors, never more than 4 fodder and
## 2 elite melee attackers at once, never more than 16 wave actors alive, and every wave is decided (the 50-wave run is
## `duel_bot.tscn -- --wave`, see tools/playtest/README.md).

const SEEDS: int = 2
const SLOTS: Array[int] = [5, 1]            # arming sword, knife


func test_waves_are_fought_without_errors() -> void:
	var bot: DuelBot = make_bot()
	bot.wave_timeout_s = 120.0
	await bot.setup(_root)
	var results: Array[DuelBot.WaveResult] = await bot.run_waves(SLOTS, SEEDS, BASE_SEED)
	var s: Dictionary = DuelBot.summarize_waves(results)
	var fodder_peak: int = s["peak_fodder_attackers"]
	var elite_peak: int = s["peak_elite_attackers"]
	var error_count: int = s["errors"]
	var timeout_count: int = s["timeouts"]
	print("[WAVE] sim summary %s" % JSON.stringify(s))
	assert_eq(results.size(), SLOTS.size() * SEEDS)
	assert_eq(error_count, 0, "no errors")
	assert_eq(timeout_count, 0, "every wave is decided")
	assert_true(fodder_peak <= 4, "fodder attackers %d" % fodder_peak)
	assert_true(elite_peak <= 2, "elite attackers %d" % elite_peak)
	for r: DuelBot.WaveResult in results:
		assert_true(r.peak_alive <= 16, "alive %d" % r.peak_alive)
		assert_true(r.fodder >= 14 and r.fodder <= 24 and r.elites >= 1 and r.elites <= 2 or r.outcome == &"loss", "the planned wave came (%d, %d)" % [r.fodder, r.elites])
	bot.teardown()
