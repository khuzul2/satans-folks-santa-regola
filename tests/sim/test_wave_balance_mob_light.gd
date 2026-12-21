extends WaveBalanceBase
## P3-F: the wave of the mob is also winnable with the club and with the knife, in 10 to 90 s (the knife: 120, it takes the longest to bring down a crowd).


func test_the_bot_clears_the_mob_wave_with_the_club() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, 90.0, 3)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])


func test_the_bot_clears_the_mob_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, 120.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
