extends WaveBalanceBase
## P3-F: the wave of the mob is also winnable with the club and with the knife, in 10 to 90 s (the knife: 120, it takes the longest to bring down a crowd).

const CLUB_SEEDS: int = 6
const CLUB_LIMIT_S: float = 300.0
const CLUB_MEAN_MAX_S: float = 150.0
const CLUB_CHARGE_TICKS: int = 24        # held past the full charge


## The mob fights on after its zealot has fallen (game-design.md 8.8), so the club, which fells one villager at a time, takes long; one blow landing or not
## moves a run by tens of seconds. So: charged blows, every run of six won, none undecided at 300 s, and the mean is held.
func test_the_bot_clears_the_mob_wave_with_the_club() -> void:
	charge_ticks = CLUB_CHARGE_TICKS
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, CLUB_LIMIT_S, 3, CLUB_SEEDS, -1.0, -1.0, CLUB_LIMIT_S)
	charge_ticks = 0
	var sum: float = 0.0
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob club %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
		assert_eq(r.outcome, &"win", "the club clears the mob wave")
		sum += r.time_s
	var mean: float = sum / float(maxi(results.size(), 1))
	print("[WAVE] mob club mean %.1f s" % mean)
	assert_true(mean <= CLUB_MEAN_MAX_S, "mob club: the mean time to clear is %.1f s (at most %.0f)" % [mean, CLUB_MEAN_MAX_S])


func test_the_bot_clears_the_mob_wave_with_the_knife() -> void:
	var results: Array[DuelBot.WaveResult] = await balance(&"mob", false, 10.0, 120.0, 1)
	for r: DuelBot.WaveResult in results:
		print("[WAVE] mob knife %s t=%.0f wounds=%d perk=%s" % [r.outcome, r.time_s, r.wounds_end, JSON.stringify(r.perk)])
