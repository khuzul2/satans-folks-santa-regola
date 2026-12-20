extends WaveBalanceBase
## P2-G: the bot clears the red_eyes ambush with the arming sword and a lantern in the off hand (the shades brave a held flame in the end).


func test_the_bot_clears_the_red_eyes_wave() -> void:
	await balance(&"red_eyes", true, 10.0, 100.0)
