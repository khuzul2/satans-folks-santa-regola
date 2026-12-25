extends WaveBalanceBase
## MEASURING, not for main: many Sisters rounds with the club, 300 s allowed.


func test_measure_club_rounds() -> void:
	var bot: DuelBot = make_bot()
	bot.wave_type = &"sisters"
	bot.torch = false
	bot.wave_timeout_s = 300.0
	await bot.setup(_root)
	var machine: int = OS.get_environment("MACHINE").to_int()
	for i: int in range(16):
		var seed_value: int = BASE_SEED + 7 + (machine - 1) * 16 + i
		var r: DuelBot.WaveResult = await bot.run_wave(3, seed_value)
		print("[WAVE] measured %d %s t=%.1f wounds=%d peak=%d" % [seed_value, r.outcome, r.time_s, r.wounds_end, r.wounds_peak])
	bot.teardown()
	assert_true(true)
