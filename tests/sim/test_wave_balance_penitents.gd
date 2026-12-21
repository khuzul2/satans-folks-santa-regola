extends WaveBalanceBase
## P3-F: the bot clears the wave of the penitents with the arming sword: no wave times out and it is over in 7 to 90 s (P3: the sword is the strongest answer to fodder, a quick clear is fine) (the bot plays the tell short;
## it goes for the controller's preferred target, which is what a player who knows the rules does). The club and the knife: *_light.


func test_the_bot_clears_the_penitents_wave_with_the_sword() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"penitents", false, 7.0, 90.0, 5)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] penitents sword %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
