extends TestCase
## M2-V: the combat yard is a training ground. Nothing from it reaches the valley (wounds, Ire, deeds, items, effects), the
## valley cannot be left in the middle of the death restart, and the bandage works again after Rest and after a fall.

const MAIN: String = "res://scenes/main.tscn"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _items_at_boot: Dictionary = {}


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	Game.new_game(1)
	_port = SubViewport.new()
	_port.own_world_3d = true
	_tree.root.add_child(_port)


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
	var coord: Node = _tree.get_first_node_in_group(AttackCoordinator.GROUP)
	if coord != null:
		coord.queue_free()
	await _frames(3)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


func _wait_until(cond: Callable, max_frames: int) -> bool:
	for i: int in range(max_frames):
		if cond.call():
			return true
		await _tree.physics_frame
	return false


func _boot_and_enter() -> void:
	_main = (load(MAIN) as PackedScene).instantiate() as GameMain
	_port.add_child(_main)
	assert_true(await _wait_until(func() -> bool: return _main.is_ready_to_play, 2400), "the valley is up")
	_items_at_boot = Game.state.player.items.duplicate()
	_main.pause_menu.yard_requested.emit()
	assert_true(await _wait_until(func() -> bool: return _main.in_yard and _main.yard_controller != null and not _main.pause_menu.blocked, 900), "in the yard")
	await _frames(5)


func _leave() -> void:
	_main.pause_menu.valley_requested.emit()
	assert_true(await _wait_until(func() -> bool: return not _main.in_yard and _main.is_ready_to_play and _main.world != null and not _main.pause_menu.blocked, 2400), "back in the valley")
	await _frames(5)


func _ctx() -> CedeContext:
	var c: CedeContext = CedeContext.new()
	c.situation = Enums.CedeSituation.COMBAT
	return c


func test_nothing_from_the_yard_reaches_the_valley() -> void:
	await _boot_and_enter()
	var shadow_before: int = Game.state.run.shadow_points
	Game.set_wounds(6, 0.0)
	Game.state.player.bandage_used_tonight = true
	assert_true(Soul.cede(Enums.Sin.IRE, _ctx()).ok, "a Cede in the yard")
	Soul.commit_deed(&"deed_murder", Vector3.ZERO, 0, &"en_villager#1")
	Soul.commit_deed(&"deed_execution_ire", Vector3.ZERO, 0, &"en_villager#1")
	Game.add_item(&"itm_arrow", 5)
	assert_true(Game.state.run.shadow_points > 0 or not Game.state.run.deed_counts.is_empty(), "the yard did book something")
	await _leave()
	assert_eq(Game.state.player.wound_points, 0, "no wounds carried out")
	assert_false(Game.state.player.bandage_used_tonight, "the bandage state is the valley's")
	assert_eq(Game.state.run.sins[Enums.Sin.IRE], 0, "no Ire sin")
	assert_eq(Game.state.run.shadow_points, shadow_before, "no shadow points")
	assert_true(Game.state.run.deed_counts.is_empty(), "no deeds")
	assert_eq(Game.state.run.effects.size(), 0, "no effects")
	assert_eq(Game.state.player.items, _items_at_boot, "no ammunition carried out")
	assert_false(Soul.is_in_ire(), "no Ire in the valley")


func test_no_phantom_ire_in_the_valley_at_the_hour_of_the_cede() -> void:
	await _boot_and_enter()
	Soul.cede(Enums.Sin.IRE, _ctx())
	await _leave()
	var started: Array[StringName] = []
	var on_start: Callable = func(id: StringName) -> void: started.append(id)
	Soul.effect_started.connect(on_start)
	Clock.set_hour(22.9)
	Clock.advance(10.0)
	await _frames(10)
	Soul.effect_started.disconnect(on_start)
	assert_false(started.has(CedeRules.IRE_SURGE), "Ire does not fire at 23:00")
	assert_false(Soul.is_in_ire())


func test_leaving_during_the_death_restart_arrives_unhurt() -> void:
	await _boot_and_enter()
	var ended_before: int = Game.state.valley.ended_by
	Game.set_wounds(9, 0.0)
	Game.state.player.bandage_used_tonight = true
	Game.end_run(Enums.RunEnd.DEATH)
	assert_true(_main.yard_controller.is_dying(), "the fall is running")
	await _leave()
	assert_eq(Game.state.player.wound_points, 0, "arrives with the wounds the valley had")
	assert_false(Game.state.player.bandage_used_tonight)
	assert_eq(Game.state.valley.deaths, 0, "a fall in the yard is not a death of the run")
	assert_eq(Game.state.valley.ended_by, ended_before)
	assert_false(_main.player.wounds.dead, "alive")
	await _frames(240)
	assert_eq(Game.state.player.wound_points, 0, "and the dead yard does not come back to kill the valley")


func test_rest_and_the_death_reset_give_the_bandage_back() -> void:
	Game.state.player.bandage_charge = 0
	Game.state.player.bandage_used_tonight = true
	YardFights.rest(null)
	assert_eq(Game.state.player.bandage_charge, 3, "the yard hands out three")
	assert_false(Game.state.player.bandage_used_tonight, "usable again")
