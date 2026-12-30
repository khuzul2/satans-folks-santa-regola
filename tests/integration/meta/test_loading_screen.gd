extends TestCase
## The loading screen (GameMain): it covers the valley while it is built, blocks the pause menu and goes away by itself.

const MAIN: String = "res://scenes/main.tscn"
const PREPARED: String = "user://test_prepared.txt"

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
	DirAccess.remove_absolute(PREPARED)
	await _tree.physics_frame
	Game.new_game(1)


func _open(forced: bool) -> GameMain:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	var main: GameMain = (load(MAIN) as PackedScene).instantiate() as GameMain
	main.force_loading_screen = forced
	main.first_start_path = PREPARED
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
	assert_true(main.loading.first_line != null, "a first start: the screen says why it takes so long")
	main.pause_menu.open()
	assert_false(_tree.paused, "no pause while loading")
	assert_true(await _wait_until(func() -> bool: return main.is_ready_to_play), "the valley is up")
	assert_false(FirstStart.is_first(PREPARED), "the next start is no first one")
	assert_false(main.pause_menu.blocked, "the pause menu works again")
	assert_eq(main.loading.bar.value, 1.0, "the bar is full")
	assert_true(await _wait_until(func() -> bool: return main.loading == null), "the screen is gone")


func test_a_resumed_valley_says_which_day() -> void:
	var screen: LoadingScreen = LoadingScreen.new()
	screen.line_key = &"UI_LOADING_RESUME"
	screen.day = 1
	_tree.root.add_child(screen)
	assert_eq(screen.line.text, "Returning to the valley, day 1")
	assert_true(screen.first_line == null, "nothing about a first start")
	screen.queue_free()


func test_tests_and_tools_get_none() -> void:
	var main: GameMain = _open(false)
	assert_true(main.loading == null)
	assert_true(await _wait_until(func() -> bool: return main.is_ready_to_play), "the valley is up")


func test_another_version_or_card_is_a_first_start_again() -> void:
	assert_true(FirstStart.is_first(PREPARED), "never started")
	FirstStart.is_over(PREPARED)
	assert_false(FirstStart.is_first(PREPARED), "started before")
	var file: FileAccess = FileAccess.open(PREPARED, FileAccess.WRITE)
	file.store_string("another card 1 2")
	file.close()
	assert_true(FirstStart.is_first(PREPARED), "prepared for something else")


## The start picture lies under the loading screen: with another size its title would jump.
func test_the_start_pictures_match() -> void:
	var usual: Texture2D = load("res://assets/ui/boot_splash.png") as Texture2D
	var first: Texture2D = load(FirstStart.PICTURE) as Texture2D
	assert_eq(first.get_size(), usual.get_size())
	assert_eq(tr(LoadingScreen.FIRST_KEY).left(11), "First start")
