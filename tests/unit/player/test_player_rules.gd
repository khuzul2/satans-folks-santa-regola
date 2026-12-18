extends TestCase
## M2-01: pure rules of the player (speeds, wound tiers, stamina, input buffer).


func _tuning() -> PlayerTuning:
	return PlayerTuning.new()


func test_target_speed_table() -> void:
	var t: PlayerTuning = _tuning()
	assert_almost(PlayerRules.target_speed(t, false, false, 0, 1.0), 3.2)
	assert_almost(PlayerRules.target_speed(t, false, true, 0, 1.0), 5.4)
	assert_almost(PlayerRules.target_speed(t, true, false, 0, 1.0), 1.6)
	assert_almost(PlayerRules.target_speed(t, false, true, 0, 1.1), 5.94)
	assert_almost(PlayerRules.target_speed(t, false, false, 5, 1.0), 2.88)
	assert_almost(PlayerRules.target_speed(t, false, false, 8, 1.0), 1.6)


func test_wound_tiers() -> void:
	var t: PlayerTuning = _tuning()
	assert_true(PlayerRules.can_sprint(t, 6))
	assert_false(PlayerRules.can_sprint(t, 7))
	assert_almost(PlayerRules.regen_factor(t, 3), 0.9)
	assert_almost(PlayerRules.regen_factor(t, 1), 1.0)
	assert_almost(PlayerRules.max_stamina_factor(t, 5), 0.75)
	assert_almost(PlayerRules.max_stamina_factor(t, 4), 1.0)


func test_footstep_radius() -> void:
	var t: PlayerTuning = _tuning()
	assert_almost(PlayerRules.footstep_radius(t, true, false, 1.0), 2.0)
	assert_almost(PlayerRules.footstep_radius(t, false, false, 1.0), 6.0)
	assert_almost(PlayerRules.footstep_radius(t, false, true, 1.0), 14.0)
	assert_almost(PlayerRules.footstep_radius(t, false, true, 0.5), 7.0)


func test_stamina_cycle() -> void:
	var s: PlayerStamina = PlayerStamina.new(_tuning(), 100.0)
	s.spend(15.0)
	assert_almost(s.value, 85.0)
	s.tick(0.7, 1.0, 1.0)
	assert_almost(s.value, 85.0)
	s.tick(0.2, 1.0, 1.0)   # 0.9 s since: 0.1 s of regen
	assert_almost(s.value, 85.0 + 2.2, 0.01)
	s.spend(500.0)
	assert_true(s.is_winded())
	assert_false(s.can_spend())
	s.tick(1.6, 1.0, 1.0)
	assert_false(s.is_winded())
	s.tick(10.0, 1.0, 0.75)
	assert_almost(s.value, 75.0, 0.001, "capped at 75% when Major")


func test_input_buffer_150ms() -> void:
	var b: InputBuffer = InputBuffer.new(0.15)
	b.ingest(PlayerCommand.make(Vector2.ZERO, [], [InputActions.DODGE]), 0.016)
	assert_true(b.has(InputActions.DODGE))
	b.ingest(PlayerCommand.new(), 0.1)
	assert_true(b.has(InputActions.DODGE), "still there at 100 ms")
	b.ingest(PlayerCommand.new(), 0.06)
	assert_false(b.has(InputActions.DODGE), "gone after 160 ms")
	b.ingest(PlayerCommand.make(Vector2.ZERO, [], [InputActions.ATTACK]), 0.016)
	assert_true(b.consume(InputActions.ATTACK))
	assert_false(b.consume(InputActions.ATTACK), "taken once")
