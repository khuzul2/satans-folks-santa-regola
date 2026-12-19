extends DuelTestBase
## M2-07 done-when: the duel bot fights 20 seeded duels per archetype without script errors (dummy here; the others in
## test_duel_bot_villager / _watchman / _wolf). One seed gives one duel.


func test_dummy() -> void:
	var s: DuelBot.Summary = await fight(&"dummy")
	assert_eq(s.wins, COUNT, "the hits on a dummy always happen")


func test_a_seed_repeats() -> void:
	var bot: DuelBot = make_bot()
	await bot.setup(_root)
	var a: DuelBot.Result = await bot.run_duel(&"watchman", 4242)
	var b: DuelBot.Result = await bot.run_duel(&"watchman", 4242)
	print("[DUEL] repeat: %s %.2f s / %s %.2f s" % [a.outcome, a.time_s, b.outcome, b.time_s])
	assert_eq(a.outcome, b.outcome, "the same seed gives the same outcome")
	assert_almost(a.time_s, b.time_s, 1.0, "and nearly the same time")
	bot.teardown()
