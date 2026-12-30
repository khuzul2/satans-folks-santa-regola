extends TestCase
## A dog's way over free ground: the same however small the portions it is found in, and found in few of them on any computer.

const FROM: Vector3 = Vector3(0.1, 0.0, 0.1)
const TO: Vector3 = Vector3(12.1, 0.0, 0.1)


## A field with a wall across the straight line, open round its one end.
func _field(at: Vector3) -> bool:
	return not (at.x > 5.0 and at.x < 6.0 and at.z > -3.0 and at.z < 8.0)


func _way(folk: PackedVector3Array = PackedVector3Array()) -> DogWay:
	return DogWay.new(FROM, TO, PackedVector3Array(), _field, folk, 1.0)


func test_the_same_way_in_any_portions() -> void:
	var at_once: DogWay = _way()
	at_once.work(1000000)
	assert_true(at_once.done and not at_once.points.is_empty(), "no way round the wall")
	for p: Vector3 in at_once.points:
		assert_true(_field(p), "through the wall at %s" % p)
	assert_almost(at_once.points[-1].x, TO.x, 0.01)
	for least: int in [1, 5, 12]:
		var little: DogWay = _way()
		for i: int in range(5000):
			if little.done:
				break
			little.work(0, least)
		assert_eq(little.points, at_once.points, "%d steps at a time" % least)


## Whether any stretch of the way, a hand's width at a time, leaves the free ground.
func _leaves(way: DogWay, field: Callable, from: Vector3) -> bool:
	var was: Vector3 = from
	for p: Vector3 in way.points:
		var n: int = ceili(was.distance_to(p) / 0.1)
		for k: int in range(1, n + 1):
			if not field.call(was.lerp(p, float(k) / float(n))):
				return true
		was = p
	return false


func test_no_way_leads_through_a_fence_that_cannot_be_rounded() -> void:
	var fence: Callable = func(at: Vector3) -> bool: return at.x < 5.0 or at.x > 5.5
	var way: DogWay = DogWay.new(FROM, TO, PackedVector3Array(), fence, PackedVector3Array(), 1.0)
	way.work(1000000)
	assert_true(way.done and way.points.is_empty(), "through the fence: %s" % [way.points])


func test_a_way_past_a_place_of_the_guide_that_cannot_be_come_to() -> void:
	# the guide leads through a pen; round the pen there is room, and the way goes there
	var pen: Callable = func(at: Vector3) -> bool: return maxf(absf(at.x - 6.0), absf(at.z)) < 1.7 or maxf(absf(at.x - 6.0), absf(at.z)) > 2.3
	var way: DogWay = DogWay.new(FROM, TO, PackedVector3Array(), pen, PackedVector3Array(), 1.0)
	way.work(1000000)
	assert_true(not way.points.is_empty(), "no way round the pen")
	assert_true(not _leaves(way, pen, FROM), "through the pen: %s" % [way.points])


func test_a_dog_caught_where_none_can_be_comes_out() -> void:
	var caught: Callable = func(at: Vector3) -> bool: return Vector2(at.x - FROM.x, at.z - FROM.z).length() > 0.6
	var way: DogWay = DogWay.new(FROM, TO, PackedVector3Array(), caught, PackedVector3Array(), 1.0)
	way.work(1000000)
	assert_true(not way.points.is_empty(), "no way out")
	for p: Vector3 in way.points:
		var out: bool = caught.call(p)
		assert_true(out, "still caught at %s" % p)


func test_a_slow_computer_takes_as_many_portions() -> void:
	var way: DogWay = _way()
	var portions: int = 0
	while not way.done and portions < 1000:
		way.work(0, VillageDogs.PLAN_STEPS)          # no time at all: only the steps it always takes
		portions += 1
	assert_true(portions < 40, "%d portions" % portions)


func test_the_way_keeps_off_who_stands_about() -> void:
	var folk: PackedVector3Array = PackedVector3Array([Vector3(3.0, 0.0, 0.0), Vector3(9.0, 0.0, -1.0)])
	var way: DogWay = _way(folk)
	way.work(1000000)
	assert_true(not way.points.is_empty(), "no way")
	for p: Vector3 in way.points:
		for who: Vector3 in folk:
			assert_true(Vector2(p.x - who.x, p.z - who.z).length() > 0.9, "%s by %s" % [p, who])


func test_a_dog_passes_by_the_side_but_runs_into_nobody() -> void:
	# metres before and after a step of 3 cm, 0.7 m being kept
	assert_true(VillageDogs._runs_into(0.69, 0.66, 0.03, 0.7), "straight at somebody")
	assert_true(not VillageDogs._runs_into(0.69, 0.685, 0.03, 0.7), "past somebody's side")
	assert_true(not VillageDogs._runs_into(0.6, 0.62, 0.03, 0.7), "away again")
	assert_true(VillageDogs._runs_into(0.69, 0.668, 0.03, 0.7), "past them, but too near")
	assert_true(VillageDogs._runs_into(0.52, 0.519, 0.03, 0.7), "too near for that too")
	assert_true(not VillageDogs._runs_into(0.8, 0.77, 0.03, 0.7), "not there yet")
