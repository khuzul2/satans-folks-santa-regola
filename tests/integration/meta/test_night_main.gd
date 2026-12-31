extends TestCase
## M3-27: the real main scene: the night director and the wolf packs are there, the packs are bound to the saved state, and a
## save and a load keep the night.

const MAIN: String = "res://scenes/main.tscn"
const SLOT: StringName = &"valley_1"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_night_main_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	await _close()
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _open() -> void:
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_main.save_dir = _dir
	_port.add_child(_main)
	for i: int in range(2400):
		if _main.is_ready_to_play:
			break
		await _tree.physics_frame
	assert_true(_main.is_ready_to_play, "the valley is up")


func _close() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		for i: int in range(3):
			await _tree.physics_frame


func test_both_directors_stand_and_the_night_is_saved() -> void:
	await _open()
	var night: NightDirector = NightDirector.current(_tree)
	var packs: WolfPacks = WolfPacks.current(_tree)
	assert_not_null(night)
	assert_not_null(packs)
	assert_true(is_same(packs.state, Game.state.night.packs), "bound")
	night.prewarming = false
	Game.state.miclet.opening_over = true
	Clock.set_hour(19.0)
	Soul.debug_set_shadow(5)
	for i: int in range(90):
		await _tree.physics_frame
	var state: NightState = Game.state.night
	assert_true(state.key >= 0 and state.count >= 1, "rolled: %d" % state.count)
	assert_eq(state.packs.size(), 2, "both packs")
	var count: int = state.count
	var key: int = state.key
	var wolves: int = WolfPackRules.wolves(state.packs[0])
	Saves.save_leaving()
	await _close()
	Game.new_game(99)
	await _open()
	var back: NightState = Game.state.night
	assert_eq(back.key, key)
	assert_eq(back.count, count, "not rolled again")
	var again: WolfPacks = WolfPacks.current(_tree)
	assert_true(is_same(again.state, back.packs), "bound again after the load")
	assert_eq(back.packs.size(), 2)
	assert_eq(WolfPackRules.wolves(back.packs[0]), wolves)
	assert_not_null(NightDirector.current(_tree))
