extends TestCase
## The goods on the counters and the owners of the weapons, in the real valley: taken with the interact key, gone, out of
## stock, and missed later by the owner.

const MAIN: String = "res://scenes/main.tscn"

var _tree: SceneTree
var _port: SubViewport
var _main: GameMain
var _dir: String


func before_each() -> void:
	_tree = Engine.get_main_loop() as SceneTree
	_dir = OS.get_cache_dir().path_join("sfsr_counters_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	Game.new_game(1)


func after_each() -> void:
	_tree.paused = false
	if _port != null:
		_tree.root.remove_child(_port)
		_port.free()
		_port = null
		_main = null
		await _frames(3)
	for f: String in DirAccess.get_files_at(_dir):
		DirAccess.remove_absolute(_dir.path_join(f))
	DirAccess.remove_absolute(_dir)
	Game.new_game(1)


func _frames(n: int) -> void:
	for i: int in range(n):
		await _tree.physics_frame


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
	_main.opening.stage = OpeningDirector.Stage.DONE
	_main.player.feed(PlayerCommand.new())


func _spots() -> WeaponSpots:
	return _main.world.get_node("WeaponSpots") as WeaponSpots


func _counters() -> CounterGoods:
	return _spots().get_node("CounterGoods") as CounterGoods


## Stands the player round the thing, looks at it and presses interact. Tries eight sides.
func _take_by_hand(thing: Interactable) -> bool:
	var shape: CollisionShape3D = thing.find_children("*", "CollisionShape3D", false, false)[0] as CollisionShape3D
	var at: Vector3 = shape.global_position
	var interactor: PlayerInteractor = _main.player.find_children("*", "PlayerInteractor", true, false)[0] as PlayerInteractor
	for k: int in range(8):
		var out: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, TAU * float(k) / 8.0)
		var p: Player = _main.player
		p.global_position = Vector3(at.x, at.y - 0.9, at.z) + out * 1.0
		p.velocity = Vector3.ZERO
		await _frames(20)
		var to: Vector3 = at - p.camera.global_position
		p.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		await _frames(3)
		if interactor.focused() == thing:
			p.feed(PlayerCommand.make(Vector2.ZERO, [InputActions.INTERACT] as Array[StringName], [InputActions.INTERACT] as Array[StringName]))
			await _frames(3)
			p.feed(PlayerCommand.new())
			return true
	return false


func test_every_owned_thing_is_marked_and_the_goods_can_be_taken() -> void:
	await _open()
	for e: Dictionary in WeaponSpots.load_entries():
		var id: String = JsonUtil.get_string(e, "id")
		var spot: Interactable = _spots().spots[id]
		assert_eq(spot.is_in_group(GroupNames.VALUABLE), JsonUtil.get_bool(e, "theft"), id)
		if JsonUtil.get_bool(e, "theft"):
			var owner: StringName = spot.get_meta(&"owner")
			assert_true(Content.has_def(owner) and CedeRules.talk_target_allowed(Content.actor(owner)), "%s: a grown owner" % id)
	var all: Array[Dictionary] = CounterGoods.load_entries()
	assert_eq(_counters().goods.size(), all.size(), "all lie there")
	for e: Dictionary in all:
		var id: String = JsonUtil.get_string(e, "id")
		var thing: Interactable = _counters().goods[id]
		assert_true(thing.is_in_group(GroupNames.VALUABLE) and thing.has_meta(&"owner"), id)
		assert_true(await _take_by_hand(thing), "%s can be looked at and taken" % id)
		assert_false(_counters().goods.has(id), id + " is gone")
	assert_eq(Game.state.player.items.get(&"alc_wine"), 1)
	assert_eq(Game.state.player.items.get(&"itm_garlic"), 1)
	assert_eq(Game.state.player.items.get(&"itm_bolt"), 5)
	var garlic: ShopOffer = Shop.offer_of(Shop.def(&"shop_herbalist"), &"itm_garlic")
	assert_eq(Shop.left(&"shop_herbalist", garlic), 0, "the stolen braid was the one in stock")
	var missed: int = Game.state.run.thefts.size() + Game.state.run.deed_counts.size()
	assert_true(missed >= 3, "each is a theft, seen or not: %d" % missed)
