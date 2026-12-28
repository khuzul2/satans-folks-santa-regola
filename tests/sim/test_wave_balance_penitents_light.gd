extends WaveBalanceBase
## P3-F: the wave of the penitents is also winnable with the club and with the knife, in 10 to 90 s.

const CLUB_SEEDS: int = 12
const CLUB_LIMIT_S: float = 300.0
const KNIFE_SEEDS: int = 6
const KNIFE_LIMIT_S: float = 150.0
const LOSS_IN: int = 6                 # one run in so many may be lost


## A light weapon's wave is chaotic (see test_wave_balance_mob_light.gd): the same seed took 72 s in a fresh process and 105 s after other
## tests, and a change that only moves how corpses fall shifts single seeds by tens of seconds. So the 90 s is held by the mean of the
## won runs, not by each run, and one run in six may be lost. None may stay undecided (WaveBalanceBase.balance).
func _clears(slot: int, weapon: String, seeds: int, limit_s: float) -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"penitents", false, 10.0, limit_s, slot, seeds, -1.0, -1.0, limit_s)
	var sum: float = 0.0
	var wins: int = 0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] penitents %s %s t=%.0f wounds=%d perk=%s" % [weapon, r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		if r.outcome == &"win":
			sum += r.time_s
			wins += 1
	assert_true(seeds - wins <= floori(float(seeds) / LOSS_IN), "the %s clears the penitents wave: %d wins of %d (an undecided run is not won)" % [weapon, wins, results.size()])
	var mean: float = sum / float(maxi(wins, 1))
	print("[WAVE] penitents %s mean %.1f s over %d wins of %d" % [weapon, mean, wins, results.size()])
	assert_true(mean >= 10.0 and mean <= 90.0, "penitents %s: the mean time to clear is %.1f s (10 to 90)" % [weapon, mean])


## The club bot runs out of breath in a corner now and then and has to fight its way out (test_wave_balance_sisters_light.gd found about one
## round in a hundred over 150 s): so twelve rounds, and one that is not decided in 300 s is a stall.
func test_the_bot_clears_the_penitents_wave_with_the_club() -> void:
	await _clears(3, "club", CLUB_SEEDS, CLUB_LIMIT_S)


func test_the_bot_clears_the_penitents_wave_with_the_knife() -> void:
	await _clears(1, "knife", KNIFE_SEEDS, KNIFE_LIMIT_S)
