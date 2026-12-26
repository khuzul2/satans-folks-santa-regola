extends TestCase
## The loading screen (GameMain): it covers the valley while it is built, blocks the pause menu and goes away by itself.

const MAIN: String = "res://scenes/main.tscn"

var _tree: SceneTree
var _port: SubViewport


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)


func after_each() -> void:
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
	await _tree.physics_frame
	Game.new_game(1)


func _open(forced: bool) -> GameMain:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	var main: GameMain = (load(MAIN) as PackedScene).instantiate() as GameMain
	main.force_loading_screen = forced
	_port.add_child(main)
	return main


func _wait_until(cond: Callable) -> bool:
	for i: int in range(2400):
		if cond.call():
			return true
		await _tree.process_frame
	return false


func test_covers_the_load_and_goes_away() -> void:
	var main: GameMain = _open(true)
	assert_true(main.loading != null, "the screen is there before the first picture")
	assert_eq(main.loading.line_key, &"UI_LOADING_NEW")
	main.pause_menu.open()
	assert_false(_tree.paused, "no pause while loading")
	assert_true(await _wait_until(func() -> bool: return main.is_ready_to_play), "the valley is up")
	assert_false(main.pause_menu.blocked, "the pause menu works again")
	assert_eq(main.loading.bar.value, 1.0, "the bar is full")
	assert_true(await _wait_until(func() -> bool: return main.loading == null), "the screen is gone")


func test_a_resumed_valley_says_which_day() -> void:
	var screen: LoadingScreen = LoadingScreen.new()
	screen.line_key = &"UI_LOADING_RESUME"
	screen.day = 1
	_tree.root.add_child(screen)
	assert_eq(screen.line.text, "Returning to the valley, day 1")
	screen.queue_free()


func test_tests_and_tools_get_none() -> void:
	var main: GameMain = _open(false)
	assert_true(main.loading == null)
	assert_true(await _wait_until(func() -> bool: return main.is_ready_to_play), "the valley is up")
