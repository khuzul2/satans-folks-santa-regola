extends TestCase
## PM1-W1: the head motion model (step rate, depth, no jumps at 144 Hz).

const DT: float = 1.0 / 144.0


class Run:
	var feet: int = 0
	var ys: Array[float] = []


func _run(speed: float, secs: float, hm: HeadMotion) -> Run:
	var r: Run = Run.new()
	var steps: int = int(secs / DT)
	for i: int in range(steps):
		r.feet += hm.advance(DT, speed, speed > 0.0)
		r.ys.append(hm.offset.y)
	return r


func _max_step(ys: Array[float]) -> float:
	var m: float = 0.0
	for i: int in range(1, ys.size()):
		m = maxf(m, absf(ys[i] - ys[i - 1]))
	return m


func _rate_check(speed: float, target_hz: float, depth: float) -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	_run(speed, 1.0, hm)                      # ease in
	var r: Run = _run(speed, 4.0, hm)
	var hz: float = float(r.feet) / 4.0
	assert_almost(hz, target_hz, target_hz * 0.1, "step rate at %.1f m/s: %.2f Hz" % [speed, hz])
	var ys: Array[float] = r.ys
	var lo: float = 1.0
	var hi: float = -1.0
	for y: float in ys:
		lo = minf(lo, y)
		hi = maxf(hi, y)
	assert_almost(hi - lo, depth, depth * 0.1, "dip depth at %.1f m/s: %.4f m" % [speed, hi - lo])


func test_step_rate_and_depth_walk() -> void:
	_rate_check(3.2, 2.1, 0.012)


func test_step_rate_and_depth_sprint() -> void:
	_rate_check(5.4, 2.6, 0.022)


func test_step_rate_and_depth_crouch() -> void:
	_rate_check(1.6, 1.6, 0.006)


func test_never_a_vibration() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	var r: Run = _run(5.4 * 1.1, 3.0, hm)
	assert_true(float(r.feet) / 3.0 < 3.5, "no more than 3.5 steps/s even when fast")


func test_low_point_is_the_footfall() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	_run(3.2, 1.5, hm)
	var found: bool = false
	for i: int in range(400):
		var feet: int = hm.advance(DT, 3.2, true)
		if feet > 0:
			found = true
			assert_true(hm.offset.y < -0.5 * hm.level * 0.97, "the head is at the bottom of the dip on the footfall")
	assert_true(found)


func test_no_jump_start_stop_land() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	var all: Array[float] = []
	var a: Run = _run(3.2, 2.0, hm)
	all.append_array(a.ys)
	var b: Run = _run(0.0, 1.5, hm)       # stop
	all.append_array(b.ys)
	var c: Run = _run(5.4, 1.5, hm)       # start sprinting
	all.append_array(c.ys)
	assert_true(_max_step(all) < 0.002, "max frame step %.4f m" % _max_step(all))
	hm.land(9.0)                                  # a hard landing: a smooth dip of at most about 1.5 m/s
	var d: Run = _run(0.0, 1.5, hm)
	assert_true(_max_step(d.ys) < 0.012, "landing frame step %.4f m" % _max_step(d.ys))


func test_stop_finishes_step() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	_run(3.2, 1.0, hm)
	_run(0.0, 1.0, hm)
	assert_almost(hm.phase, roundf(hm.phase), 0.001, "stopped on a footfall")
	assert_true(hm.level < 0.0005)


func test_landing_dip_springs() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	hm.land(10.0)
	var low: float = 0.0
	for i: int in range(288):
		hm.advance(DT, 0.0, false)
		low = minf(low, hm.offset.y)
	assert_true(low < -0.05 and low >= -0.18 - 0.01, "dip %.3f" % low)
	assert_almost(hm.offset.y, 0.0, 0.002, "settled")


func test_off_setting_is_still() -> void:
	var hm: HeadMotion = HeadMotion.new(PlayerTuning.new())
	hm.scale = 0.0
	_run(5.4, 2.0, hm)
	assert_almost(hm.offset.y, 0.0)
	assert_almost(hm.roll, 0.0)
