extends WaveBalanceBase
## P2-G: the Brigands are a fight (more of them fall than run) and the wave is over in under a minute and a half.


func test_the_bot_clears_the_brigands_and_more_fall_than_run() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"brigands", false, 8.0, 90.0)
	var killed: int = 0
	var fled: int = 0
	for r: DuelBot.WaveResult in results:
		killed += r.kills
		fled += r.escaped
	print("[WAVE] brigands killed=%d fled=%d" % [killed, fled])
	assert_true(killed > fled, "more fall than flee (%d against %d)" % [killed, fled])
