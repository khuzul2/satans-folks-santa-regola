class_name WaveBalanceBase
extends DuelTestBase
## P2-G: each kind of night ambush can be cleared by the bot with the arming sword: no wave times out, the time to clear is a fight
## and not a walkover or a siege. One file per kind so each runs in its own worker.

const SEEDS: int = 2
const SWORD: int = 5

var charge_ticks: int = 0      # > 0: the bot holds each blow this long


## `mean_wounds_min`/`max` (P3-Q, game-design.md 8.8: a medium player ends a wave with 3 to 5 wound points): bounds on the mean of the wounds at the end
## over `seeds` waves; -1 = not checked.
func balance(type_id: StringName, lantern: bool, min_s: float, max_s: float, slot: int = SWORD, seeds: int = SEEDS,
		mean_wounds_min: float = -1.0, mean_wounds_max: float = -1.0, limit_s: float = 150.0) -> Array[DuelBot.WaveResult]:
	var bot: DuelBot = make_bot()
	bot.wave_type = type_id
	bot.torch = lantern
	bot.charge_ticks = charge_ticks
	bot.wave_timeout_s = limit_s          # a wave not decided by then is a stall
	bot.trace_s = OS.get_environment("WAVE_TRACE").to_float()      # seconds between two lines about the crowd; unset = none
	await bot.setup(_root)
	var results: Array[DuelBot.WaveResult] = []
	for i: int in range(seeds):
		results.append(await bot.run_wave(slot, BASE_SEED + 7 + i))
	var s: Dictionary = DuelBot.summarize_waves(results)
	print("[WAVE] balance %s slot %d %s" % [type_id, slot, JSON.stringify(s)])
	var errors: int = s["errors"]
	var timeouts: int = s["timeouts"]
	assert_eq(errors, 0, "%s: no errors" % type_id)
	assert_eq(timeouts, 0, "%s: every wave is decided" % type_id)
	for r: DuelBot.WaveResult in results:
		if r.outcome == &"win":
			assert_true(r.time_s >= min_s and r.time_s <= max_s, "%s: cleared in %.0f s (%.0f to %.0f)" % [type_id, r.time_s, min_s, max_s])
	if mean_wounds_min >= 0.0 or mean_wounds_max >= 0.0:
		var sum: float = 0.0
		for r: DuelBot.WaveResult in results:
			sum += float(r.wounds_end)
		var mean: float = sum / float(maxi(results.size(), 1))
		if mean_wounds_min >= 0.0:
			assert_true(mean >= mean_wounds_min, "%s: mean wounds %.2f is under %.2f (a walkover)" % [type_id, mean, mean_wounds_min])
		if mean_wounds_max >= 0.0:
			assert_true(mean <= mean_wounds_max, "%s: mean wounds %.2f is over %.2f (too hard for a medium player)" % [type_id, mean, mean_wounds_max])
	bot.teardown()
	return results
