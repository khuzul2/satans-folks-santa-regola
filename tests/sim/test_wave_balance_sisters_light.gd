extends WaveBalanceBase
## P3-F: the wave of the sisters is also winnable with the club and with the knife, in 5 to 90 s (knife up to 110 s).

const CLUB_SEEDS: int = 12
const CLUB_LIMIT_S: float = 300.0


## The club wave is chaotic: the thrall's cord mesh (VIS-20), which moves no bone and no hit box, once took one run from 55 s to 108 s. So the 90 s is
## held by the mean of the runs, not by each. P3-112: over 384 rounds of six versions of the fight none was lost, the means lay between 71 and 77 s and
## the longest took 202 s; a round over 150 s is a cornered bot that fights its way out, about one in a hundred. So all twelve must be won, and one that is
## not decided in 300 s is a stall. With twelve rounds chance alone takes the mean over 90 s in about one change of the fight in a hundred (five with six rounds).
func test_the_bot_clears_the_sisters_wave_with_the_club() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"sisters", false, 5.0, CLUB_LIMIT_S, 3, CLUB_SEEDS, -1.0, -1.0, CLUB_LIMIT_S)
	var sum: float = 0.0
	var wins: int = 0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] sisters club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		if r.outcome == &"win":
			sum += r.time_s
			wins += 1
	assert_true(wins == CLUB_SEEDS, "sisters club: %d wins of %d" % [wins, results.size()])
	var mean: float = sum / float(maxi(wins, 1))
	print("[WAVE] sisters club mean %.1f s over %d wins of %d" % [mean, wins, results.size()])
	assert_true(mean >= 5.0 and mean <= 90.0, "sisters club: the mean time to clear is %.1f s (5 to 90)" % mean)


func test_the_bot_clears_the_sisters_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"sisters", false, 5.0, 110.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] sisters knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
