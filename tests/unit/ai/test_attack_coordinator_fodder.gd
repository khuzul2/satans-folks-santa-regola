extends TestCase
## M2-18: the fodder pool of the night ambushes (game-design.md 8.8) is separate from the 2 melee and 1 ranged tokens of 8.6.


func _actors(n: int) -> Array[Node]:
	var out: Array[Node] = []
	for i: int in range(n):
		out.append(Node.new())
	return out


func _free(list: Array[Node]) -> void:
	for n: Node in list:
		n.free()


func test_the_fodder_pool_holds_four_and_the_others_wait() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var a: Array[Node] = _actors(12)
	var granted: int = 0
	for n: Node in a:
		if c.request(n, AttackCoordinator.Kind.FODDER):
			granted += 1
	assert_eq(granted, 4, "four fodder tokens")
	assert_eq(c.count(AttackCoordinator.Kind.FODDER), 4)
	assert_eq(c.peak_fodder, 4)
	assert_eq(c.count(AttackCoordinator.Kind.MELEE), 0, "the melee pool is untouched")
	_free(a)
	c.free()


func test_fodder_never_takes_a_melee_token_and_melee_never_takes_a_fodder_one() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var fodder: Array[Node] = _actors(8)
	var elites: Array[Node] = _actors(4)
	for n: Node in fodder:
		c.request(n, AttackCoordinator.Kind.FODDER)
	var elite_granted: int = 0
	for n: Node in elites:
		if c.request(n, AttackCoordinator.Kind.MELEE):
			elite_granted += 1
	assert_eq(elite_granted, 2, "two elite melee tokens while four fodder hold theirs")
	assert_eq(c.count(AttackCoordinator.Kind.FODDER), 4)
	assert_eq(c.count(AttackCoordinator.Kind.MELEE), 2)
	assert_eq(c.peak_melee, 2)
	assert_true(c.request(elites[3], AttackCoordinator.Kind.RANGED), "the ranged token is a third pool")
	_free(fodder)
	_free(elites)
	c.free()


func test_a_freed_fodder_token_goes_to_the_one_who_waited_longest() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var a: Array[Node] = _actors(7)
	for n: Node in a:
		c.request(n, AttackCoordinator.Kind.FODDER)       # 0..3 hold; 4, 5, 6 wait in that order
	c.release(a[1])
	assert_false(c.request(a[6], AttackCoordinator.Kind.FODDER), "6 asked last")
	assert_true(c.request(a[4], AttackCoordinator.Kind.FODDER), "4 asked first")
	assert_eq(c.count(AttackCoordinator.Kind.FODDER), 4)
	c.reset()
	assert_eq(c.peak_fodder, 0)
	_free(a)
	c.free()


func test_the_pool_size_comes_from_the_tuning_file() -> void:
	var t: AmbushTuning = AmbushTuning.load_default()
	assert_eq(t.fodder_pool, 4)
	assert_eq(AttackCoordinator.new().capacity(AttackCoordinator.Kind.FODDER), 4)
	assert_eq(t.cleave_for(&"wpn_sword", false), 3, "the arming sword cleaves three")
	assert_eq(t.cleave_for(&"wpn_club", false), 2, "the others two")
