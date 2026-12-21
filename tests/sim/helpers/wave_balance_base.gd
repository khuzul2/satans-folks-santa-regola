class_name WaveBalanceBase
extends DuelTestBase
## P2-G: each kind of night ambush can be cleared by the bot with the arming sword: no wave times out, the time to clear is a fight
## and not a walkover or a siege. One file per kind so each runs in its own worker.

const SEEDS: int = 2
const SWORD: int = 5


func balance(type_id: StringName, lantern: bool, min_s: float, max_s: float, slot: int = SWORD) -> Array[DuelBot.WaveResult]:
	var bot: DuelBot = make_bot()
	bot.wave_type = type_id
	bot.torch = lantern
	bot.wave_timeout_s = 150.0
	await bot.setup(_root)
	var results: Array[DuelBot.WaveResult] = []
	for i: int in range(SEEDS):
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
	bot.teardown()
	return results
