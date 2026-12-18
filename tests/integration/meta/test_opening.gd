extends TestCase
## PM1-01: the game shell. New game -> 18:30 on the south road; the bed starts the dream (clock held,
## the Dream up); finishing it wakes the player on day 1 at 05:00 in the village; pausing stops the clock.

const MAIN: String = "res://scenes/main.tscn"
const DT: float = 1.0 / 60.0

var _tree: SceneTree
var _main: GameMain
var _port: SubViewport      # an own World3D: the game's navigation map and physics space die with it


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	_main.opening.fade_out_s = 0.05
	_main.opening.fade_in_s = 0.05
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _count(node: Node, type_check: Callable) -> int:
	var n: int = 1 if type_check.call(node) else 0
	for c: Node in node.get_children():
		n += _count(c, type_check)
	return n


func test_new_game_starts_on_the_road_at_dusk() -> void:
	assert_true(_main.is_ready_to_play, "the ground streamed in")
	assert_almost(Clock.now_hours(), 18.5, 0.05, "opening clock")
	assert_eq(Clock.day(), 0)
	assert_false(Clock.is_held(), "the loading hold is released")
	var p: Player = _main.player
	assert_almost(p.global_position.x, 0.0, 1.0)
	assert_almost(p.global_position.z, 470.0, 1.0)
	assert_true(p.is_on_floor(), "standing on the ground, y=%s ground=%s" % [p.global_position.y, _main.ground_y(p.global_position.x, p.global_position.z)])
	var fwd: Vector3 = -p.camera.global_basis.z
	assert_true(fwd.z < -0.99, "facing north (-Z)")
	assert_eq(_main.opening.stage, OpeningDirector.Stage.ARRIVAL)
	assert_eq(_count(_main, func(n: Node) -> bool: return n is WorldEnvironment), 1, "one WorldEnvironment")
	assert_eq(_count(_main, func(n: Node) -> bool: return n is WorldEnvironmentController), 1, "one controller")


func test_sleep_runs_dream_then_wakes_at_dawn_in_the_village() -> void:
	var op: OpeningDirector = _main.opening
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(40)
	assert_eq(op.stage, OpeningDirector.Stage.DREAM)
	assert_true(Clock.is_held(), "clock held during the dream")
	assert_eq(Game.state.time.held_by, &"dream")
	assert_true(op.dream_node is DreamWorld, "the real Dream is up, not the placeholder")
	assert_false(op.used_placeholder)
	var dream: DreamWorld = op.dream_node as DreamWorld
	dream.skip()      # the three stations are proved in tests/integration/world/test_dream.gd
	await _frames(40)
	assert_eq(op.stage, OpeningDirector.Stage.DONE)
	assert_false(_main.player.scripted, "the player has the controls back (real dream)")
	assert_eq(Clock.day(), 1)
	assert_almost(Clock.now_hours(), 5.0, 0.05)
	assert_false(Clock.is_held(), "clock released")
	var d: float = Vector2(_main.player.global_position.x - 18.0, _main.player.global_position.z - 92.0).length()
	assert_true(d < 8.0, "woke at the inn, distance %s" % d)
	var inn: Node3D = PlaceLoader.current(_tree).place(&"poi_inn")
	var local: Vector3 = inn.to_local(_main.player.global_position)
	assert_true(local.x > 0.0 and local.x < 4.0 and local.z > -6.0 and local.z < 0.0, "woke inside the inn room %s" % local)
	assert_almost(local.y, 3.0, 0.3, "upstairs")
	var wake: Marker3D = inn.get_node("WakePoint") as Marker3D
	var face: Vector3 = -_main.player.camera.global_basis.z
	var want: Vector3 = -wake.global_basis.z
	assert_true(face.dot(want) > 0.95, "faces into the room")
	assert_almost(_main.fade.alpha(), 0.0, 0.01, "screen clear")
	assert_false(_main.sleep_spot.interactable.enabled, "the opening bed is spent")


func test_placeholder_dream_path_wakes_and_frees_the_player() -> void:
	var op: OpeningDirector = _main.opening
	op.dream_scene_path = "res://scenes/world/poi/__missing_dream__.tscn"
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(40)
	assert_true(op.used_placeholder, "the placeholder is used")
	assert_true(Clock.is_held(), "clock held")
	var node: Node = op.dream_node
	assert_not_null(node)
	node.emit_signal(&"finished")
	await _frames(60)
	assert_eq(op.stage, OpeningDirector.Stage.DONE)
	assert_false(_main.player.scripted, "the player has the controls back (placeholder)")
	assert_false(Clock.is_held(), "clock released")
	assert_eq(Clock.day(), 1)


func test_the_opening_uses_the_inn_bed() -> void:
	var inn: Node3D = PlaceLoader.current(_tree).place(&"poi_inn")
	assert_not_null(inn, "inn placed")
	assert_true(inn.is_ancestor_of(_main.sleep_spot), "the sleep spot is the inn's bed")
	assert_null(_main.get_node_or_null("SleepSpot"), "no temporary spot")


func test_a_second_sleep_does_nothing() -> void:
	_main.sleep_spot.interactable.trigger(_main.player)
	await _frames(40)
	var dream: DreamWorld = _main.opening.dream_node as DreamWorld
	dream.skip()
	await _frames(40)
	_main.opening.begin_sleep()
	await _frames(5)
	assert_eq(_main.opening.stage, OpeningDirector.Stage.DONE)
	assert_eq(Clock.day(), 1)


func test_pausing_stops_the_clock() -> void:
	var before: float = Clock.now_hours()
	_main.pause_menu.open()
	assert_true(_tree.paused)
	await _frames(30)
	assert_almost(Clock.now_hours(), before, 0.0000001, "clock frozen by the pause")
	_main.pause_menu.close()
	assert_false(_tree.paused)
	await _frames(60)
	assert_true(Clock.now_hours() > before, "clock runs again")


func test_closing_the_pause_menu_restores_the_previous_mouse_mode() -> void:
	# The display server of a headless run ignores some modes, so compare with what the Input singleton reports.
	var before: Input.MouseMode = Input.mouse_mode
	_main.pause_menu.open()
	assert_eq(_main.pause_menu.previous_mouse_mode, before, "open() remembers the mode")
	assert_eq(Input.mouse_mode, Input.MOUSE_MODE_VISIBLE)
	_main.pause_menu.close()
	assert_eq(Input.mouse_mode, before, "close() restores it instead of forcing CAPTURED")


func test_overlapping_fades_both_complete() -> void:
	var fade: FadeOverlay = _main.fade
	var done: Array[int] = [0]
	var first: Callable = func() -> void:
		await fade.fade_to(1.0, 0.5)
		done[0] += 1
	var second: Callable = func() -> void:
		await fade.fade_to(0.0, 0.1)
		done[0] += 10
	first.call()
	await _frames(3)
	second.call()
	await _frames(30)
	assert_eq(done[0], 11, "both awaiters resumed")
	assert_almost(fade.alpha(), 0.0, 0.01)


func test_prompt_follows_focus_and_stamina_shows_only_when_spent() -> void:
	var hud: Node = _main.get_node("Hud")
	var prompt: InteractPrompt = hud.get_node("InteractPrompt") as InteractPrompt
	var bar: StaminaIndicator = hud.get_node("StaminaIndicator") as StaminaIndicator
	assert_false(prompt.is_showing())
	assert_false(bar.is_showing())
	Bus.focus_changed.emit(&"PROMPT_SLEEP")
	await _frames(30)
	assert_true(prompt.is_showing())
	assert_true(prompt.label.text.contains("Sleep"), prompt.label.text)
	Bus.focus_changed.emit(&"")
	await _frames(80)
	assert_false(prompt.is_showing())
	Bus.stamina_changed.emit(0.5, false)
	await _frames(30)
	assert_true(bar.is_showing())
	Bus.stamina_changed.emit(1.0, false)
	await _frames(80)
	assert_false(bar.is_showing())
