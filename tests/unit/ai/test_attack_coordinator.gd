extends TestCase
## M2-07: the attack tokens. At most 2 melee and 1 ranged at once; the rest wait their turn, in order; a lease runs out.


func _actors(n: int) -> Array[Node]:
	var out: Array[Node] = []
	for i: int in range(n):
		out.append(Node.new())
	return out


func _free(list: Array[Node]) -> void:
	for n: Node in list:
		n.free()


func test_two_melee_and_one_ranged() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var a: Array[Node] = _actors(6)
	var granted: int = 0
	for n: Node in a:
		if c.request(n, AttackCoordinator.Kind.MELEE):
			granted += 1
	assert_eq(granted, 2, "two melee tokens")
	assert_eq(c.count(AttackCoordinator.Kind.MELEE), 2)
	assert_true(c.request(a[5], AttackCoordinator.Kind.RANGED), "a ranged token is separate")
	assert_false(c.request(a[4], AttackCoordinator.Kind.RANGED), "only one ranged")
	assert_eq(c.peak_melee, 2)
	_free(a)
	c.free()


func test_release_passes_the_token_in_order_of_arrival() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var a: Array[Node] = _actors(5)
	for n: Node in a:
		c.request(n)                         # 0 and 1 hold; 2, 3, 4 wait in that order
	c.release(a[0])
	assert_false(c.request(a[4]), "4 asked last and must wait")
	assert_false(c.request(a[3]), "3 is behind 2")
	assert_true(c.request(a[2]), "2 has waited longest")
	c.release(a[1])
	assert_true(c.request(a[3]))
	_free(a)
	c.free()


func test_lease_expires_and_renews() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	c.lease_s = 2.0
	var a: Array[Node] = _actors(3)
	c.request(a[0])
	c.request(a[1])
	assert_false(c.request(a[2]))
	c.tick(1.5)
	c.request(a[0])                          # renewed
	c.tick(1.0)                              # a[1] ran out, a[0] did not
	assert_true(c.holds(a[0]))
	assert_false(c.holds(a[1]))
	assert_true(c.request(a[2]))
	_free(a)
	c.free()


func test_freed_holder_gives_its_token_back() -> void:
	var c: AttackCoordinator = AttackCoordinator.new()
	var a: Array[Node] = _actors(3)
	c.request(a[0])
	c.request(a[1])
	a[0].free()
	assert_true(c.request(a[2]), "a dead attacker's token is free again")
	a[1].free()
	a[2].free()
	c.free()
