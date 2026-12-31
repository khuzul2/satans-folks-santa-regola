extends TestCase
## CR-3: the chant of the first rite as pure progress, what a rite refuses and when its hours are.

const DT: float = 0.05
const SEED: int = 4711

var _tuning: RiteTuning
var _events: Array[RiteRun.Event] = []


func before_each() -> void:
	Game.new_game(1)
	_tuning = Rites.tuning()
	_events.clear()


func after_each() -> void:
	Game.new_game(1)


func _run(single: bool = false) -> RiteRun:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = SEED
	return RiteRun.new(_tuning, Content.ritual(Rites.SMALL_HOURS).chant_s, rng, single)


## Sings until the outcome; cups every gust but the first `miss`. Seconds that passed.
func _sing(run: RiteRun, miss: int = 0) -> float:
	var t: float = 0.0
	var gusts: int = 0
	var cup: bool = false
	while run.outcome == RiteRun.Outcome.GOING and t < 120.0:
		var event: RiteRun.Event = run.tick(DT, true, cup, 0.0)
		t += DT
		cup = false
		if event != RiteRun.Event.NONE:
			_events.append(event)
		if event == RiteRun.Event.WIND:
			gusts += 1
			cup = gusts > miss
	return t


func test_a_clean_chant_is_done_after_its_time() -> void:
	var run: RiteRun = _run()
	var t: float = _sing(run)
	assert_eq(run.outcome, RiteRun.Outcome.DONE)
	assert_almost(t, 30.0, 0.2)
	assert_eq(_events.count(RiteRun.Event.WIND), 2)
	assert_eq(_events.count(RiteRun.Event.CUPPED), 2)
	assert_eq(_events.count(RiteRun.Event.BEHIND), 1)
	assert_eq(run.flame(), RiteRun.Flame.BLUE)


func test_the_same_seed_gives_the_same_moments() -> void:
	var a: RiteRun = _run()
	var b: RiteRun = _run()
	assert_eq(a.moments_s, b.moments_s)
	assert_eq(a.moments_wind, b.moments_wind)
	for i: int in range(a.moments_s.size()):
		var share: Vector2 = _tuning.moment_shares[i]
		assert_true(a.moments_s[i] >= 30.0 * share.x and a.moments_s[i] <= 30.0 * share.y, "moment %d" % i)


func test_one_gust_missed_gutters_the_flame_but_holds() -> void:
	var run: RiteRun = _run()
	_sing(run, 1)
	assert_eq(run.misses, 1)
	assert_eq(run.outcome, RiteRun.Outcome.DONE)


func test_two_gusts_missed_drown_it() -> void:
	var run: RiteRun = _run()
	_sing(run, 2)
	assert_eq(run.outcome, RiteRun.Outcome.BOTCH)
	assert_eq(run.cause, RiteRun.CAUSE_WIND)
	assert_eq(run.flame(), RiteRun.Flame.OUT)


func test_the_wind_waits_longer_for_a_single_press() -> void:
	var run: RiteRun = _run(true)
	while run.gust_left_s <= 0.0:
		run.tick(DT, true, false, 0.0)
	for i: int in range(44):                  # 2.2 s: late for the common window, in time for this one
		run.tick(DT, true, false, 0.0)
	assert_eq(run.tick(DT, true, true, 0.0), RiteRun.Event.CUPPED)
	assert_eq(run.misses, 0)


func test_turning_from_the_candle_breaks_the_circle() -> void:
	var run: RiteRun = _run()
	for i: int in range(18):                  # 0.9 s turned, then back: forgiven
		run.tick(DT, true, false, 90.0)
	assert_true(run.strength() < 0.6, "the flame shrinks")
	run.tick(DT, true, false, 70.0)
	assert_eq(run.outcome, RiteRun.Outcome.GOING)
	for i: int in range(22):
		run.tick(DT, true, false, -90.0)
	assert_eq(run.outcome, RiteRun.Outcome.BOTCH)
	assert_eq(run.cause, RiteRun.CAUSE_TURNED)


func test_letting_the_chant_fall_adds_up() -> void:
	var run: RiteRun = _run()
	while run.chanted_s < _tuning.chant_grace_s:
		run.tick(DT, true, false, 0.0)
	var sung: float = run.chanted_s
	for i: int in range(40):                  # 2 s of silence
		run.tick(DT, false, false, 0.0)
	assert_eq(run.outcome, RiteRun.Outcome.GOING)
	assert_almost(run.chanted_s, sung, 0.001)
	run.tick(DT, true, false, 0.0)
	for i: int in range(12):
		run.tick(DT, false, false, 0.0)
	assert_eq(run.outcome, RiteRun.Outcome.BOTCH)
	assert_eq(run.cause, RiteRun.CAUSE_LET_GO)


func test_the_first_seconds_are_forgiven() -> void:
	assert_eq(_tuning.chant_grace_s, 4.0)
	for sung_s: float in [0.0, 3.8]:
		var run: RiteRun = _run()
		while run.chanted_s < sung_s - 0.001:
			run.tick(DT, true, false, 0.0)
		run.tick(DT, false, false, 0.0)
		assert_eq(run.outcome, RiteRun.Outcome.STOPPED, "let go at %s" % sung_s)
		assert_eq(run.cause, &"")


func test_a_blow_spoils_it() -> void:
	var run: RiteRun = _run()
	run.tick(DT, true, false, 0.0)
	run.struck()
	assert_eq(run.outcome, RiteRun.Outcome.BOTCH)
	assert_eq(run.cause, RiteRun.CAUSE_BLOW)
	run.tick(DT, true, false, 0.0)
	assert_eq(run.outcome, RiteRun.Outcome.BOTCH)


func test_what_is_refused_and_why() -> void:
	Clock.set_hour(22.0)
	assert_eq(Rites.begin_refusal(Rites.SMALL_HOURS), &"RITE_SAY_UNKNOWN")
	Rites.learn(Rites.SMALL_HOURS)
	assert_eq(Rites.begin_refusal(Rites.SMALL_HOURS), &"RITE_SAY_LACKING")
	Game.add_item(&"ing_candle", 1)
	assert_eq(Rites.begin_refusal(Rites.SMALL_HOURS), &"RITE_SAY_LACKING")
	Game.add_item(&"ing_mandrake", 1)
	assert_eq(Rites.begin_refusal(Rites.SMALL_HOURS), &"")
	Clock.set_hour(12.0)
	assert_eq(Rites.begin_refusal(Rites.SMALL_HOURS), &"RITE_SAY_DAY")


func test_the_hours_of_the_rite() -> void:
	for hour: float in [20.0, 23.9, 0.0, 3.9]:
		assert_true(Rites.in_hours(hour), "in at %s" % hour)
	for hour: float in [19.9, 4.0, 5.0, 12.0]:
		assert_false(Rites.in_hours(hour), "out at %s" % hour)


func test_the_first_rite_of_a_run_is_booked_as_the_first() -> void:
	assert_eq(Rites.deed_for(Rites.SMALL_HOURS), Rites.DEED_FIRST)
	Game.state.run.deed_counts["deed_ritual_first:rit_small_hours"] = 1
	assert_eq(Rites.deed_for(Rites.SMALL_HOURS), Rites.DEED_REPEAT)
	assert_eq(Rites.deed_for(&"rit_other"), Rites.DEED_NEW)
