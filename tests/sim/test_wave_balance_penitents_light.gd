extends WaveBalanceBase
## P3-F: the wave of the penitents is also winnable with the club and with the knife, in 10 to 90 s.

const CHAOS_SEEDS: int = 6
const CHAOS_WINS_MIN: int = 5


## A light weapon's wave is chaotic (see test_wave_balance_mob_light.gd): the same seed took 72 s in a fresh process and 105 s after other
## tests, and a change that only moves how corpses fall shifts single seeds by tens of seconds. So the 90 s is held by the mean of the won
## runs of six seeds, not by each run, and five of the six must be won (an undecided run is not won).
func _clears(slot: int, weapon: String) -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"penitents", false, 10.0, 150.0, slot, CHAOS_SEEDS)
	var sum: float = 0.0
	var wins: int = 0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] penitents %s %s t=%.0f wounds=%d perk=%s" % [weapon, r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		if r.outcome == &"win":
			sum += r.time_s
			wins += 1
	assert_true(wins >= CHAOS_WINS_MIN, "the %s clears the penitents wave: %d wins of %d (an undecided run is not won)" % [weapon, wins, results.size()])
	var mean: float = sum / float(maxi(wins, 1))
	print("[WAVE] penitents %s mean %.1f s over %d wins of %d" % [weapon, mean, wins, results.size()])
	assert_true(mean >= 10.0 and mean <= 90.0, "penitents %s: the mean time to clear is %.1f s (10 to 90)" % [weapon, mean])


func test_the_bot_clears_the_penitents_wave_with_the_club() -> void:
	await _clears(3, "club")


func test_the_bot_clears_the_penitents_wave_with_the_knife() -> void:
	await _clears(1, "knife")
