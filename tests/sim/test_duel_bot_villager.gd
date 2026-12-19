extends DuelTestBase
## M2-07 done-when: 20 seeded villager duels, no script errors.


func test_villager() -> void:
	var s: DuelBot.Summary = await fight(&"villager")
	assert_true(s.wins >= 1, "the bot beats a villager sometimes")
