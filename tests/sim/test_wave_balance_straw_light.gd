extends WaveBalanceBase
## P3-F: the wave of the straw is also winnable with the club and with the knife, in 10 to 90 s (P3-Q: and the lantern is an answer, not a win button).


func test_the_bot_clears_the_straw_wave_with_the_club() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"straw", false, 10.0, 90.0, 3)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] straw club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])


func test_the_bot_clears_the_straw_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"straw", false, 10.0, 90.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] straw knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])


## P3-Q: fire is a strong answer (it burns four or five straw men a wave), not a win button: with a lit lantern the bot still takes wounds (0.4 to 3.0 on
## average) and the wave still lasts.
func test_the_lantern_burns_straw_men_but_is_not_a_win_button() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"straw", true, 25.0, 90.0, 5, 4, 0.4, 3.0)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] straw sword+lantern %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
