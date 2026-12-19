extends DuelTestBase
## M2-07 done-when: 20 seeded wolf duels, no script errors.


func test_wolf() -> void:
	var s: DuelBot.Summary = await fight(&"wolf")
	assert_true(s.wins >= 1, "the bot beats a wolf sometimes")
