extends WaveBalanceBase
## P2-G: the bot clears the revived ambush with the arming sword.


func test_the_bot_clears_the_revived_wave() -> void:
	await balance(&"revived", false, 15.0, 100.0)
