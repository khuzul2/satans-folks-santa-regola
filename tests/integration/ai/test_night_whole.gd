extends "res://tests/integration/ai/helpers/night_bench.gd"
## M3-27: whole seeded nights through the clock at eight times its speed, with a killer that fells whatever comes.

const SPEED: float = 8.0
const KILL_EVERY: int = 30


## The night from 18:00 to 05:00 at Shadow `shadow`; returns the types that came.
func _night(seed_value: int, shadow: int) -> Array[StringName]:
	await _world(seed_value, SOUTH, shadow)
	Clock.set_hour(18.0)
	var came: Array[StringName] = []
	night.wave_started.connect(func(w: WaveDirector) -> void: came.append(w.type_id))
	var most: int = 0
	var frames: int = 0
	var window: Vector2 = AmbushRules.window_s(Clock.tuning, night.tuning)
	while (night.now_s() >= window.x or night.wave != null) and frames < 60 * 150:
		Clock.advance((SPEED - 1.0) / 60.0)
		await _frames(1)
		frames += 1
		most = maxi(most, tree.get_nodes_in_group(WaveDirector.GROUP).size())
		if night.wave != null and frames % KILL_EVERY == 0:
			_kill_all()
	var state: NightState = Game.state.night
	print("[NIGHT] shadow=%d count=%d spent=%d came=%s ended=%s frames=%d" % [shadow, state.count, state.next, came, endings, frames])
	assert_true(most <= 1, "never two at once: %d" % most)
	assert_eq(came.size(), state.count, "as many as were rolled")
	assert_eq(state.next, state.count)
	assert_null(night.wave)
	for i: int in range(1, came.size()):
		assert_ne(came[i], came[i - 1], "never the same twice in a row")
	return came


func test_a_night_at_shadow_1() -> void:
	assert_true((await _night(13, 1)).size() >= 1, "a night with a wave")


func test_a_night_at_shadow_3() -> void:
	await _night(12, 3)


func test_a_night_at_shadow_5() -> void:
	await _night(14, 5)
