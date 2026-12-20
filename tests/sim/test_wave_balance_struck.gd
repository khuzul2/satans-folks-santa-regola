extends WaveBalanceBase
## P2-G: the bot clears the struck ambush with the arming sword.


func test_the_bot_clears_the_struck_wave() -> void:
	await balance(&"struck", false, 15.0, 100.0)
