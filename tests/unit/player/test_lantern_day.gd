extends TestCase
## P3-60: the held lantern gives less light by day, all of it in the night and indoors.


func test_day_factor_follows_the_clock_and_the_roof() -> void:
	var mood: MoodTuning = load(MoodTuning.PATH) as MoodTuning
	assert_almost(PlayerLantern.day_factor(12.0, 0.0, 0.4, mood), 0.4, 0.0001, "noon")
	assert_almost(PlayerLantern.day_factor(23.0, 0.0, 0.4, mood), 1.0, 0.0001, "night")
	assert_almost(PlayerLantern.day_factor(2.0, 0.0, 0.4, mood), 1.0, 0.0001, "after midnight")
	var dusk: float = PlayerLantern.day_factor((mood.night_in_hour + mood.night_full_hour) * 0.5, 0.0, 0.4, mood)
	assert_almost(dusk, 0.7, 0.0001, "half way through dusk")
	var dawn: float = PlayerLantern.day_factor((mood.day_in_hour + mood.day_full_hour) * 0.5, 0.0, 0.4, mood)
	assert_almost(dawn, 0.7, 0.0001, "half way through dawn")
	assert_almost(PlayerLantern.day_factor(12.0, 1.0, 0.4, mood), 1.0, 0.0001, "indoors at noon")
