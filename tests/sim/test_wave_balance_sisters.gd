extends WaveBalanceBase
## P3-F: the bot clears the wave of the sisters with the arming sword: no wave times out and it is over in 12 to 90 s (the bot plays the tell short;
## it goes for the controller's preferred target, which is what a player who knows the rules does). The club and the knife: *_light.


func test_the_bot_clears_the_sisters_wave_with_the_sword() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"sisters", false, 8.0, 90.0, 5)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] sisters sword %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
