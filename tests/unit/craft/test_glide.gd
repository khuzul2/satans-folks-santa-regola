extends TestCase
## Glide goes from target to target without a jump in place or speed; RingPath is the way of the ring's shader.

const DT: float = 1.0 / 60.0


func test_a_new_target_keeps_the_speed_and_is_reached() -> void:
	var g: Glide = Glide.new()
	g.place(Transform3D.IDENTITY)
	var last: Vector3 = Vector3.ZERO
	var speed: Vector3 = Vector3.ZERO
	var worst: float = 0.0
	for i: int in range(90):
		var second: bool = i >= 20
		var target: Vector3 = Vector3(0.0, 0.3, 0.0) if second else Vector3(0.4, 0.0, 0.0)
		var at: Vector3 = g.follow(DT, &"b" if second else &"a", Transform3D(Basis(Vector3.UP, 1.0 if second else 0.0), target), 0.5).origin
		var now: Vector3 = (at - last) / DT
		worst = maxf(worst, (now - speed).length())
		speed = now
		last = at
	assert_true(worst < 0.35, "its speed changes by %.2f m/s in a frame at the most" % worst)
	assert_true(g.arrived())
	assert_true(last.distance_to(Vector3(0.0, 0.3, 0.0)) < 0.0001)
	assert_true(absf(g.at.basis.get_euler().y - 1.0) < 0.001)


func test_it_stays_on_what_moves() -> void:
	var g: Glide = Glide.new()
	g.place(Transform3D.IDENTITY)
	for i: int in range(120):
		var target: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.2 * sin(float(i) * 0.1), 0.0, 0.0))
		g.follow(DT, &"m", target, 0.3)
		if i > 20:
			assert_true(g.at.origin.is_equal_approx(target.origin))


func test_the_way_of_the_stick() -> void:
	var seat: float = 0.36
	var begin: Vector2 = RingPath.tip(0.0, seat)
	assert_true(begin.y > 1.3 and absf(begin.x) < 0.3, "it begins before him: %s" % begin)
	var last: Vector2 = begin
	for i: int in range(1, 690):
		var at: Vector2 = RingPath.tip(float(i) * 0.001, seat)
		assert_true(at.distance_to(last) < 0.06, "one line")
		assert_true(absf(at.length() - RingPath.RING_R) < 0.15, "round")
		last = at
	assert_true(last.distance_to(begin) < 0.5, "and closed")
	assert_eq(RingPath.stroke_of(0.5), 0)
	assert_eq(RingPath.stroke_of(0.75), 1)
	assert_eq(RingPath.stroke_of(1.0), 8)
	for i: int in range(700, 850):
		assert_true(RingPath.tip(float(i) * 0.001, seat).distance_to(Vector2(-seat, 0.0)) < 0.45, "the root's mark")
	for i: int in range(860, 1001):
		assert_true(RingPath.tip(float(i) * 0.001, seat).distance_to(Vector2(seat, 0.0)) < 0.45, "the candle's mark")
