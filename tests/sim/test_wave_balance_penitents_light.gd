extends WaveBalanceBase
## P3-F: the wave of the penitents is also winnable with the club and with the knife, in 10 to 90 s.

const CLUB_SEEDS: int = 6
const CLUB_WINS_MIN: int = 5


## The club wave is chaotic (see test_wave_balance_mob_light.gd): the same seed took 72 s in a fresh process and 105 s after other tests. So the
## 90 s is held by the mean of the won runs of six seeds, not by each run, and five of the six must be won (an undecided run is not won).
func test_the_bot_clears_the_penitents_wave_with_the_club() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"penitents", false, 10.0, 150.0, 3, CLUB_SEEDS)
	var sum: float = 0.0
	var wins: int = 0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] penitents club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		if r.outcome == &"win":
			sum += r.time_s
			wins += 1
	assert_true(wins >= CLUB_WINS_MIN, "the club clears the penitents wave: %d wins of %d (an undecided run is not won)" % [wins, results.size()])
	var mean: float = sum / float(maxi(wins, 1))
	print("[WAVE] penitents club mean %.1f s over %d wins of %d" % [mean, wins, results.size()])
	assert_true(mean >= 10.0 and mean <= 90.0, "penitents club: the mean time to clear is %.1f s (10 to 90)" % mean)


func test_the_bot_clears_the_penitents_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"penitents", false, 10.0, 90.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] penitents knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
