extends DuelTestBase
## M2-07 done-when: 20 seeded watchman duels, no script errors.


func test_watchman() -> void:
	var s: DuelBot.Summary = await fight(&"watchman")
	assert_true(s.wins + s.losses >= COUNT / 2, "watchman duels are decided")
