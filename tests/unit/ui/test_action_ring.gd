extends TestCase
## P3-100: the layout and numbers of the action ring.


func test_the_ring_fills_from_nothing_to_full() -> void:
	assert_eq(ActionRing.ticks_filled(0.0), 0)
	assert_eq(ActionRing.ticks_filled(0.25), ActionRing.TICKS / 4)
	assert_eq(ActionRing.ticks_filled(1.0), ActionRing.TICKS)
	assert_eq(ActionRing.ticks_filled(1.4), ActionRing.TICKS)


func test_whole_seconds_left() -> void:
	assert_eq(ActionRing.seconds_left(6.0, 0.0), 6)
	assert_eq(ActionRing.seconds_left(4.0, 0.5), 2)
	assert_eq(ActionRing.seconds_left(4.0, 0.49), 3, "2.04 s left still reads 3")
	assert_eq(ActionRing.seconds_left(13.0, 0.0), 13, "a mark's longer bandage")
	assert_eq(ActionRing.seconds_left(5.2, 0.0), 6, "5.2 s: not yet 5")
	assert_eq(ActionRing.seconds_left(6.0, 0.999), 1, "never 0 while it runs")
	assert_eq(ActionRing.seconds_left(6.0, 1.0), 0)
	assert_eq(ActionRing.seconds_left(0.0, 0.5), 0, "unknown length")


func test_it_stands_just_under_the_middle_and_scales_with_the_height() -> void:
	var small: Vector2 = ActionRing.centre(Vector2(1600.0, 900.0))
	var big: Vector2 = ActionRing.centre(Vector2(3200.0, 1800.0))
	assert_almost(small.x, 800.0, 0.01)
	assert_almost(small.y, 450.0 + ActionRing.CENTRE_DOWN * UiTheme.pixel_scale(900.0), 0.01)
	assert_almost(big.y, small.y * 2.0, 0.01)


func test_lines_and_glyphs() -> void:
	assert_eq(ActionRing.action_key(&"PROMPT_PICK"), &"RING_PICKING")
	assert_eq(ActionRing.action_key(&"PROMPT_PULL_ARROW"), &"PROMPT_PULL_ARROW", "a later hold shows its own text key")
	assert_eq(tr(&"RING_PICKING"), "Picking the lock")
	assert_eq(tr(&"RING_SECONDS") % 2, "2 s")
	assert_eq(ActionRing.mouse_for(InputActions.ATTACK), MOUSE_BUTTON_LEFT)
	assert_eq(ActionRing.mouse_for(InputActions.INTERACT), 0)
