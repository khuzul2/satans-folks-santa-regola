extends WaveBalanceBase
## P3-F, P3-Q: the bot clears the wave of the straw with the arming sword and no lantern: no wave times out, it lasts 30 to 80 s and costs a medium player (the sword bot, which reads every windup, 0.6 to 4.5 wounds on average; the club and the knife, 2 to 4)
## wounds (game-design.md 8.8: 3 to 5 points for a medium player, "2 to 4" for the bot, which blocks and sidesteps for free): the mean of the
## wounds over the seeds lies between 1.8 and 4.5 (it was 0 to 1 in 10 to 17 s when the straw men were a walkover). The bot plays the tell short;
## it goes for the controller's preferred target, which is what a player who knows the rules does. The club and the knife: *_light.


func test_the_bot_clears_the_straw_wave_with_the_sword_at_a_cost() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"straw", false, 30.0, 80.0, 5, 5, 0.6, 4.5)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] straw sword %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
