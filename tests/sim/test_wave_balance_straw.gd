extends WaveBalanceBase
## P3-F, P3-Q: the bot clears the wave of the straw with the arming sword and no lantern: no wave times out, it lasts 30 to 80 s and costs a medium player (the sword bot reads every windup and takes about 0 to 1, the club and the knife bots take 1 to 6)
## wounds (game-design.md 8.8: 3 to 5 points for a medium player, "2 to 4" for the bot, which blocks and sidesteps for free): the mean of the
## wounds over the seeds is at most 4.5 (no lower bound: the sword bot reads every windup; it was 0 to 1 in 10 to 17 s when the straw men were a walkover). The bot plays the tell short;
## it goes for the controller's preferred target, which is what a player who knows the rules does. The club and the knife: *_light.


func test_the_bot_clears_the_straw_wave_with_the_sword_at_a_cost() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"straw", false, 30.0, 80.0, 5, 5, 0.0, 4.5)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] straw sword %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
