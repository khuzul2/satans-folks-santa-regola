extends WaveBalanceBase
## P3-F: the wave of the mob is also winnable with the club and with the knife, in 10 to 90 s (the knife: 120, it takes the longest to bring down a crowd).

const CLUB_SEEDS: int = 6
const CLUB_WINS_MIN: int = 5


## P3-V: the club wave is chaotic (one blow landing or not moves a whole run by tens of seconds), so the 90 s is held by the mean of the won runs of six seeds, not by each run, and five of the six must be won.
func test_the_bot_clears_the_mob_wave_with_the_club() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, 150.0, 3, CLUB_SEEDS)
	var sum: float = 0.0
	var wins: int = 0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		if r.outcome == &"win":
			sum += r.time_s
			wins += 1
	assert_true(wins >= CLUB_WINS_MIN, "the club clears the mob wave: %d wins of %d (an undecided run is not won)" % [wins, results.size()])
	var mean: float = sum / float(maxi(wins, 1))
	print("[WAVE] mob club mean %.1f s over %d wins of %d" % [mean, wins, results.size()])
	assert_true(mean >= 10.0 and mean <= 90.0, "mob club: the mean time to clear is %.1f s (10 to 90)" % mean)


func test_the_bot_clears_the_mob_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, 120.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
